using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media.Imaging;
namespace Onset;

/// Everything that talks to Windows directly.
static class Native {
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll", SetLastError = true)] public static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint key);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
    [DllImport("user32.dll", SetLastError = true)] public static extern bool AddClipboardFormatListener(IntPtr h);
    [DllImport("user32.dll")] public static extern bool RemoveClipboardFormatListener(IntPtr h);
    [DllImport("user32.dll")] public static extern bool LockWorkStation();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, string l, uint flags, uint ms, out IntPtr r);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, int x, int y, uint d, nint e);
    [DllImport("user32.dll")] public static extern void keybd_event(byte k, byte s, uint f, nint e);
    [DllImport("shell32.dll")] public static extern int SHQueryUserNotificationState(out int state);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SHEmptyRecycleBin(IntPtr h, string? root, uint flags);
    [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint f);
    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
    [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref MemoryStatus m);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr h);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)] static extern void SHCreateItemFromParsingName(string path, IntPtr ctx, in Guid iid, out IShellItemImageFactory item);

    [StructLayout(LayoutKind.Sequential)] struct MemoryStatus { public uint Length, Load; public ulong Total, Free, PageTotal, PageFree, VirtualTotal, VirtualFree, Extended; }
    [StructLayout(LayoutKind.Sequential)] struct Size { public int W, H; }
    [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellItemImageFactory { [PreserveSig] int GetImage(Size size, int flags, out IntPtr bitmap); }

    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, in int v, int size);
    /// A dark title bar in the window's own color, where Windows supports it.
    public static void DarkTitle(IntPtr h, int bgr) { DwmSetWindowAttribute(h, 20, 1, 4); DwmSetWindowAttribute(h, 35, bgr, 4); }

    /// Keeps a window out of Alt+Tab, and stops it from taking the keyboard away from the app in use.
    public static void Float(IntPtr h) => SetWindowLong(h, -20, GetWindowLong(h, -20) | 0x80 | 0x08000000);

    /// A full screen app, game or presentation is showing.
    public static bool FullScreen {
        get {
            if (SHQueryUserNotificationState(out var s) == 0 && s is 3 or 4) return true;
            var h = GetForegroundWindow(); if (h == 0 || h == GetShellWindow() || !GetWindowRect(h, out var w)) return false;
            var name = new System.Text.StringBuilder(64); GetClassName(h, name, 64); if (name.ToString() is "Progman" or "WorkerW" or "Shell_TrayWnd" or "Windows.UI.Core.CoreWindow") return false; // the desktop, Start and Search
            var m = new MonitorInfo { Size = Marshal.SizeOf<MonitorInfo>() }; if (!GetMonitorInfo(MonitorFromWindow(h, 2), ref m) || (m.Flags & 1) == 0) return false;
            return w.L <= m.All.L && w.T <= m.All.T && w.R >= m.All.R && w.B >= m.All.B && (GetWindowLong(h, -16) & 0x00C00000) != 0x00C00000; // covers the main screen and has no title bar
        }
    }
    [StructLayout(LayoutKind.Sequential)] public struct Box { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct MonitorInfo { public int Size; public Box All, Work; public int Flags; }
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out Box r);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint f);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr m, ref MonitorInfo i);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out long p);
    [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(long p);

    static bool awake;
    /// Must be called on the main thread: Windows ties the request to the thread that made it.
    public static bool Awake { get => awake; set { awake = value; SetThreadExecutionState(0x80000000 | (value ? 3u : 0)); } }

    const string Theme = @"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize";
    public static bool Dark {
        get => Microsoft.Win32.Registry.CurrentUser.OpenSubKey(Theme)?.GetValue("AppsUseLightTheme") is 0;
        set {
            using var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(Theme);
            k.SetValue("AppsUseLightTheme", value ? 0 : 1); k.SetValue("SystemUsesLightTheme", value ? 0 : 1);
            SendMessageTimeout(0xffff, 0x1A, 0, "ImmersiveColorSet", 2, 200, out _);
        }
    }
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    public static bool AtLogin {
        get => Microsoft.Win32.Registry.CurrentUser.OpenSubKey(RunKey)?.GetValue("Onset") != null;
        set { using var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(RunKey); if (value) k.SetValue("Onset", $"\"{Environment.ProcessPath}\""); else k.DeleteValue("Onset", false); }
    }

    static long lastIdle, lastAll;
    /// Processor use since the previous call, from 0 to 1.
    public static double Cpu() {
        if (!GetSystemTimes(out var idle, out var kernel, out var user)) return 0;
        long all = kernel + user, di = idle - lastIdle, da = all - lastAll; var first = lastAll == 0; lastIdle = idle; lastAll = all;
        return first || da <= 0 ? 0 : Math.Clamp(1 - (double)di / da, 0, 1);
    }
    public static (double used, double total) Memory() {
        var m = new MemoryStatus { Length = (uint)Marshal.SizeOf<MemoryStatus>() };
        return GlobalMemoryStatusEx(ref m) ? (m.Total - m.Free, m.Total) : (0, 1);
    }
    /// The icon Windows shows for a file or a Start menu app.
    public static BitmapSource? Icon(string path, int size, bool preview = false) {
        IntPtr b = 0; IShellItemImageFactory? f = null;
        try {
            SHCreateItemFromParsingName(path, 0, typeof(IShellItemImageFactory).GUID, out f);
            if (f.GetImage(new Size { W = size, H = size }, preview ? 0 : 4, out b) != 0 || b == 0) return null;
            var s = Imaging.CreateBitmapSourceFromHBitmap(b, 0, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions()); s.Freeze(); return s;
        } catch (Exception e) when (e is COMException or IOException or ArgumentException or UnauthorizedAccessException) { return null; }
        finally { if (b != 0) DeleteObject(b); if (f != null) Marshal.ReleaseComObject(f); }
    }
}

/// The volume of the current output, with a call back when anything changes it.
sealed class Volume : IDisposable {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class Enumerator;
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDevices { [PreserveSig] int EnumAudioEndpoints(int flow, int mask, out IntPtr all); [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IDevice d); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDevice { [PreserveSig] int Activate(in Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); [PreserveSig] int OpenPropertyStore(int a, out IntPtr s); [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id); }
    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IEndpoint {
        [PreserveSig] int RegisterControlChangeNotify(ICallback c); [PreserveSig] int UnregisterControlChangeNotify(ICallback c); [PreserveSig] int GetChannelCount(out uint n);
        [PreserveSig] int SetMasterVolumeLevel(float db, in Guid ctx); [PreserveSig] int SetMasterVolumeLevelScalar(float v, in Guid ctx);
        [PreserveSig] int GetMasterVolumeLevel(out float db); [PreserveSig] int GetMasterVolumeLevelScalar(out float v);
        [PreserveSig] int SetChannelVolumeLevel(uint c, float db, in Guid ctx); [PreserveSig] int SetChannelVolumeLevelScalar(uint c, float v, in Guid ctx);
        [PreserveSig] int GetChannelVolumeLevel(uint c, out float db); [PreserveSig] int GetChannelVolumeLevelScalar(uint c, out float v);
        [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool m, in Guid ctx); [PreserveSig] int GetMute([MarshalAs(UnmanagedType.Bool)] out bool m);
    }
    [ComImport, Guid("657804FA-D6AD-4496-8A60-352752AF4F89"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface ICallback { [PreserveSig] int OnNotify(IntPtr data); }
    sealed class Listener(Action a) : ICallback { public int OnNotify(IntPtr d) { a(); return 0; } }

    readonly IDevices? devices; readonly Listener listener; IEndpoint? end; string? id; static readonly Guid none = Guid.Empty;
    public Volume(Action changed) {
        listener = new Listener(changed);
        try { devices = (IDevices)new Enumerator(); } catch (COMException) { }
        Follow();
    }
    /// Moves to the current default output. Returns true when it changed.
    public bool Follow() {
        IDevice? d = null; string? now = null;
        if (devices != null && devices.GetDefaultAudioEndpoint(0, 1, out d) == 0) d.GetId(out now); else d = null;
        if (now == id) return false;
        Drop(); id = now;
        if (d != null && d.Activate(typeof(IEndpoint).GUID, 23, 0, out var o) == 0) { end = (IEndpoint)o; end.RegisterControlChangeNotify(listener); }
        return true;
    }
    public bool Ready => end != null;
    public double Level { get => end != null && end.GetMasterVolumeLevelScalar(out var v) == 0 ? v : 0; set => end?.SetMasterVolumeLevelScalar((float)Math.Clamp(value, 0, 1), none); }
    public bool Muted { get => end != null && end.GetMute(out var m) == 0 && m; set => end?.SetMute(value, none); }
    void Drop() { end?.UnregisterControlChangeNotify(listener); end = null; }
    public void Dispose() => Drop();
}
