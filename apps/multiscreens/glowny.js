// MultiScrEEns dla Windows - glowny proces: okno, serwer WiFi (WebSocket bez bibliotek), dotyk i wirtualny monitor.
// Obraz przechwytuje i koduje okno (index.html), tutaj tylko go przekazujemy i obslugujemy dotyk z tabletu.
const { app, BrowserWindow, ipcMain, screen, desktopCapturer, powerSaveBlocker, shell } = require('electron');
const path = require('path');
const fs = require('fs');
const os = require('os');
const http = require('http');
const crypto = require('crypto');
const { spawn, execFile } = require('child_process');

const PORT = 8790;
const DIR = __dirname;
const st = { on: false, mode: 'wifi', code: '', displayId: null, bad: 0, badUntil: 0 };
let win = null;
let viewer = null;          // polaczenie WiFi z tabletem
let dotyk = null;           // proces wstrzykujacy dotyk
let blocker = null;

app.setName('MikroMultiScrEEns');
if (!app.requestSingleInstanceLock()) app.quit();

function create() {
  win = new BrowserWindow({
    width: 880, height: 900, minWidth: 560, minHeight: 640,
    backgroundColor: '#06231a', title: 'MultiScrEEns', autoHideMenuBar: true,
    icon: path.join(DIR, 'icon.png'),
    // obraz idzie dalej, gdy okno jest schowane
    webPreferences: { contextIsolation: true, sandbox: true, backgroundThrottling: false, preload: path.join(DIR, 'preload.js') }
  });
  win.loadFile(path.join(DIR, 'index.html'));
  win.webContents.setWindowOpenHandler(({ url }) => { if (/^https:/.test(url)) shell.openExternal(url); return { action: 'deny' }; });
  win.webContents.on('will-navigate', (e) => e.preventDefault());
}
app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
app.whenReady().then(() => { create(); startServer(); });
app.on('window-all-closed', () => { stopSharing(); app.quit(); });

const toRenderer = (ch, d) => { if (win && !win.isDestroyed()) win.webContents.send(ch, d); };

// ---------------------------------------------------------------- ekrany
function displayFor(id) {
  const all = screen.getAllDisplays();
  return all.find((d) => String(d.id) === String(id)) || all.find((d) => d.id !== screen.getPrimaryDisplay().id) || screen.getPrimaryDisplay();
}
function physRect(d) {
  try { return screen.dipToScreenRect(null, d.bounds); } catch (e) { const f = d.scaleFactor || 1; return { x: d.bounds.x * f, y: d.bounds.y * f, width: d.bounds.width * f, height: d.bounds.height * f }; }
}
ipcMain.handle('ms:ekrany', async () => {
  const sources = await desktopCapturer.getSources({ types: ['screen'], thumbnailSize: { width: 0, height: 0 } });
  const primary = screen.getPrimaryDisplay().id;
  return screen.getAllDisplays().map((d, i) => {
    const r = physRect(d);
    const src = sources.find((s) => String(s.display_id) === String(d.id)) || sources[i];
    const label = d.label || ('Ekran ' + (i + 1));
    return { id: String(d.id), source: src ? src.id : null, label, w: Math.round(r.width), h: Math.round(r.height),
             primary: d.id === primary, virt: /virtual|vdd|mtt|idd/i.test(label) };
  });
});

// ---------------------------------------------------------------- wirtualny monitor (Virtual Display Driver)
function ps(args, cb) {
  execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', ...args], { windowsHide: true, timeout: 600000 }, cb);
}
const enc = (s) => Buffer.from(s, 'utf16le').toString('base64');
ipcMain.handle('ms:sterownik-stan', () => new Promise((res) => {
  ps(['-Command', "Get-PnpDevice -Class Display -ErrorAction SilentlyContinue | Where-Object { $_.HardwareID -contains 'Root\\MttVDD' -or $_.FriendlyName -match 'Virtual Display' } | Select-Object -First 1 Status,FriendlyName | ConvertTo-Json -Compress"],
    (err, out) => {
      let d = null; try { d = JSON.parse(String(out || '').trim() || 'null'); } catch (e) { /* brak */ }
      res({ installed: !!d, status: d ? d.Status : '', name: d ? d.FriendlyName : '' });
    });
}));
ipcMain.handle('ms:sterownik', (e, akcja) => new Promise((res) => {
  const log = path.join(os.tmpdir(), 'multiscreens-sterownik.txt');
  try { fs.unlinkSync(log); } catch (x) { /* nie bylo */ }
  const xml = fs.readFileSync(path.join(DIR, 'vdd_settings.xml'), 'utf8');
  const script = fs.readFileSync(path.join(DIR, 'sterownik.ps1'), 'utf8')
    .replace('__AKCJA__', akcja === 'usun' ? 'usun' : 'instaluj')
    .replace('__LOG__', log.replace(/'/g, "''"))
    .replace('__XML__', xml);
  // jako administrator: Windows pokaze okno zgody (UAC)
  const inner = "Start-Process powershell.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-EncodedCommand','" + enc(script) + "'";
  ps(['-EncodedCommand', enc(inner)], () => {
    let t = '';
    try { t = fs.readFileSync(log, 'utf8').trim(); } catch (x) { t = 'BLAD Instalacja przerwana (brak zgody administratora?)'; }
    res({ ok: t.startsWith('OK'), msg: t.replace(/^(OK|BLAD) ?/, '') });
  });
}));
ipcMain.handle('ms:ustawienia-ekranu', () => { shell.openExternal('ms-settings:display'); });

// ---------------------------------------------------------------- dotyk
function startDotyk() {
  if (dotyk) return;
  const script = fs.readFileSync(path.join(DIR, 'dotyk.ps1'), 'utf8');
  dotyk = spawn('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', enc(script)], { windowsHide: true });
  dotyk.stderr.on('data', (d) => {
    // PowerShell dopisuje swoje komunikaty postepu (CLIXML) - pokazujemy tylko nasze linie
    const t = String(d).split(/\r?\n/).filter((l) => /dotyk|myszy/i.test(l) && !/^#<|<Objs|<S S=/.test(l)).join(' ').trim();
    if (t) toRenderer('ms:info', 'Dotyk: ' + t.slice(0, 160));
  });
  dotyk.on('exit', () => { dotyk = null; });
}
function touch(m) {
  if (!dotyk || !st.on) return;
  const kind = { down: 'd', move: 'm', up: 'u' }[m.e];
  if (!kind) return;
  const r = physRect(displayFor(st.displayId));
  const nx = Math.min(1, Math.max(0, Number(m.x) || 0)), ny = Math.min(1, Math.max(0, Number(m.y) || 0));
  const x = Math.round(r.x + nx * (r.width - 1)), y = Math.round(r.y + ny * (r.height - 1));
  const id = String(m.id).replace(/[^A-Za-z0-9_-]/g, '').slice(0, 20) || '0';
  dotyk.stdin.write(kind + ' ' + id + ' ' + x + ' ' + y + '\n');
}
ipcMain.on('ms:dotyk', (e, m) => touch(m));

// ---------------------------------------------------------------- udostepnianie
function newCode(mode) {
  const chars = mode === 'net' ? 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789' : '0123456789';
  let s = '';
  for (const b of crypto.randomBytes(mode === 'net' ? 8 : 6)) s += chars[b % chars.length];
  return s;
}
function ips() {
  // najpierw prawdziwe WiFi / Ethernet, na koncu karty wirtualne (WSL, VirtualBox, VPN)
  const VIRT = /vEthernet|VirtualBox|VMware|Hyper-V|Loopback|Radmin|Tailscale|ZeroTier|Hamachi|WSL|VPN|TAP|Bluetooth/i;
  const good = [], rest = [];
  for (const [name, list] of Object.entries(os.networkInterfaces())) {
    for (const a of list || []) {
      if (a.family !== 'IPv4' && a.family !== 4) continue;
      if (a.internal || /^169\.254\./.test(a.address)) continue;
      (VIRT.test(name) || /^192\.168\.56\./.test(a.address) || !/^(192\.168|10\.|172\.(1[6-9]|2\d|3[01])\.)/.test(a.address) ? rest : good).push(a.address);
    }
  }
  return good.length ? good : rest;
}
function stopSharing() {
  st.on = false; st.code = '';
  if (viewer) { viewer.close(); viewer = null; }
  if (dotyk) { try { dotyk.stdin.write('c\n'); dotyk.kill(); } catch (e) { /* juz nie ma */ } dotyk = null; }
  if (blocker !== null) { powerSaveBlocker.stop(blocker); blocker = null; }
}
ipcMain.handle('ms:start', (e, o) => {
  stopSharing();
  st.on = true; st.mode = o.mode === 'net' ? 'net' : 'wifi'; st.code = newCode(st.mode); st.displayId = o.displayId;
  startDotyk();
  blocker = powerSaveBlocker.start('prevent-display-sleep');
  return { code: st.code, mode: st.mode, ips: ips(), port: PORT };
});
ipcMain.handle('ms:stop', () => { stopSharing(); return true; });
ipcMain.on('ms:klatka', (e, buf) => { if (viewer) viewer.send(2, Buffer.from(buf)); });
ipcMain.on('ms:tekst', (e, obj) => { if (viewer) viewer.send(1, JSON.stringify(obj)); });

// ---------------------------------------------------------------- serwer WiFi: WebSocket na porcie 8790 (jak MultiScrEEns na tablecie)
class Link {
  constructor(sock) {
    this.sock = sock; this.buf = Buffer.alloc(0); this.parts = []; this.op = 0; this.alive = true;
    sock.setNoDelay(true);
    sock.on('data', (d) => { this.buf = Buffer.concat([this.buf, d]); this.parse(); });
    sock.on('close', () => { this.alive = false; if (this.onclose) this.onclose(); });
    sock.on('error', () => sock.destroy());
  }
  parse() {
    while (this.buf.length >= 2) {
      const b1 = this.buf[0], b2 = this.buf[1];
      let len = b2 & 0x7f, o = 2;
      if (len === 126) { if (this.buf.length < 4) return; len = this.buf.readUInt16BE(2); o = 4; }
      else if (len === 127) { if (this.buf.length < 10) return; len = Number(this.buf.readBigUInt64BE(2)); o = 10; }
      if (len > 1024 * 1024) { this.close(); return; }
      const masked = b2 & 0x80;
      if (this.buf.length < o + (masked ? 4 : 0) + len) return;
      const mask = masked ? this.buf.subarray(o, o + 4) : null;
      o += masked ? 4 : 0;
      const data = Buffer.from(this.buf.subarray(o, o + len));
      if (mask) for (let i = 0; i < data.length; i++) data[i] ^= mask[i & 3];
      this.buf = this.buf.subarray(o + len);
      const op = b1 & 0x0f;
      if (op === 8) { this.close(); return; }
      if (op === 9) { this.send(10, data); continue; }
      if (op === 10) continue;
      if (op !== 0) this.op = op;
      this.parts.push(data);
      if (b1 & 0x80) { const all = Buffer.concat(this.parts); this.parts = []; if (this.onmsg) this.onmsg(this.op, all); }
    }
  }
  send(op, data) {
    if (!this.alive) return;
    const d = Buffer.isBuffer(data) ? data : Buffer.from(data);
    let head;
    if (d.length < 126) head = Buffer.from([0x80 | op, d.length]);
    else if (d.length < 65536) { head = Buffer.alloc(4); head[0] = 0x80 | op; head[1] = 126; head.writeUInt16BE(d.length, 2); }
    else { head = Buffer.alloc(10); head[0] = 0x80 | op; head[1] = 127; head.writeBigUInt64BE(BigInt(d.length), 2); }
    this.sock.write(Buffer.concat([head, d]));
  }
  text(o) { this.send(1, JSON.stringify(o)); }
  close() { this.alive = false; try { this.sock.end(); this.sock.destroy(); } catch (e) { /* zamkniete */ } }
}

function startServer() {
  const srv = http.createServer((req, res) => {
    res.writeHead(200, { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*' });
    res.end('{"ms":1,"windows":true}');
  });
  srv.on('upgrade', (req, sock) => {
    const key = req.headers['sec-websocket-key'];
    if (req.url !== '/ws' || !key) { sock.destroy(); return; }
    const acc = crypto.createHash('sha1').update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
    sock.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ' + acc + '\r\n\r\n');
    const lk = new Link(sock);
    let ok = false;
    const t = setTimeout(() => { if (!ok) lk.close(); }, 20000);
    lk.onmsg = (op, data) => {
      if (op !== 1) return;
      let m; try { m = JSON.parse(data.toString('utf8')); } catch (e) { return; }
      if (!ok) {
        clearTimeout(t);
        const now = Date.now();
        if (!st.on || st.mode !== 'wifi') { lk.text({ t: 'err', m: 'Ten komputer teraz nie udostepnia ekranu.' }); lk.close(); return; }
        if (now < st.badUntil) { lk.text({ t: 'err', m: 'Za duzo zlych kodow. Sprobuj za minute.' }); lk.close(); return; }
        if (m.t !== 'hello' || String(m.code) !== st.code) {
          if (++st.bad >= 5) { st.bad = 0; st.badUntil = now + 60000; }
          lk.text({ t: 'err', m: 'Zly kod. Sprawdz kod w MultiScrEEns na komputerze.' }); lk.close(); return;
        }
        ok = true; st.bad = 0;
        if (viewer) viewer.close();
        viewer = lk;
        lk.onclose = () => { if (viewer === lk) { viewer = null; toRenderer('ms:zdarzenie', { t: 'peer', on: false }); if (dotyk) dotyk.stdin.write('c\n'); } };
        toRenderer('ms:zdarzenie', { t: 'peer', on: true });
        return;
      }
      if (m.t === 'touch') touch(m);
      else toRenderer('ms:zdarzenie', m);       // ack, key, swap
    };
  });
  srv.on('error', (e) => toRenderer('ms:info', 'Port ' + PORT + ' zajety - WiFi nie zadziala (' + e.code + ')'));
  srv.listen(PORT, '0.0.0.0');
}
