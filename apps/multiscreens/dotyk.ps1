# MultiScrEEns - dotyk z tabletu jako prawdziwy dotyk w Windows (InjectTouchInput), a gdy sie nie da - mysz.
# Czyta z wejscia linie: "d <id> <x> <y>" (dotkniecie), "m ..." (ruch), "u ..." (puszczenie), "c" (puscic wszystko).
# x, y to piksele ekranu (fizyczne, jak w ustawieniach ekranu Windows).
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;

public static class MsDotyk {
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int x; public int y; }
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int left; public int top; public int right; public int bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct POINTER_INFO {
        public int pointerType; public uint pointerId; public uint frameId; public uint pointerFlags;
        public IntPtr sourceDevice; public IntPtr hwndTarget;
        public POINT ptPixelLocation; public POINT ptHimetricLocation; public POINT ptPixelLocationRaw; public POINT ptHimetricLocationRaw;
        public uint dwTime; public uint historyCount; public int InputData; public uint dwKeyStates;
        public ulong PerformanceCount; public int ButtonChangeType;
    }
    [StructLayout(LayoutKind.Sequential)] public struct POINTER_TOUCH_INFO {
        public POINTER_INFO pointerInfo; public uint touchFlags; public uint touchMask;
        public RECT rcContact; public RECT rcContactRaw; public uint orientation; public uint pressure;
    }
    [DllImport("user32.dll")] static extern bool InitializeTouchInjection(uint maxCount, uint dwMode);
    [DllImport("user32.dll", SetLastError = true)] static extern bool InjectTouchInput(uint count, [In] POINTER_TOUCH_INFO[] contacts);
    [DllImport("user32.dll")] static extern IntPtr SetProcessDpiAwarenessContext(IntPtr v);
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] static extern void mouse_event(uint f, int dx, int dy, uint d, UIntPtr e);

    const uint INRANGE = 0x2, INCONTACT = 0x4, DOWN = 0x10000, UPDATE = 0x20000, UP = 0x40000;
    class Kontakt { public uint pid; public int x, y; public uint flags; }
    static Dictionary<string, Kontakt> akt = new Dictionary<string, Kontakt>();
    static object zamek = new object();
    static bool mysz = false;
    static string myszId = null;

    static POINTER_TOUCH_INFO Info(Kontakt k) {
        var t = new POINTER_TOUCH_INFO();
        t.pointerInfo.pointerType = 2;   // PT_TOUCH
        t.pointerInfo.pointerId = k.pid;
        t.pointerInfo.pointerFlags = k.flags;
        t.pointerInfo.ptPixelLocation.x = k.x; t.pointerInfo.ptPixelLocation.y = k.y;
        t.touchMask = 1 | 2 | 4;         // pole styku, orientacja, nacisk
        t.rcContact.left = k.x - 2; t.rcContact.right = k.x + 2; t.rcContact.top = k.y - 2; t.rcContact.bottom = k.y + 2;
        t.orientation = 90; t.pressure = 32000;
        return t;
    }

    // Windows wymaga, zeby w kazdej porcji byly wszystkie trzymane palce
    static void Wyslij() {
        if (akt.Count == 0) return;
        var arr = new List<POINTER_TOUCH_INFO>();
        foreach (var k in akt.Values) arr.Add(Info(k));
        if (!InjectTouchInput((uint)arr.Count, arr.ToArray()) && !mysz) {
            mysz = true;
            Console.Error.WriteLine("dotyk niedostepny (" + Marshal.GetLastWin32Error() + "), uzywam myszy");
        }
        var puszczone = new List<string>();
        foreach (var p in akt) {
            if ((p.Value.flags & UP) != 0) puszczone.Add(p.Key);
            else p.Value.flags = UPDATE | INRANGE | INCONTACT;
        }
        foreach (var id in puszczone) akt.Remove(id);
    }

    static void Mysz(char co, string id, int x, int y) {
        if (co == 'd') { if (myszId != null) return; myszId = id; SetCursorPos(x, y); mouse_event(0x2, 0, 0, 0, UIntPtr.Zero); }
        else if (id != myszId) return;
        else if (co == 'm') SetCursorPos(x, y);
        else if (co == 'u') { SetCursorPos(x, y); mouse_event(0x4, 0, 0, 0, UIntPtr.Zero); myszId = null; }
    }

    public static void Run() {
        try { SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch { }
        if (!InitializeTouchInjection(10, 1)) { mysz = true; Console.Error.WriteLine("brak InitializeTouchInjection, uzywam myszy"); }
        // trzymany palec trzeba odswiezac, inaczej Windows go anuluje
        new Thread(() => { while (true) { Thread.Sleep(80); lock (zamek) { if (!mysz) Wyslij(); } } }) { IsBackground = true }.Start();
        string line;
        while ((line = Console.In.ReadLine()) != null) {
            var a = line.Trim().Split(' ');
            if (a.Length == 0 || a[0].Length == 0) continue;
            lock (zamek) {
                if (a[0] == "c") {
                    if (myszId != null) { mouse_event(0x4, 0, 0, 0, UIntPtr.Zero); myszId = null; }
                    foreach (var kk in akt.Values) kk.flags = UP;
                    if (!mysz) Wyslij();
                    akt.Clear();
                    continue;
                }
                if (a.Length < 4) continue;
                char co = a[0][0]; string id = a[1]; int x, y;
                if (!int.TryParse(a[2], out x) || !int.TryParse(a[3], out y)) continue;
                if (mysz) { Mysz(co, id, x, y); continue; }
                Kontakt k;
                if (co == 'd') {
                    if (akt.Count >= 10 || akt.ContainsKey(id)) continue;
                    uint pid = 0;
                    while (true) { bool zajety = false; foreach (var q in akt.Values) if (q.pid == pid) zajety = true; if (!zajety) break; pid++; }
                    akt[id] = new Kontakt { pid = pid, x = x, y = y, flags = DOWN | INRANGE | INCONTACT };
                } else if (akt.TryGetValue(id, out k)) {
                    k.x = x; k.y = y;
                    if (co == 'u') k.flags = UP;
                    else if ((k.flags & DOWN) == 0) k.flags = UPDATE | INRANGE | INCONTACT;
                } else continue;
                Wyslij();
                if (mysz) Mysz(co, id, x, y);   // pierwsza proba sie nie udala - ta sama akcja mysza
            }
        }
    }
}
'@
[MsDotyk]::Run()
