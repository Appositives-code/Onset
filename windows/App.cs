using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Forms = System.Windows.Forms;
namespace Onset;

sealed class App : Application {
    public Options Options = new Options().Clean(); public Island? Island; Settings? settings; Launcher? launcher; Forms.NotifyIcon? tray; HwndSource? keys; bool test;
    static readonly string Folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Onset"), Store = Path.Combine(Folder, "options.json");
    readonly DispatcherTimer later = new() { Interval = TimeSpan.FromMilliseconds(400) };

    [STAThread] static int Main(string[] args) {
        var a = new App { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        a.Resources = Controls.Styles; a.Tint();
        if (args is ["--self-test", var dir]) { a.test = true; return Tests.Run(a, dir); }
        using var one = new Mutex(true, "Onset.OneCopy", out var first); if (!first) return 0;
        a.Begin(); return a.Run();
    }
    void Begin() {
        try { if (File.Exists(Store)) Options = Options.Read(File.ReadAllText(Store)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        later.Tick += (_, _) => { later.Stop(); Write(); }; Exit += (_, _) => { if (later.IsEnabled) Write(); if (tray != null) tray.Visible = false; tray?.Dispose(); };
        Tint(); Island = new(this); Island.Show(); _ = Launcher.Load();
        StartKeys();
        var menu = new Forms.ContextMenuStrip(); menu.Items.Add("All apps", null, (_, _) => OpenLauncher()); menu.Items.Add("Settings", null, (_, _) => OpenSettings()); menu.Items.Add("Quit Onset", null, (_, _) => Shutdown());
        tray = new() { Icon = TrayIcon(), Text = "Onset", ContextMenuStrip = menu, Visible = true }; tray.DoubleClick += (_, _) => OpenSettings();
    }
    public void StartKeys() {
        keys = new(new HwndSourceParameters("Onset keys") { ParentWindow = -3 }); keys.AddHook((IntPtr h, int m, IntPtr w, IntPtr l, ref bool done) => { if (m == 0x312) { done = true; OpenLauncher(); } return 0; }); Keys();
    }
    void Write() { try { Directory.CreateDirectory(Folder); File.WriteAllText(Store + ".new", Options.Write()); File.Move(Store + ".new", Store, true); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { } }
    void Tint() => Resources["Accent"] = Look.B(Options.Accent);
    public void Save() { Options.Clean(); Tint(); Island?.Apply(); if (!test) { later.Stop(); later.Start(); } }
    public void Keys() {
        if (keys == null) return; Native.UnregisterHotKey(keys.Handle, 1);
        if (Options.Launcher && !Native.RegisterHotKey(keys.Handle, 1, 0x4000 | 2 | 4, 0x20)) Island?.Say("\uE783", "Another app uses Ctrl+Shift+Space", null, 4);
    }
    public void OpenSettings() { if (settings == null) { settings = new(this); settings.Closed += (_, _) => settings = null; settings.Show(); } if (settings.WindowState == WindowState.Minimized) settings.WindowState = WindowState.Normal; settings.Activate(); }
    public void OpenLauncher() { if (launcher != null) { launcher.Close(); return; } Island?.Show(false); launcher = new(this); launcher.Closed += (_, _) => launcher = null; launcher.Show(); }
    /// The Onset mark: first light over the horizon.
    public static RenderTargetBitmap Mark(int size) {
        var v = new DrawingVisual(); using (var d = v.RenderOpen()) {
            d.PushTransform(new ScaleTransform(size / 100.0, size / 100.0)); d.PushClip(new RectangleGeometry(new(0, 0, 100, 100), 23, 23));
            d.DrawRectangle(new LinearGradientBrush(Look.C("#141A26"), Look.C("#05070B"), 90), null, new(0, 0, 100, 100));
            d.DrawEllipse(new RadialGradientBrush(Look.C("#D05AA9FF"), Look.C("#005AA9FF")), null, new(50, 60), 58, 30);
            d.DrawEllipse(new LinearGradientBrush(Look.C("#0B1830"), Look.C("#04060A"), 90), new Pen(Brushes.White, 3), new(50, 128), 78, 70);
        }
        var b = new RenderTargetBitmap(size, size, 96, 96, PixelFormats.Pbgra32); b.Render(v); b.Freeze(); return b;
    }
    static System.Drawing.Icon TrayIcon() {
        using var m = new MemoryStream(); var e = new PngBitmapEncoder(); e.Frames.Add(BitmapFrame.Create(Mark(32))); e.Save(m); var png = m.ToArray();
        using var o = new MemoryStream(); using var w = new BinaryWriter(o); w.Write((short)0); w.Write((short)1); w.Write((short)1); w.Write((byte)32); w.Write((byte)32); w.Write((short)0); w.Write((short)1); w.Write((short)32); w.Write(png.Length); w.Write(22); w.Write(png); w.Flush(); o.Position = 0; return new(o);
    }
}
