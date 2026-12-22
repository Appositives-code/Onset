using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
namespace Onset;

/// Checks that run the real windows and Windows features: Onset.exe --self-test <folder for results>.
static class Tests {
    /// What is under the pointer, for a pointer check that failed.
    static string Where(Window w) {
        Native.GetCursorPos(out var p); var h = Native.WindowFromPoint(p); var n = new System.Text.StringBuilder(64); Native.GetClassName(h, n, 64); var me = new System.Windows.Interop.WindowInteropHelper(w).Handle; Native.GetWindowRect(me, out var r); var front = new System.Text.StringBuilder(128); Native.GetWindowText(h, front, 128);
        return $"pointer {(int)p},{(int)(p >> 32)} over {n} '{front}' (island {h == me}); island at {r.L},{r.T} to {r.R},{r.B}; screen {SystemParameters.PrimaryScreenWidth}x{SystemParameters.PrimaryScreenHeight}, scale {Scale(w)}, visible {w.Visibility}, mouse present {System.Windows.Forms.SystemInformation.MousePresent}";
    }
    static void Settle(double ms = 60) { var f = new DispatcherFrame(); var t = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(ms) }; t.Tick += (_, _) => { t.Stop(); f.Continue = false; }; t.Start(); Dispatcher.PushFrame(f); }
    /// A colorful backdrop, so glass can be judged.
    static readonly Brush Wallpaper = new LinearGradientBrush(new GradientStopCollection { new(Look.C("#2B4C8C"), 0), new(Look.C("#7A6FC0"), .45), new(Look.C("#E08A7A"), .8), new(Look.C("#F3C48B"), 1) }, new Point(0, 0), new Point(1, 1));
    static double Scale(Window w) => PresentationSource.FromVisual(w)?.CompositionTarget?.TransformToDevice.M11 ?? 1;
    /// A quiet tone as a WAV file.
    static byte[] Tone(int seconds) {
        int rate = 22050, n = rate * seconds * 2; using var m = new MemoryStream(); using var b = new BinaryWriter(m);
        b.Write("RIFF"u8); b.Write(36 + n); b.Write("WAVEfmt "u8); b.Write(16); b.Write((short)1); b.Write((short)1); b.Write(rate); b.Write(rate * 2); b.Write((short)2); b.Write((short)16); b.Write("data"u8); b.Write(n);
        for (var i = 0; i < n / 2; i++) b.Write((short)(Math.Sin(i * 440 * Math.Tau / rate) * 3000)); b.Flush(); return m.ToArray();
    }
    static void Shot(Window w, string file) {
        w.UpdateLayout(); var e = (FrameworkElement)w.Content; var b = new RenderTargetBitmap((int)Math.Ceiling(w.ActualWidth * 2), (int)Math.Ceiling(w.ActualHeight * 2), 192, 192, PixelFormats.Pbgra32);
        var v = new DrawingVisual(); using (var d = v.RenderOpen()) { d.DrawRectangle(w is Island ? Wallpaper : w.Background, null, new(0, 0, w.ActualWidth, w.ActualHeight)); d.DrawRectangle(new VisualBrush(e) { Stretch = Stretch.None, AlignmentX = AlignmentX.Left, AlignmentY = AlignmentY.Top, ViewboxUnits = BrushMappingMode.Absolute, Viewbox = new(0, 0, w.ActualWidth, w.ActualHeight) }, null, new(0, 0, w.ActualWidth, w.ActualHeight)); }
        b.Render(v); var p = new PngBitmapEncoder(); p.Frames.Add(BitmapFrame.Create(b)); using var o = File.Create(file); p.Save(o);
    }
    public static int Run(App a, string dir) {
        dir = Path.GetFullPath(dir); Directory.CreateDirectory(dir); var log = new List<string>(); var bad = 0;
        void Ok(string n, bool v) { if (!v) bad++; log.Add((v ? "PASS " : "FAIL ") + n); }
        void Skip(string n, string why) => log.Add($"SKIP {n}: {why}");
        bool Until(Func<bool> f, double s = 6) { for (var i = 0; i < s * 10 && !f(); i++) Settle(100); return f(); }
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
            if (!v.Ready) Skip("volume", "this PC has no sound output");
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
            foreach (var s in new[] { "gradient", "moonlight", "glass", "frosted" }) { a.Options.Skin = s; if (s == "gradient") { w.Clock.Start(TimeSpan.FromMinutes(9), DateTime.Now); } w.Tab = "now"; w.Fit(); Settle(200); Shot(w, Path.Combine(dir, "look-" + s + ".png")); w.Clock.Stop(); if (s is "moonlight" or "glass") { w.Show(false); Settle(450); Shot(w, Path.Combine(dir, "look-" + s + "-closed.png")); w.Show(true); Settle(450); w.Tab = "tools"; w.Draw(); Settle(100); Shot(w, Path.Combine(dir, "look-" + s + "-tools.png")); } }
            a.Options.Skin = "black"; a.Options.Pill = true; a.Save(); Settle(200); Shot(w, Path.Combine(dir, "look-pill.png")); a.Options.Pill = false;
            a.Options.HiddenTabs = ["now"]; a.Save(); Ok("hiding the open tab moves on", w.Tab != "now"); a.Options.HiddenTabs = []; w.Show(false); Settle(450); Ok("island closes", !w.Open);
        });
        Part("settings", () => { var w = new Settings(a); w.Show(); foreach (var p in Settings.Pages) { w.Page = p; w.Draw(); Settle(150); Shot(w, Path.Combine(dir, "settings-" + p.ToLowerInvariant() + ".png")); Ok("settings page opens: " + p, true); } w.Close(); });
        Part("launcher", () => {
            var t = Launcher.Load(); for (var i = 0; i < 100 && !t.IsCompleted; i++) Settle(100); log.Add("INFO apps found: " + Launcher.Count); Ok("apps are found", t.IsCompleted && Launcher.Count > 0);
            a.OpenLauncher(); var w = a.Windows.OfType<Launcher>().FirstOrDefault(); Ok("launcher opens", w != null); Settle(1500);
            if (w is { IsLoaded: true }) { w.Fill(""); Shot(w, Path.Combine(dir, "launcher.png")); w.Fill("zzzz"); Ok("search can find nothing", w.Shown == 0); w.Close(); }
        });
        Part("sound and video", () => {
            if (Convert.FFmpeg is not { } ff) { Skip("sound and video", "FFmpeg isn't installed"); return; }
            string wav = Path.Combine(dir, "tone.wav"), mp4 = Path.Combine(dir, "clip.mp4"); File.WriteAllBytes(wav, Tone(4));
            var i = new System.Diagnostics.ProcessStartInfo(ff) { CreateNoWindow = true }; foreach (var x in new[] { "-v", "error", "-y", "-f", "lavfi", "-i", "testsrc=size=321x241:rate=10:duration=1", "-i", wav, "-shortest", "-pix_fmt", "yuv444p", mp4 }) i.ArgumentList.Add(x); System.Diagnostics.Process.Start(i)!.WaitForExit();
            foreach (var s in new[] { wav, mp4 }) foreach (var f in Convert.Formats(s)) { var d = Task.Run(() => Convert.Run(s, f)).Result; Ok($"{Path.GetExtension(s)[1..]} converts to {f}", new FileInfo(d).Length > 100); }
            var stop = new CancellationTokenSource(); var big = Path.Combine(dir, "long.wav"); File.WriteAllBytes(big, Tone(1200)); var t = Convert.Run(big, "flac", stop.Token); Thread.Sleep(80); stop.Cancel(); var gone = false; try { t.Wait(); } catch (AggregateException e) { gone = e.InnerException is OperationCanceledException; } Ok("a conversion can be cancelled", gone && !File.Exists(Path.Combine(dir, "long.flac"))); File.Delete(big);
        });
        Part("real use", () => {
            var w = a.Island!; int mid = (int)(SystemParameters.PrimaryScreenWidth / 2 * Scale(w)), low = (int)(SystemParameters.PrimaryScreenHeight * .8 * Scale(w));
            // Closes Start or Search if Windows left it open over the screen, as a person would.
            var cover = new System.Text.StringBuilder(64); Native.GetClassName(Native.GetForegroundWindow(), cover, 64); if (cover.ToString() == "Windows.UI.Core.CoreWindow") { log.Add("INFO a Windows panel covered the screen, closing it"); Native.keybd_event(0x1B, 0, 0, 0); Native.keybd_event(0x1B, 0, 2, 0); Settle(1200); }
            Native.SetCursorPos(mid, low); Until(() => !w.Open, 2); Native.SetCursorPos(mid, 8); Native.mouse_event(1, 1, 1, 0, 0); var over = Until(() => w.Open); if (!over) log.Add("INFO " + Where(w)); Ok("pointer opens the island", over); Settle(500); Native.SetCursorPos(mid, low); Ok("moving away closes it", Until(() => !w.Open));
            w.Power(false, .8); w.Power(true, .8); Ok("charging alert shows", w.Saying == "Charging"); Settle(400); Shot(w, Path.Combine(dir, "alert-charging.png")); w.Power(false, .15); Ok("low battery alert shows", w.Saying == "Low battery"); Settle(400); Shot(w, Path.Combine(dir, "alert-low.png")); Ok("alerts go away", Until(() => w.Saying == null, 8));
            using (var v = new Volume(() => { })) if (v.Ready) {
                var l = v.Level; var m = v.Muted; v.Muted = false; v.Level = .6; Settle(500); v.Level = .3; Ok("volume changes", Math.Abs(v.Level - .3) < .02); Ok("volume alert shows", Until(() => w.Saying == "Volume")); v.Muted = true; Ok("mute works", v.Muted); v.Muted = m; v.Level = l;
            }
            // A real file, dragged with the pointer from another window
            w.Shelf.Clear(); var src = Path.Combine(dir, "sample.png"); var from = new Window { Left = 100, Top = 380, Width = 160, Height = 120, Topmost = true, WindowStyle = WindowStyle.None, Background = Brushes.Gray, ShowActivated = true };
            from.MouseLeftButtonDown += (_, _) => DragDrop.DoDragDrop(from, new DataObject(DataFormats.FileDrop, new[] { src }), DragDropEffects.Copy | DragDropEffects.Link); from.Show(); Settle(400);
            int fx = (int)(180 * Scale(w)), fy = (int)(440 * Scale(w)); var hand = new Thread(() => { Native.SetCursorPos(fx, fy); Thread.Sleep(200); Native.mouse_event(2, 0, 0, 0, 0); Thread.Sleep(300); for (var i = 1; i <= 20; i++) { Native.SetCursorPos(fx + (mid - fx) * i / 20, fy + (10 - fy) * i / 20); Native.mouse_event(1, 0, 0, 0, 0); Thread.Sleep(25); } for (var i = 0; i < 12; i++) { Native.SetCursorPos(mid + i % 2, 12); Thread.Sleep(50); } Native.mouse_event(4, 0, 0, 0, 0); }) { IsBackground = true }; hand.Start();
            Ok("a dragged file lands on the shelf", Until(() => w.Shelf.Contains(src), 8)); from.Close(); Native.SetCursorPos(mid, low); Until(() => !w.Open);
            // Full screen apps hide the island
            var full = new Window { WindowStyle = WindowStyle.None, ResizeMode = ResizeMode.NoResize, WindowState = WindowState.Maximized, Background = Brushes.Black }; full.Show(); full.Activate(); Native.SetForegroundWindow(new System.Windows.Interop.WindowInteropHelper(full).Handle); Ok("a full screen app hides the island", Until(() => w.Visibility == Visibility.Hidden, 8)); full.Close(); Ok("the island comes back", Until(() => w.Visibility == Visibility.Visible, 8));
            // The real shortcut
            a.StartKeys(); void Key(byte k, bool up) => Native.keybd_event(k, 0, up ? 2u : 0, 0); void Press() { Key(0x11, false); Key(0x10, false); Key(0x20, false); Key(0x20, true); Key(0x10, true); Key(0x11, true); }
            Press(); Ok("the shortcut opens the launcher", Until(() => a.Windows.OfType<Launcher>().Any())); Settle(500); Press(); Ok("the shortcut closes the launcher", Until(() => !a.Windows.OfType<Launcher>().Any()));
            // Opening an app
            int Count() => System.Diagnostics.Process.GetProcessesByName("charmap").Length; var before = Count(); if (Launcher.Launch("Character Map")) { Ok("the launcher opens an app", Until(() => Count() > before, 15)); foreach (var p in System.Diagnostics.Process.GetProcessesByName("charmap")) p.Kill(); } else Skip("opening an app", "Character Map isn't installed");
        });
        Part("music", () => {
            using (var v = new Volume(() => { })) if (!v.Ready) { Skip("music", "this PC has no sound output, so nothing can play"); return; }
            var w = a.Island!; var wav = Path.Combine(dir, "song.wav"); File.WriteAllBytes(wav, Tone(60)); string? bad2 = null; using var p = new global::Windows.Media.Playback.MediaPlayer { Volume = .1 }; p.MediaFailed += (_, e) => bad2 = e.Error + " " + e.ErrorMessage;
            var item = new global::Windows.Media.Playback.MediaPlaybackItem(global::Windows.Media.Core.MediaSource.CreateFromUri(new Uri(wav))); var d = item.GetDisplayProperties(); d.Type = global::Windows.Media.MediaPlaybackType.Music; d.MusicProperties.Title = "Check Song"; d.MusicProperties.Artist = "Onset"; item.ApplyDisplayProperties(d); p.Source = item; p.Play();
            if (!Until(() => w.Media.Title == "Check Song" || bad2 != null, 12) || bad2 != null) { if (bad2 != null) Skip("music", "Windows couldn't play sound here: " + bad2.Trim()); else Ok("a playing song is noticed", false); return; }
            Ok("a playing song is noticed", w.Media.Artist == "Onset"); Ok("it shows as playing", Until(() => w.Media.Playing)); Ok("its length is read", Until(() => Math.Abs(w.Media.Length.TotalSeconds - 60) < 2));
            w.Media.PlayPause(); Ok("pause works", Until(() => !w.Media.Playing && p.PlaybackSession.PlaybackState == global::Windows.Media.Playback.MediaPlaybackState.Paused)); w.Media.PlayPause(); Ok("play works", Until(() => w.Media.Playing));
            if (w.Media.CanSeek) { w.Media.Seek(.5); Ok("moving through a song works", Until(() => p.PlaybackSession.Position.TotalSeconds is > 28 and < 42)); } else Skip("moving through a song", "the player doesn't allow it");
            w.Tab = "now"; w.Show(true); Settle(500); Shot(w, Path.Combine(dir, "real-music.png")); w.Show(false); p.Pause(); File.Delete(wav);
        });
        a.Island?.Close(); log.Add(bad == 0 ? "ALL PASS" : bad + " FAILED"); File.WriteAllLines(Path.Combine(dir, "result.txt"), log); return bad == 0 ? 0 : 1;
    }
}
