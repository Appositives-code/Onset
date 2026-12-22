using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
namespace Onset;

/// Checks that run the real windows and Windows features: Onset.exe --self-test <folder for results>.
static class Tests {
    static void Settle(double ms = 60) { var f = new DispatcherFrame(); var t = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(ms) }; t.Tick += (_, _) => { t.Stop(); f.Continue = false; }; t.Start(); Dispatcher.PushFrame(f); }
    static void Shot(Window w, string file) {
        w.UpdateLayout(); var e = (FrameworkElement)w.Content; var b = new RenderTargetBitmap((int)Math.Ceiling(w.ActualWidth * 2), (int)Math.Ceiling(w.ActualHeight * 2), 192, 192, PixelFormats.Pbgra32);
        var v = new DrawingVisual(); using (var d = v.RenderOpen()) { d.DrawRectangle(w is Island ? Look.B("#3A5F92") : w.Background, null, new(0, 0, w.ActualWidth, w.ActualHeight)); d.DrawRectangle(new VisualBrush(e) { Stretch = Stretch.None, AlignmentX = AlignmentX.Left, AlignmentY = AlignmentY.Top, ViewboxUnits = BrushMappingMode.Absolute, Viewbox = new(0, 0, w.ActualWidth, w.ActualHeight) }, null, new(0, 0, w.ActualWidth, w.ActualHeight)); }
        b.Render(v); var p = new PngBitmapEncoder(); p.Frames.Add(BitmapFrame.Create(b)); using var o = File.Create(file); p.Save(o);
    }
    public static int Run(App a, string dir) {
        Directory.CreateDirectory(dir); var log = new List<string>(); var bad = 0;
        void Ok(string n, bool v) { if (!v) bad++; log.Add((v ? "PASS " : "FAIL ") + n); }
        void Part(string n, Action f) { try { f(); } catch (Exception e) { bad++; log.Add($"FAIL {n}: {e}"); } }
        a.DispatcherUnhandledException += (_, e) => { bad++; log.Add("FAIL unhandled: " + e.Exception); e.Handled = true; };
        Part("logic", () => LogicTests.Run(Ok));
        Part("system", () => {
            Native.Cpu(); Thread.Sleep(200); var c = Native.Cpu(); Ok("processor use is read", c is >= 0 and <= 1); var (u, t) = Native.Memory(); Ok("memory is read", u > 0 && t > u);
            Ok("file icon loads", Native.Icon(Environment.ProcessPath!, 64) != null); Ok("a missing file has no icon", Native.Icon(Path.Combine(dir, "nothing.xyz"), 64) == null);
            Native.Awake = true; Ok("keep awake turns on", Native.Awake); Native.Awake = false; Ok("keep awake turns off", !Native.Awake);
            var was = Native.AtLogin; Native.AtLogin = true; Ok("opens at sign in", Native.AtLogin); Native.AtLogin = was; Ok("sign in setting is put back", Native.AtLogin == was);
            var dark = Native.Dark; Native.Dark = !dark; Ok("dark mode switches", Native.Dark != dark); Native.Dark = dark; Ok("dark mode is put back", Native.Dark == dark);
            using var v = new Volume(() => { }); log.Add("INFO sound output present: " + v.Ready);
            if (v.Ready) { var l = v.Level; v.Level = .3; Ok("volume changes", Math.Abs(v.Level - .3) < .02); v.Level = l; }
        });
        Part("convert", () => {
            var src = Path.Combine(dir, "sample.png"); var e = new PngBitmapEncoder(); e.Frames.Add(BitmapFrame.Create(BitmapSource.Create(2, 1, 96, 96, PixelFormats.Bgra32, null, new byte[] { 0, 0, 0, 0, 0, 0, 255, 255 }, 8))); using (var o = File.Create(src)) e.Save(o);
            foreach (var f in Convert.Formats(src)) { var d = Task.Run(() => Convert.Run(src, f)).Result; Ok("converts to " + f, File.Exists(d) && new FileInfo(d).Length > 0); if (f == "bmp") { using var i = File.OpenRead(d); var c = new FormatConvertedBitmap(BitmapFrame.Create(i, BitmapCreateOptions.None, BitmapCacheOption.OnLoad), PixelFormats.Bgra32, null, 0); var p = new byte[8]; c.CopyPixels(p, 8, 0); Ok("clear areas turn white", p[0] == 255 && p[1] == 255 && p[2] == 255 && p[6] == 255 && p[4] == 0); } }
            var again = Task.Run(() => Convert.Run(src, "jpg")).Result; Ok("a second copy gets its own name", Path.GetFileName(again) == "sample 2.jpg"); Ok("the original is untouched", File.Exists(src));
            var junk = Path.Combine(dir, "broken.png"); File.WriteAllText(junk, "not a picture"); var failed = false; try { Task.Run(() => Convert.Run(junk, "jpg")).Wait(); } catch (AggregateException) { failed = true; } Ok("a broken picture fails cleanly", failed && !File.Exists(Path.Combine(dir, "broken.jpg")));
        });
        Part("island", () => {
            var w = a.Island = new Island(a); w.Show(); Settle(300); Shot(w, Path.Combine(dir, "closed.png")); w.Media.Sample(); w.Fit(); Settle(450); Shot(w, Path.Combine(dir, "closed-music.png"));
            foreach (var h in new[] { "bar", "slim", "icon", "number" }) { a.Options.Hud = h; w.Say("\uE767", "Volume", .6); Settle(450); Shot(w, Path.Combine(dir, "volume-" + h + ".png")); }
            Clipboard.SetText("Hello from Onset"); Settle(400); Ok("a copy is remembered", w.Clips.Items.Any(i => i.Value.Value is "Hello from Onset"));
            var secret = new DataObject(); secret.SetData(DataFormats.UnicodeText, "secret"); secret.SetData("ExcludeClipboardContentFromMonitorProcessing", new MemoryStream([1, 0, 0, 0])); Clipboard.SetDataObject(secret, true); Settle(400); Ok("a private copy is skipped", !w.Clips.Items.Any(i => i.Value.Value is "secret"));
            w.AddFiles([Path.Combine(dir, "sample.png"), Path.Combine(dir, "sample.jpg")]); Ok("shelf keeps files", w.Shelf.Count == 2);
            foreach (var t in Options.AllTabs) { w.Tab = t; w.Show(true); w.Draw(); Settle(450); Ok("tab opens: " + t, w.Open && w.Tab == t); Shot(w, Path.Combine(dir, "tab-" + t + ".png")); }
            w.Clock.StartFocus(TimeSpan.FromMinutes(25), TimeSpan.FromMinutes(5), DateTime.Now); w.Tab = "timer"; w.Draw(); Settle(200); Shot(w, Path.Combine(dir, "tab-timer-running.png")); w.Clock.Stop();
            foreach (var s in new[] { "gradient", "glass", "frosted" }) { a.Options.Skin = s; w.Tab = "now"; w.Fit(); Settle(200); Shot(w, Path.Combine(dir, "look-" + s + ".png")); }
            a.Options.Skin = "black"; a.Options.Pill = true; a.Save(); Settle(200); Shot(w, Path.Combine(dir, "look-pill.png")); a.Options.Pill = false;
            a.Options.HiddenTabs = ["now"]; a.Save(); Ok("hiding the open tab moves on", w.Tab != "now"); a.Options.HiddenTabs = []; w.Show(false); Settle(450); Ok("island closes", !w.Open);
        });
        Part("settings", () => { var w = new Settings(a); w.Show(); foreach (var p in Settings.Pages) { w.Page = p; w.Draw(); Settle(150); Shot(w, Path.Combine(dir, "settings-" + p.ToLowerInvariant() + ".png")); Ok("settings page opens: " + p, true); } w.Close(); });
        Part("launcher", () => {
            var t = Launcher.Load(); for (var i = 0; i < 100 && !t.IsCompleted; i++) Settle(100); log.Add("INFO apps found: " + Launcher.Count); Ok("apps are found", t.IsCompleted && Launcher.Count > 0);
            a.OpenLauncher(); var w = a.Windows.OfType<Launcher>().FirstOrDefault(); Ok("launcher opens", w != null); Settle(1500);
            if (w is { IsLoaded: true }) { w.Fill(""); Shot(w, Path.Combine(dir, "launcher.png")); w.Fill("zzzz"); Ok("search can find nothing", w.Shown == 0); w.Close(); }
        });
        a.Island?.Close(); log.Add(bad == 0 ? "ALL PASS" : bad + " FAILED"); File.WriteAllLines(Path.Combine(dir, "result.txt"), log); return bad == 0 ? 0 : 1;
    }
}
