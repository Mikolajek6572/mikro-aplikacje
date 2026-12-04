#!/usr/bin/env python3
# MultiScrEEns - serwer na tablecie Startax. Uruchamia go program aktualizacji Startax i dziala w tle,
# wiec udostepnianie trwa tez wtedy, gdy uzytkownik wyjdzie z apki (apki w tle sa usypiane).
#
#  * obraz:  mirscreencast -> zmienione kafelki ekranu jako PNG -> drugi tablet (WebSocket)
#  * dotyk:  drugi tablet -> wirtualny ekran dotykowy (/dev/uinput) na tym tablecie
#  * WiFi:   drugi tablet laczy sie bezposrednio na port 8790 (kod 6 cyfr)
#  * internet: oba tablety lacza sie z przekaznikiem Jajferkag (kod 8 znakow)
#
# Nastepna klatka idzie dopiero po potwierdzeniu poprzedniej, wiec opoznienie sie nie zbiera
# (gdy siec nie nadaza, gubimy klatki, a nie dokladamy opoznienia).
# Python 3.5 (Ubuntu Touch 16.04) - bez f-stringow. MS_FAKE=1: sztuczny obraz do testow na komputerze.
import base64
import hashlib
import json
import os
import random
import socket
import ssl
import struct
import subprocess
import sys
import threading
import time
import zlib
from http.server import BaseHTTPRequestHandler, HTTPServer
from socketserver import ThreadingMixIn
from urllib.parse import urlparse, parse_qs

DIR = os.path.dirname(os.path.abspath(__file__))
PORT = int(os.environ.get("MS_PORT", "8790"))
RELAY = os.environ.get("MS_RELAY", "jajferkag-api.mikolaj1657.workers.dev")
FAKE = os.environ.get("MS_FAKE") == "1"
TILE = 64
MAX_MSG = 700 * 1024          # przekaznik Cloudflare przyjmuje najwyzej 1 MB w jednej wiadomosci
WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
rnd = random.SystemRandom()

# klucz dla strony apki (index.html czyta go z pliku obok - inne strony go nie znaja)
TOKEN = base64.urlsafe_b64encode(os.urandom(18)).decode()
try:
    with open(os.path.join(DIR, "klucz.js"), "w") as f:
        f.write("window.MS_KLUCZ = " + json.dumps(TOKEN) + ";\n")
except OSError:
    pass

lock = threading.Lock()
st = {
    "on": False, "mode": "wifi", "q": 2, "code": "", "swap": False,
    "viewer": False, "fps": 0.0, "kb": 0.0, "err": "", "info": "", "ping": time.time(), "bad": 0, "badUntil": 0,
}
link_now = [None]       # aktualne polaczenie z odbiornikiem


def log(*a):
    sys.stderr.write("[ms] " + " ".join(str(x) for x in a) + "\n")
    sys.stderr.flush()


# ---------------------------------------------------------------- ekran
def screen_size():
    for p in ("/sys/class/graphics/fb0/modes", "/sys/class/graphics/fb0/mode"):
        try:
            with open(p) as f:
                t = f.read()
            import re
            m = re.search(r"(\d{3,5})x(\d{3,5})", t)
            if m:
                return int(m.group(1)), int(m.group(2))
        except OSError:
            pass
    return 1200, 1920          # Lenovo TB-X606X


class Capture(threading.Thread):
    """Czyta surowe klatki RGBA z mirscreencast i trzyma tylko najnowsza."""

    def __init__(self, w, h):
        threading.Thread.__init__(self, daemon=True)
        self.w, self.h = w, h
        self.frame = None
        self.seq = 0
        self.alive = True
        self.cv = threading.Condition()
        self.proc = None
        self.err = ""

    def latest(self, after, timeout):
        with self.cv:
            if self.seq == after:
                self.cv.wait(timeout)
            return self.frame, self.seq

    def put(self, fr):
        with self.cv:
            self.frame = fr
            self.seq += 1
            self.cv.notify_all()

    def stop(self):
        self.alive = False
        if self.proc:
            try:
                self.proc.kill()
            except OSError:
                pass

    def run(self):
        if FAKE:
            return self.run_fake()
        size = self.w * self.h * 4
        every = "3" if self.w * self.h <= 700 * 1100 else "6"
        uid = os.getuid()
        socks = ["/run/mir_socket", "/run/user/%d/mir_socket" % uid]
        for sock in socks:
            if not self.alive:
                return
            cmd = ["mirscreencast", "-m", sock, "--stdout", "--cap-interval", every, "-s", str(self.w), str(self.h)]
            try:
                self.proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, bufsize=0)
            except OSError as e:
                self.err = "Brak mirscreencast: " + str(e)
                return
            buf = bytearray(size)
            mv = memoryview(buf)
            got_any = False
            while self.alive:
                n = 0
                while n < size:
                    r = self.proc.stdout.readinto(mv[n:])
                    if not r:
                        break
                    n += r
                if n < size:
                    break
                got_any = True
                self.err = ""
                self.put(bytes(buf))
            if not self.alive:
                return
            try:
                e = self.proc.stderr.read().decode("utf-8", "replace").strip()
            except Exception:
                e = ""
            self.err = "mirscreencast (" + sock + "): " + (e[-200:] or "zakonczyl sie")
            log(self.err)
            if got_any:
                time.sleep(1)
                return self.run()       # po np. wygaszeniu ekranu: zacznij od nowa
        log("zaden socket Mir nie dziala")

    def run_fake(self):
        # sztuczny ekran: tlo, przesuwajacy sie kwadrat i miejsca dotyku
        w, h = self.w, self.h
        base = bytearray(b"\x10\x30\x24\xff" * (w * h))
        t = 0
        while self.alive:
            fr = bytearray(base)
            s = max(8, w // 6)
            x0 = int((w - s) * (0.5 + 0.5 * __import__("math").sin(t / 15.0)))
            y0 = (t * 7) % (h - s)
            row = b"\x7f\xf5\xc8\xff" * s
            for y in range(y0, y0 + s):
                o = (y * w + x0) * 4
                fr[o:o + len(row)] = row
            for (tx, ty) in list(TOUCH_DOTS.values()):
                px, py = int(tx * (w - 20)), int(ty * (h - 20))
                dot = b"\xff\x5a\x5a\xff" * 20
                for y in range(py, py + 20):
                    o = (y * w + px) * 4
                    fr[o:o + 80] = dot
            self.put(bytes(fr))
            t += 1
            time.sleep(1 / 20.0)


TOUCH_DOTS = {}


# ---------------------------------------------------------------- PNG
def png(frame, stride, x0, y0, x1, y1, swap):
    w, h = x1 - x0, y1 - y0
    rb = w * 4
    reg = bytearray(b"".join(frame[y * stride + x0 * 4:y * stride + x0 * 4 + rb] for y in range(y0, y1)))
    if swap:                                    # BGRA -> RGBA (zamiana kolejnosci kolorow)
        reg[0::4], reg[2::4] = reg[2::4], reg[0::4]
    if reg[3::4].count(255) != w * h:           # Mir czasem daje alfe 0 - wtedy obraz bylby niewidoczny
        reg[3::4] = b"\xff" * (w * h)
    raw = b"".join(b"\x00" + bytes(reg[y * rb:(y + 1) * rb]) for y in range(h))

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 1)) + chunk(b"IEND", b""))


def changed_regions(frame, prev, w, h, swap):
    """Zmienione kafelki ekranu, polaczone w paski w kazdym rzedzie kafelkow."""
    stride = w * 4
    cols = (w + TILE - 1) // TILE
    out = []
    for y0 in range(0, h, TILE):
        y1 = min(h, y0 + TILE)
        ch = [prev is None] * cols
        if prev is not None:
            for y in range(y0, y1):
                o = y * stride
                if frame[o:o + stride] == prev[o:o + stride]:
                    continue
                for tx in range(cols):
                    if ch[tx]:
                        continue
                    a = o + tx * TILE * 4
                    b = min(o + stride, a + TILE * 4)
                    if frame[a:b] != prev[a:b]:
                        ch[tx] = True
                if all(ch):
                    break
        tx = 0
        while tx < cols:
            if not ch[tx]:
                tx += 1
                continue
            s = tx
            while tx < cols and ch[tx]:
                tx += 1
            x0, x1 = s * TILE, min(w, tx * TILE)
            out.append((x0, y0, x1 - x0, y1 - y0, png(frame, stride, x0, y0, x1, y1, swap)))
    return out


def pack_messages(regions, w, h):
    """Klatka -> wiadomosci binarne: [1][koniec][W][H][n] + n x ([x][y][w][h][dlugosc] + PNG)."""
    msgs, cur, size = [], [], 0
    for r in regions:
        if cur and size + len(r[4]) > MAX_MSG:
            msgs.append(cur)
            cur, size = [], 0
        cur.append(r)
        size += len(r[4]) + 12
    msgs.append(cur)
    out = []
    for i, part in enumerate(msgs):
        last = 1 if i == len(msgs) - 1 else 0
        b = [struct.pack(">BBHHH", 1, last, w, h, len(part))]
        for (x, y, rw, rh, data) in part:
            b.append(struct.pack(">HHHHI", x, y, rw, rh, len(data)))
            b.append(data)
        out.append(b"".join(b))
    return out


# ---------------------------------------------------------------- dotyk (uinput)
class Touch:
    EV_SYN, EV_KEY, EV_ABS = 0, 1, 3
    BTN_TOUCH = 0x14a
    ABS_X, ABS_Y = 0, 1
    ABS_MT_SLOT, ABS_MT_TOUCH_MAJOR, ABS_MT_POSITION_X, ABS_MT_POSITION_Y = 0x2f, 0x30, 0x35, 0x36
    ABS_MT_TRACKING_ID, ABS_MT_PRESSURE = 0x39, 0x3a
    SLOTS = 10

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.fd = None
        self.err = ""
        self.slots = {}         # id palca z drugiego tabletu -> slot
        self.track = 1
        if FAKE:
            return
        try:
            import fcntl
            fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
            io = lambda nr, v: fcntl.ioctl(fd, nr, v)
            io(0x40045564, self.EV_KEY)                 # UI_SET_EVBIT
            io(0x40045564, self.EV_ABS)
            io(0x40045565, self.BTN_TOUCH)              # UI_SET_KEYBIT
            for a in (self.ABS_X, self.ABS_Y, self.ABS_MT_SLOT, self.ABS_MT_TOUCH_MAJOR, self.ABS_MT_POSITION_X,
                      self.ABS_MT_POSITION_Y, self.ABS_MT_TRACKING_ID, self.ABS_MT_PRESSURE):
                io(0x40045567, a)                       # UI_SET_ABSBIT
            try:
                io(0x4004556e, 1)                       # UI_SET_PROPBIT: INPUT_PROP_DIRECT (ekran, nie gladzik)
            except OSError:
                pass
            mx, mn = [0] * 64, [0] * 64
            for a, hi in ((self.ABS_X, w - 1), (self.ABS_Y, h - 1), (self.ABS_MT_POSITION_X, w - 1),
                          (self.ABS_MT_POSITION_Y, h - 1), (self.ABS_MT_SLOT, self.SLOTS - 1),
                          (self.ABS_MT_TOUCH_MAJOR, 255), (self.ABS_MT_TRACKING_ID, 65535), (self.ABS_MT_PRESSURE, 255)):
                mx[a] = hi
            dev = struct.pack("80sHHHHi", b"Startax MultiScrEEns", 0x06, 0x5354, 0x4d53, 1, 0)
            dev += struct.pack("64i", *mx) + struct.pack("64i", *mn) + struct.pack("64i", *([0] * 64)) * 2
            os.write(fd, dev)
            fcntl.ioctl(fd, 0x5501)                     # UI_DEV_CREATE
            self.fd = fd
        except Exception as e:
            self.err = "Dotyk niedostepny (" + str(e)[:80] + ")"
            log(self.err)

    def emit(self, evs):
        if self.fd is None:
            return
        now = time.time()
        sec, usec = int(now), int((now % 1) * 1e6)
        data = b"".join(struct.pack("llHHi", sec, usec, t, c, v) for (t, c, v) in evs)
        data += struct.pack("llHHi", sec, usec, self.EV_SYN, 0, 0)
        try:
            os.write(self.fd, data)
        except OSError as e:
            log("uinput", e)

    def event(self, kind, fid, x, y):
        if FAKE:
            if kind == "up":
                TOUCH_DOTS.pop(fid, None)
            else:
                TOUCH_DOTS[fid] = (min(max(x, 0), 1), min(max(y, 0), 1))
            return
        px = int(min(max(x, 0.0), 1.0) * (self.w - 1))
        py = int(min(max(y, 0.0), 1.0) * (self.h - 1))
        E = self
        if kind == "down":
            if fid in self.slots:
                self.event("up", fid, x, y)
            free = [s for s in range(self.SLOTS) if s not in self.slots.values()]
            if not free:
                return
            s = free[0]
            first = not self.slots
            self.slots[fid] = s
            self.track = self.track % 60000 + 1
            evs = [(E.EV_ABS, E.ABS_MT_SLOT, s), (E.EV_ABS, E.ABS_MT_TRACKING_ID, self.track),
                   (E.EV_ABS, E.ABS_MT_POSITION_X, px), (E.EV_ABS, E.ABS_MT_POSITION_Y, py),
                   (E.EV_ABS, E.ABS_MT_TOUCH_MAJOR, 8), (E.EV_ABS, E.ABS_MT_PRESSURE, 60)]
            if first:
                evs += [(E.EV_KEY, E.BTN_TOUCH, 1), (E.EV_ABS, E.ABS_X, px), (E.EV_ABS, E.ABS_Y, py)]
            self.emit(evs)
        elif kind == "move" and fid in self.slots:
            s = self.slots[fid]
            evs = [(E.EV_ABS, E.ABS_MT_SLOT, s), (E.EV_ABS, E.ABS_MT_POSITION_X, px), (E.EV_ABS, E.ABS_MT_POSITION_Y, py)]
            if s == min(self.slots.values()):
                evs += [(E.EV_ABS, E.ABS_X, px), (E.EV_ABS, E.ABS_Y, py)]
            self.emit(evs)
        elif kind == "up" and fid in self.slots:
            s = self.slots.pop(fid)
            evs = [(E.EV_ABS, E.ABS_MT_SLOT, s), (E.EV_ABS, E.ABS_MT_TRACKING_ID, -1)]
            if not self.slots:
                evs.append((E.EV_KEY, E.BTN_TOUCH, 0))
            self.emit(evs)

    def release_all(self):
        for fid in list(self.slots.keys()):
            self.event("up", fid, 0, 0)


# ---------------------------------------------------------------- WebSocket (bez bibliotek)
def xor_mask(data, mask):
    if not data:
        return data
    n = len(data)
    m = (mask * (n // 4 + 1))[:n]
    return (int.from_bytes(data, "big") ^ int.from_bytes(m, "big")).to_bytes(n, "big")


class Link:
    """Jedno polaczenie WebSocket (serwer dla WiFi, klient dla przekaznika)."""

    def __init__(self, sock, client):
        self.sock = sock
        self.client = client      # klient musi maskowac to, co wysyla
        self.alive = True
        self.wlock = threading.Lock()
        self.rbuf = b""

    def _read(self, n):
        while len(self.rbuf) < n:
            d = self.sock.recv(65536)
            if not d:
                raise EOFError()
            self.rbuf += d
        out, self.rbuf = self.rbuf[:n], self.rbuf[n:]
        return out

    def recv(self):
        """-> (opcode, bytes). Laczy fragmenty, odpowiada na ping."""
        parts, op0 = [], None
        while True:
            b1, b2 = self._read(2)
            fin, op = b1 & 0x80, b1 & 0x0f
            ln = b2 & 0x7f
            if ln == 126:
                ln = struct.unpack(">H", self._read(2))[0]
            elif ln == 127:
                ln = struct.unpack(">Q", self._read(8))[0]
            if ln > 4 * 1024 * 1024:
                raise EOFError()
            mask = self._read(4) if b2 & 0x80 else None
            data = self._read(ln)
            if mask:
                data = xor_mask(data, mask)
            if op == 9:
                self.send(10, data)
                continue
            if op == 10:
                continue
            if op == 8:
                raise EOFError()
            if op0 is None:
                op0 = op
            parts.append(data)
            if fin:
                return op0, b"".join(parts)

    def send(self, op, data):
        if isinstance(data, str):
            data = data.encode("utf-8")
        n = len(data)
        head = bytes([0x80 | op])
        mbit = 0x80 if self.client else 0
        if n < 126:
            head += bytes([mbit | n])
        elif n < 65536:
            head += bytes([mbit | 126]) + struct.pack(">H", n)
        else:
            head += bytes([mbit | 127]) + struct.pack(">Q", n)
        if self.client:
            m = os.urandom(4)
            head += m
            data = xor_mask(data, m)
        with self.wlock:
            self.sock.sendall(head + data)

    def text(self, obj):
        self.send(1, json.dumps(obj))

    def close(self):
        self.alive = False
        try:
            self.sock.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
        try:
            self.sock.close()
        except OSError:
            pass


def relay_connect(code):
    host = RELAY
    raw = socket.create_connection((host, 443), timeout=15)
    s = ssl.create_default_context().wrap_socket(raw, server_hostname=host)
    key = base64.b64encode(os.urandom(16)).decode()
    s.sendall(("GET /ms/ws/" + code + "?rola=nadajnik HTTP/1.1\r\nHost: " + host + "\r\nUpgrade: websocket\r\n"
               "Connection: Upgrade\r\nSec-WebSocket-Key: " + key + "\r\nSec-WebSocket-Version: 13\r\n"
               "User-Agent: Startax-MultiScrEEns\r\n\r\n").encode())
    resp = b""
    while b"\r\n\r\n" not in resp:
        d = s.recv(4096)
        if not d:
            raise OSError("przekaznik rozlaczyl")
        resp += d
    head, rest = resp.split(b"\r\n\r\n", 1)
    if b" 101 " not in head.split(b"\r\n")[0]:
        raise OSError("przekaznik: " + head.split(b"\r\n")[0].decode("latin-1"))
    s.settimeout(None)
    lk = Link(s, True)
    lk.rbuf = rest
    return lk


# ---------------------------------------------------------------- sesja z odbiornikiem
class Session:
    def __init__(self, link, relay):
        self.link = link
        self.relay = relay
        self.acked = threading.Event()
        self.acked.set()
        self.key = True
        self.cap = None
        self.touch = None
        self.peer = not relay       # przez przekaznik czekamy, az dolaczy drugi tablet

    def start_media(self):
        if self.cap:
            return
        q = max(1, min(4, int(st["q"])))
        sw, sh = screen_size()
        self.sw, self.sh = sw, sh
        self.w, self.h = sw // q, sh // q
        self.cap = Capture(self.w, self.h)
        self.cap.start()
        self.touch = Touch(sw, sh)
        self.key = True
        self.acked.set()

    def stop_media(self):
        if self.cap:
            self.cap.stop()
            self.cap = None
        if self.touch:
            self.touch.release_all()
            if self.touch.fd is not None:
                try:
                    import fcntl
                    fcntl.ioctl(self.touch.fd, 0x5502)   # UI_DEV_DESTROY
                    os.close(self.touch.fd)
                except Exception:
                    pass
            self.touch = None

    def reader(self):
        try:
            while self.link.alive:
                op, data = self.link.recv()
                if op != 1:
                    continue
                try:
                    m = json.loads(data.decode("utf-8"))
                except ValueError:
                    continue
                t = m.get("t")
                if t == "ack":
                    self.acked.set()
                elif t == "touch" and self.touch:
                    self.touch.event(str(m.get("e")), str(m.get("id")), float(m.get("x", 0)), float(m.get("y", 0)))
                elif t == "key":
                    self.key = True
                    self.acked.set()
                elif t == "swap":
                    with lock:
                        st["swap"] = bool(m.get("on"))
                    self.key = True
                elif t == "peer":
                    self.peer = bool(m.get("on"))
                    if self.peer:
                        self.hello()
                        self.key = True
                        self.acked.set()
                    elif self.touch:
                        self.touch.release_all()
                elif t == "err":
                    st["err"] = str(m.get("m", ""))[:200]
        except (EOFError, OSError, ValueError):
            pass
        self.link.alive = False

    def hello(self):
        sw, sh = screen_size()
        self.link.text({"t": "info", "w": sw, "h": sh, "q": st["q"], "swap": st["swap"], "name": socket.gethostname()})

    def run(self):
        threading.Thread(target=self.reader, daemon=True).start()
        if self.peer:
            self.hello()
        last_seq, frames, sent, t0 = -1, 0, 0, time.time()
        prev = None
        try:
            while self.link.alive and st["on"]:
                if not self.peer:
                    self.stop_media()
                    st["viewer"] = False
                    time.sleep(0.3)
                    continue
                self.start_media()
                st["viewer"] = True
                if not self.acked.wait(3.0):
                    self.key = True          # zgubione potwierdzenie: wyslij cala klatke od nowa
                fr, seq = self.cap.latest(last_seq, 1.0)
                if self.cap.err:
                    st["err"] = self.cap.err
                if self.touch and self.touch.err:
                    st["info"] = self.touch.err
                if fr is None or (seq == last_seq and not self.key):
                    continue
                last_seq = seq
                regions = changed_regions(fr, None if self.key else prev, self.w, self.h, st["swap"])
                self.key = False
                prev = fr
                if not regions:
                    continue
                self.acked.clear()
                for msg in pack_messages(regions, self.w, self.h):
                    self.link.send(2, msg)
                    sent += len(msg)
                frames += 1
                now = time.time()
                if now - t0 >= 1.0:
                    st["fps"] = round(frames / (now - t0), 1)
                    st["kb"] = round(sent / 1024.0 / (now - t0))
                    frames, sent, t0 = 0, 0, now
        except (OSError, EOFError) as e:
            log("sesja", e)
        finally:
            self.stop_media()
            self.link.close()
            st["viewer"] = False
            st["fps"] = 0.0


def relay_loop(code):
    # nadajnik przez internet: laczy sie z przekaznikiem i wraca po zerwaniu
    while st["on"] and st["mode"] == "net" and st["code"] == code:
        try:
            lk = relay_connect(code)
            st["err"] = ""
            link_now[0] = lk
            Session(lk, True).run()
        except Exception as e:
            st["err"] = "Przekaznik: " + str(e)[:150]
            log(st["err"])
        time.sleep(2)


# ---------------------------------------------------------------- HTTP: sterowanie (tylko z tego tabletu) + WebSocket
def new_code(mode):
    if mode == "net":
        return "".join(rnd.choice("ABCDEFGHJKLMNPQRSTUVWXYZ23456789") for _ in range(8))
    return "".join(rnd.choice("0123456789") for _ in range(6))


def my_ips():
    out = []
    try:
        with open("/proc/net/fib_trie") as f:
            t = f.read()
        import re
        for m in re.finditer(r"\|--\s+([0-9.]+)\s*\n\s*/32 host LOCAL", t):
            ip = m.group(1)
            if not ip.startswith("127.") and ip not in out:
                out.append(ip)
    except OSError:
        pass
    if not out:
        try:
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            s.connect(("10.255.255.255", 1))
            out.append(s.getsockname()[0])
            s.close()
        except OSError:
            pass
    return out


def stop_sharing():
    with lock:
        st["on"] = False
        st["code"] = ""
    lk = link_now[0]
    if lk:
        lk.close()


class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def send_json(self, obj, code=200):
        b = json.dumps(obj).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def local(self):
        return self.client_address[0] in ("127.0.0.1", "::1")

    def do_GET(self):
        u = urlparse(self.path)
        q = {k: v[0] for k, v in parse_qs(u.query).items()}
        if u.path == "/ws":
            return self.websocket()
        if u.path == "/" or u.path == "/ping":
            return self.send_json({"ms": 1})          # drugi tablet sprawdza, czy ktos tu nadaje
        # sterowanie: tylko z tego tabletu i tylko z kluczem z pliku apki
        if not self.local() or q.get("k") != TOKEN:
            return self.send_json({"error": "?"}, 403)
        st["ping"] = time.time()
        if u.path == "/api/stan":
            return self.send_json(self.state())
        if u.path == "/api/start":
            mode = "net" if q.get("tryb") == "net" else "wifi"
            stop_sharing()
            time.sleep(0.2)
            with lock:
                st.update({"on": True, "mode": mode, "code": new_code(mode), "err": "", "info": "",
                           "q": max(1, min(4, int(q.get("q", "2") or 2)))})
            if mode == "net":
                threading.Thread(target=relay_loop, args=(st["code"],), daemon=True).start()
            return self.send_json(self.state())
        if u.path == "/api/stop":
            stop_sharing()
            return self.send_json(self.state())
        return self.send_json({"error": "?"}, 404)

    def state(self):
        return {"on": st["on"], "mode": st["mode"], "code": st["code"], "ips": my_ips(), "port": PORT,
                "viewer": st["viewer"], "fps": st["fps"], "kb": st["kb"], "err": st["err"], "info": st["info"],
                "q": st["q"], "fake": FAKE}

    def websocket(self):
        key = self.headers.get("Sec-WebSocket-Key")
        if os.environ.get("MS_DEBUG"):
            log("ws od", self.client_address[0], dict(self.headers))
        if not key or "websocket" not in (self.headers.get("Upgrade") or "").lower():
            return self.send_json({"error": "WebSocket"}, 426)
        acc = base64.b64encode(hashlib.sha1((key + WS_GUID).encode()).digest()).decode()
        self.send_response(101)
        self.send_header("Upgrade", "websocket")
        self.send_header("Connection", "Upgrade")
        self.send_header("Sec-WebSocket-Accept", acc)
        self.end_headers()
        self.wfile.flush()
        self.close_connection = True
        self.connection.settimeout(None)
        lk = Link(self.connection, False)
        try:
            self.connection.settimeout(20)
            op, data = lk.recv()                       # pierwsza wiadomosc: {"t":"hello","code":"123456"}
            self.connection.settimeout(None)
            m = json.loads(data.decode("utf-8"))
        except Exception as e:
            log("ws: brak powitania", repr(e))
            lk.close()
            return
        now = time.time()
        if not st["on"] or st["mode"] != "wifi":
            lk.text({"t": "err", "m": "Ten tablet teraz nie udostepnia ekranu."})
            return lk.close()
        if now < st["badUntil"]:
            lk.text({"t": "err", "m": "Za duzo zlych kodow. Sprobuj za minute."})
            return lk.close()
        if str(m.get("code", "")) != st["code"]:
            st["bad"] += 1
            if st["bad"] >= 5:
                st["bad"], st["badUntil"] = 0, now + 60
            lk.text({"t": "err", "m": "Zly kod. Sprawdz kod na pierwszym tablecie."})
            return lk.close()
        st["bad"] = 0
        old = link_now[0]
        if old:
            old.close()                                # nowy odbiornik zastepuje starego
        link_now[0] = lk
        Session(lk, False).run()

    def log_message(self, *a):
        pass


class Server(ThreadingMixIn, HTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def idle_watch():
    # nikt nie korzysta (apka zamknieta, nic nie nadajemy) -> serwer spi bez kosztow, ale zostaje wlaczony
    while True:
        time.sleep(30)
        if st["on"] and not st["viewer"] and time.time() - st["ping"] > 6 * 3600:
            stop_sharing()


if __name__ == "__main__":
    threading.Thread(target=idle_watch, daemon=True).start()
    try:
        srv = Server(("0.0.0.0", PORT), H)
    except OSError as e:
        log("port zajety", e)        # inna kopia juz dziala
        sys.exit(0)
    log("MultiScrEEns na porcie", PORT, "fake" if FAKE else "")
    srv.serve_forever()
