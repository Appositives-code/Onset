using System.Collections.Specialized;
using System.Globalization;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Forms = System.Windows.Forms;
using static Onset.Look;
namespace Onset;

/// The island at the top of the main screen: a small shape that opens into tabs and shows short alerts.
sealed class Island : Window {
    public record Copy(string Kind, string Label, object Value);
    public static readonly Dictionary<string, (string glyph, string name)> Tabs = new() { ["now"] = ("\uE768", "Now"), ["calendar"] = ("\uE787", "Calendar"), ["shelf"] = ("\uE8B7", "Shelf"), ["clipboard"] = ("\uF0E3", "Clipboard"), ["timer"] = ("\uE916", "Timer"), ["system"] = ("\uE9D9", "System"), ["tools"] = ("\uE90F", "Tools") };
    const double OpenHeight = 216; static readonly string[] RightTabs = ["timer", "system", "tools"];
    readonly App app; readonly Shell shape = new(); readonly Grid stage = new() { ClipToBounds = true };
    readonly DispatcherTimer beat = new() { Interval = TimeSpan.FromSeconds(1) }, close = new() { Interval = TimeSpan.FromMilliseconds(420) }, hush = new() { Interval = TimeSpan.FromSeconds(2) };
    public readonly Media Media; public readonly Countdown Clock = new(); public readonly History<Copy> Clips = new(40); public readonly List<string> Shelf = [];
    readonly Volume volume; double lastLevel = -1; bool lastMuted, ready, listening; readonly PowerWatch power = new(Plugged); int slow;
    public bool Open { get; private set; }
    public string Tab = "now"; DateTime month = DateTime.Today; (string glyph, string text, double? level)? alert; Action? live; string note = ""; IntPtr handle;
    Options O => app.Options;

    public Island(App a) {
        app = a; Title = "Onset"; WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Clear; Topmost = true; ShowInTaskbar = false; ShowActivated = false; ResizeMode = ResizeMode.NoResize; AllowDrop = true; UseLayoutRounding = true;
        TextOptions.SetTextFormattingMode(this, TextFormattingMode.Ideal);
        Media = new(Dispatcher, fresh => { if (fresh && O.ShowMusic && Media!.Playing && !Open) Say("\uEC4F", Media.Title); else if (!Open || Tab == "now") Draw(); });
        volume = new(() => Dispatcher.BeginInvoke(Heard)); lastLevel = volume.Level; lastMuted = volume.Muted;
        shape.HorizontalAlignment = HorizontalAlignment.Center; shape.VerticalAlignment = VerticalAlignment.Top; shape.Child = stage; Content = new Grid { Children = { shape } };
        shape.MouseEnter += (_, _) => { close.Stop(); if (O.OpenOnHover) Show(true); }; shape.MouseLeave += (_, _) => close.Start(); shape.MouseLeftButtonUp += (_, _) => Show(true);
        close.Tick += (_, _) => { close.Stop(); if (!shape.IsMouseOver) Show(false); };
        hush.Tick += (_, _) => { hush.Stop(); alert = null; Fit(); };
        DragEnter += (_, e) => { if (e.Data.GetDataPresent(DataFormats.FileDrop)) { Tab = "shelf"; close.Stop(); Show(true); } };
        DragOver += (_, e) => { e.Effects = e.Data.GetDataPresent(DataFormats.FileDrop) ? DragDropEffects.Link : DragDropEffects.None; e.Handled = true; };
        DragLeave += (_, _) => close.Start();
        Drop += (_, e) => { if (e.Data.GetData(DataFormats.FileDrop) is string[] f) { AddFiles(f); } };
        beat.Tick += (_, _) => Beat(); SourceInitialized += (_, _) => Ready(); Closed += (_, _) => End();
        Microsoft.Win32.SystemEvents.DisplaySettingsChanged += Moved;
        Place(); Fit(false);
    }
    void Ready() {
        handle = new WindowInteropHelper(this).Handle; Native.Float(handle); HwndSource.FromHwnd(handle).AddHook(Hook); ready = true; Listen(); beat.Start(); _ = Media.Begin();
    }
    void End() { beat.Stop(); volume.Dispose(); if (listening) Native.RemoveClipboardFormatListener(handle); Microsoft.Win32.SystemEvents.DisplaySettingsChanged -= Moved; if (Native.Awake) Native.Awake = false; }
    void Moved(object? s, EventArgs e) => Dispatcher.BeginInvoke(Place);
    IntPtr Hook(IntPtr h, int m, IntPtr w, IntPtr l, ref bool done) { if (m == 0x31D) Dispatcher.BeginInvoke(DispatcherPriority.Background, Copied); return 0; }

    // Size and position
    void Place() { Width = O.OpenWidth + 100; Height = OpenHeight + 60; Left = (SystemParameters.PrimaryScreenWidth - Width) / 2; Top = 0; }
    public void Apply() { Place(); if (ready) Listen(); if (!O.Shown.Contains(Tab)) Tab = O.Shown.First(); Fit(); }
    public void Show(bool on) { if (Open == on) return; Open = on; if (on) { Native.Cpu(); if (!O.Shown.Contains(Tab)) Tab = O.Shown.First(); } else note = ""; Fit(); }
    public void Fit(bool move = true) {
        double w = O.ClosedWidth, h = O.ClosedHeight;
        if (Open) (w, h) = (O.OpenWidth, OpenHeight); else if (alert != null) w = Math.Max(w, O.Hud == "number" ? 240 : 340); else if (Music || Clock.State != Countdown.Phase.Idle) w += 90;
        shape.Pill = O.Pill; shape.Flare = Open ? 14 : 8; shape.Round = Open ? O.Corner : O.Pill ? h / 2 : Math.Min(O.Corner, h * .42); shape.Margin = new(0, O.Pill ? 8 : 0, 0, 0); if (!O.Pill) w += 2 * shape.Flare;
        shape.Fill = Skin(O); shape.Skin = O.Skin; shape.Edge = O.Skin switch { "glass" => GlassRim, "moonlight" => MoonRim, "frosted" => FrostRim, _ => null }; shape.Effect = Open && O.Skin is ("black" or "gradient" or "moonlight") ? Shadow : null; shape.InvalidateArrange(); shape.InvalidateVisual();
        if (double.IsNaN(shape.Width) || !move) { shape.BeginAnimation(WidthProperty, null); shape.BeginAnimation(HeightProperty, null); shape.Width = w; shape.Height = h; } else { To(shape, WidthProperty, w); To(shape, HeightProperty, h); }
        Draw();
    }
    bool Music => O.ShowMusic && Media.Active && Media.Playing;

    // Things that happen by themselves
    static bool Plugged => Forms.SystemInformation.PowerStatus.PowerLineStatus == Forms.PowerLineStatus.Online;
    static double? Battery { get { var p = Forms.SystemInformation.PowerStatus; return p.BatteryChargeStatus.HasFlag(Forms.BatteryChargeStatus.NoSystemBattery) || p.BatteryLifePercent > 1 ? null : p.BatteryLifePercent; } }
    void Beat() {
        var now = DateTime.Now;
        if (Clock.Tick(now) is { } ended) {
            System.Media.SystemSounds.Exclamation.Play();
            Say("\uE916", ended switch { Countdown.Phase.Focus => "Time for a break", Countdown.Phase.Break => "Back to focus", _ => "Time's up" }, null, 6);
        }
        if (++slow % 3 == 0) {
            if (volume.Follow()) { lastLevel = volume.Level; lastMuted = volume.Muted; }
            Visibility = Native.FullScreen ? Visibility.Hidden : Visibility.Visible;
            Power(Plugged, Battery);
        }
        if (Open || Clock.State != Countdown.Phase.Idle) live?.Invoke();
    }
    public void Power(bool plug, double? level) {
        switch (power.Next(plug, level)) { case PowerWatch.News.Charging: Say("\uEA93", "Charging", level); break; case PowerWatch.News.Unplugged: Say("\uE83F", "On battery", level); break; case PowerWatch.News.Low: Say("\uE83F", "Low battery", level, 5); break; }
    }
    public string? Saying => alert?.text;
    void Heard() {
        double v = volume.Level; var m = volume.Muted; if (Math.Abs(v - lastLevel) < .002 && m == lastMuted) return;
        lastLevel = v; lastMuted = m; if (Open) { if (Tab == "tools") Draw(); } else Say(m ? "\uE74F" : "\uE767", "Volume", m ? 0 : v);
    }
    public void Say(string glyph, string text, double? level = null, double seconds = 2) { alert = (glyph, text, level); hush.Stop(); hush.Interval = TimeSpan.FromSeconds(seconds); hush.Start(); if (!Open) Fit(); }

    // Clipboard
    void Listen() {
        if (O.ClipHistory == listening) return;
        listening = O.ClipHistory ? Native.AddClipboardFormatListener(handle) : !Native.RemoveClipboardFormatListener(handle);
        if (!O.ClipHistory) Clips.Items.Clear();
    }
    void Copied() {
        try {
            var d = Clipboard.GetDataObject(); if (d == null) return;
            // Password managers mark what they copy with these, and it must never be kept.
            if (d.GetDataPresent("ExcludeClipboardContentFromMonitorProcessing") || d.GetDataPresent("Clipboard Viewer Ignore")) return;
            if (d.GetData("CanIncludeInClipboardHistory") is MemoryStream s && s.Length >= 4 && s.ReadByte() == 0) return;
            if (Clipboard.ContainsFileDropList()) { var f = Clipboard.GetFileDropList().Cast<string>().ToArray(); if (f.Length > 0) Clips.Add("f" + string.Join("|", f), new("files", f.Length == 1 ? Path.GetFileName(f[0]) : f.Length + " files", f)); }
            else if (Clipboard.ContainsText()) { var t = Clipboard.GetText(); if (t.Trim() != "" && t.Length < 500_000) Clips.Add("t" + t, new("text", string.Join(" ", t[..Math.Min(300, t.Length)].Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries)), t)); }
            else if (Clipboard.ContainsImage() && Clipboard.GetImage() is { } i) { i.Freeze(); Clips.Add("i" + Mark(i), new("image", $"Picture, {i.PixelWidth} × {i.PixelHeight}", i)); }
        } catch (Exception e) when (e is COMException or ExternalException or OutOfMemoryException) { return; } // another app is still using the clipboard
        if (Open && Tab == "clipboard") Draw();
    }
    static string Mark(BitmapSource i) {
        var s = new TransformedBitmap(i, new ScaleTransform(Math.Min(1, 32.0 / i.PixelWidth), Math.Min(1, 32.0 / i.PixelHeight))); var c = new FormatConvertedBitmap(s, PixelFormats.Bgra32, null, 0);
        var b = new byte[c.PixelWidth * c.PixelHeight * 4]; c.CopyPixels(b, c.PixelWidth * 4, 0); return i.PixelWidth + "x" + i.PixelHeight + System.Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(b));
    }
    void Use(Copy c) {
        try {
            if (c.Value is string t) Clipboard.SetText(t); else if (c.Value is BitmapSource i) Clipboard.SetImage(i); else if (c.Value is string[] f) { var l = new StringCollection(); l.AddRange(f); Clipboard.SetFileDropList(l); }
            note = "Copied. Press Ctrl+V to paste.";
        } catch (ExternalException) { note = "Another app is using the clipboard. Try again."; }
        Draw();
    }
    public void AddFiles(IEnumerable<string> f) { foreach (var p in f) if (!Shelf.Contains(p, StringComparer.OrdinalIgnoreCase)) Shelf.Insert(0, p); Draw(); }

    // Drawing
    string drawn = "";
    public void Draw() {
        live = null; stage.Children.Clear(); body = null; var all = Open ? Opened() : Closed_(); stage.Children.Add(all);
        Color? glow = Open && Tab == "now" && Media.Active ? Media.Color : null; if (glow != shape.Glow) { shape.Glow = glow; shape.InvalidateVisual(); }
        var now = Open ? Tab : alert?.text ?? "closed"; if (now != drawn) { drawn = now; Arrive(body ?? (FrameworkElement)all, Open ? 7 : 3, Open ? 240 : 180); }
    }
    FrameworkElement? body;
    Brush Tint => Accent(O);
    /// Music takes its color from the cover.
    Color Song => Media.Color ?? ((SolidColorBrush)Tint).Color;
    UIElement Closed_() {
        var g = new Grid { Margin = new(12, 0, 14, 0) };
        void Left(FrameworkElement e) { e.HorizontalAlignment = HorizontalAlignment.Left; e.VerticalAlignment = VerticalAlignment.Center; g.Children.Add(e); }
        void Right(FrameworkElement e) { e.HorizontalAlignment = HorizontalAlignment.Right; e.VerticalAlignment = VerticalAlignment.Center; g.Children.Add(e); }
        if (alert is { } a) {
            var c = a.text == "Low battery" ? B("#FF6B5E") : a.text == "Charging" ? B("#5FD98A") : Tint; var words = T(a.text, 12.5, null, true); words.MaxWidth = a.level == null ? 280 : 150; Left(Row(9, I(a.glyph, 15, c), words));
            if (a.level is { } v) Right(O.Hud switch { "icon" => Dots(v, c), "number" => T($"{v:0%}", 13, null, true), _ => Row(9, Sized(Bar(v, O.Hud == "slim" ? 3 : 6, c), 96), Sized(T($"{v * 100:0}", 12.5, null, true), 24)) });
            return g;
        }
        if (Music) Left((FrameworkElement)Picture(Media.Art, O.ClosedHeight - 10, 6, "\uEC4F"));
        if (Clock.State != Countdown.Phase.Idle) { var t = T(Text.Clock(Clock.Left(DateTime.Now)), 12.5, B("#F59A52"), true); live = () => t.Text = Text.Clock(Clock.Left(DateTime.Now)); Right(t); }
        else if (Music) Right(Wave(new SolidColorBrush(Song)));
        return g;
    }
    static FrameworkElement Sized(FrameworkElement e, double w) { e.Width = w; return e; }
    Button TabButton(string t) {
        var on = t == Tab; var (glyph, name) = Tabs[t];
        return Btn(on ? Row(7, I(glyph, 14), T(name, 12.5, null, true)) : I(glyph, 14.5, B("#C4CAD4")), () => { Tab = t; note = ""; Draw(); }, name, on ? new(12, 6, 13, 6) : new(10, 7, 10, 7), 15, on ? Tile : null);
    }
    UIElement Opened() {
        var top = new DockPanel { Margin = new(18, 8, 18, 0), LastChildFill = false }; StackPanel l = Row(3), r = Row(3);
        foreach (var t in O.Shown) (RightTabs.Contains(t) ? r : l).Put(TabButton(t)); DockPanel.SetDock(l, Dock.Left); DockPanel.SetDock(r, Dock.Right); top.Children.Add(l); top.Children.Add(r);
        body = (FrameworkElement)(Tab switch { "calendar" => Calendar(), "shelf" => ShelfTab(), "clipboard" => ClipTab(), "timer" => TimerTab(), "system" => SystemTab(), "tools" => ToolsTab(), _ => Now() }); body.Margin = new(24, 12, 24, 22);
        var g = new Grid { Width = O.OpenWidth, Height = OpenHeight, HorizontalAlignment = HorizontalAlignment.Center }; g.RowDefinitions.Add(new() { Height = GridLength.Auto }); g.RowDefinitions.Add(new()); g.Children.Add(top); Grid.SetRow(body, 1); g.Children.Add(body); return g;
    }
    static Grid Split(FrameworkElement left, FrameworkElement right, double side) { var g = new Grid(); g.ColumnDefinitions.Add(new()); g.ColumnDefinitions.Add(new() { Width = new(side) }); Grid.SetColumn(right, 1); left.Margin = new(0, 0, 26, 0); g.Children.Add(left); g.Children.Add(right); return g; }
    static DockPanel Head(string title, params Button[] acts) { var d = new DockPanel { Margin = new(0, 0, 0, 8), LastChildFill = false }; d.Children.Add(T(title, 14, null, true)); var r = Row(2); foreach (var b in acts) r.Put(b); DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); return d; }
    static FrameworkElement Empty(string glyph, string title, string text, Button? act = null) {
        var words = Col(3, T(title, 15, null, true), T(text, 13, Soft)); if (act != null) { act.HorizontalAlignment = HorizontalAlignment.Left; act.Margin = new(0, 9, 0, 0); words.Put(act); } words.VerticalAlignment = VerticalAlignment.Center;
        var r = Row(20, new Border { Width = 108, Height = 108, CornerRadius = new(20), Background = Tile, Child = I(glyph, 36, Soft), VerticalAlignment = VerticalAlignment.Center }, words); r.VerticalAlignment = VerticalAlignment.Center; return r;
    }

    UIElement Now() {
        FrameworkElement main;
        if (!Media.Active) main = Empty("\uEC4F", "Nothing playing", "Music and video appear here.");
        else {
            var d = new DockPanel(); var art = (FrameworkElement)Picture(Media.Art, 124, 20, "\uEC4F"); art.VerticalAlignment = VerticalAlignment.Top; DockPanel.SetDock(art, Dock.Left); d.Children.Add(art);
            double Part() => Media.Length > TimeSpan.Zero ? Media.Position / Media.Length : 0; var tone = new SolidColorBrush(Song);
            var bar = Bar(Part(), 5, tone, Media.CanSeek ? Media.Seek : null); var at = T(Text.Clock(Media.Position), 11, Soft); var end = T("-" + Text.Clock(Media.Length - Media.Position), 11, Soft); end.HorizontalAlignment = HorizontalAlignment.Right; at.HorizontalAlignment = HorizontalAlignment.Left;
            live = () => { SetBar(bar, Part()); at.Text = Text.Clock(Media.Position); end.Text = "-" + Text.Clock(Media.Length - Media.Position); };
            var none = global::Windows.Media.MediaPlaybackAutoRepeatMode.None; var one = global::Windows.Media.MediaPlaybackAutoRepeatMode.Track;
            var keys = Row(12, Btn(I("\uE8B1", 14, Media.Shuffle ? tone : Soft), Media.ToggleShuffle, "Shuffle"), Btn(I("\uF8AC", 17), Media.Previous, "Previous"), Btn(I(Media.Playing ? "\uF8AE" : "\uF5B0", 22), Media.PlayPause, Media.Playing ? "Pause" : "Play", new(10, 6, 10, 6)), Btn(I("\uF8AD", 17), Media.Next, "Next"), Btn(I(Media.Repeat == one ? "\uE8ED" : "\uE8EE", 14, Media.Repeat == none ? Soft : tone), Media.NextRepeat, "Repeat"));
            keys.HorizontalAlignment = HorizontalAlignment.Center;
            var low = Col(3); if (Media.Length > TimeSpan.Zero) { low.Put(bar); low.Put(new Grid { Children = { at, end } }); } low.Put(keys); DockPanel.SetDock(low, Dock.Bottom);
            var c = new DockPanel { Margin = new(20, 0, 0, 0), Height = 132, VerticalAlignment = VerticalAlignment.Top }; c.Children.Add(low); var words = Col(1, T(Media.Title, 16, null, true), T(Media.Artist, 13.5, Soft)); words.VerticalAlignment = VerticalAlignment.Top; c.Children.Add(words); d.Children.Add(c); main = d;
        }
        // The day, and up to two things worth going back to
        var day = new DockPanel { LastChildFill = false }; day.Children.Add(T(DateTime.Now.ToString("ddd, MMM d"), 14, null, true)); if (Battery is { } b) { var p = T($"{b:0%}", 12.5, b <= .2 && !Plugged ? B("#FF6B5E") : Soft, true); DockPanel.SetDock(p, Dock.Right); day.Children.Add(p); }
        var clock = T(DateTime.Now.ToShortTimeString(), 13, Soft); var side = Col(1, day, clock); var lines = new List<(string t, string s, Brush c, string tab)>(); TextBlock? left = null;
        if (Clock.State != Countdown.Phase.Idle) lines.Add((Clock.State == Countdown.Phase.Break ? "Break" : Clock.State == Countdown.Phase.Focus ? "Focus" : "Timer", Text.Clock(Clock.Left(DateTime.Now)) + " left", B("#F59A52"), "timer"));
        if (Shelf.Count > 0) lines.Add((Shelf.Count == 1 ? "1 file on the shelf" : Shelf.Count + " files on the shelf", Path.GetFileName(Shelf[0]), Tint, "shelf"));
        if (Clips.Items.Count > 0) lines.Add(("Last copied", Clips.Items[0].Value.Label, B("#B79CFF"), "clipboard"));
        if (lines.Count == 0) { var (u, t) = Native.Memory(); lines.Add(("Memory", $"{Text.Size(t - u)} free", B("#5FD9A5"), "system")); }
        foreach (var (t, s, c, tab) in lines.Take(2)) {
            var sub = T(s, 12, Soft); if (tab == "timer") left = sub; var words = Col(0, T(t, 13), sub); words.Margin = new(10, 0, 0, 0); var row = new DockPanel(); var mark = new Border { Width = 3, CornerRadius = new(1.5), Background = c }; DockPanel.SetDock(mark, Dock.Left); row.Children.Add(mark); row.Children.Add(words);
            var go = Btn(row, () => { Tab = tab; Draw(); }, t, new(4, 3, 4, 3), 8); go.HorizontalContentAlignment = HorizontalAlignment.Stretch; go.Margin = new(-4, side.Children.Count == 2 ? 8 : 3, 0, 0); side.Put(go);
        }
        var then = live; live = () => { then?.Invoke(); clock.Text = DateTime.Now.ToShortTimeString(); if (left != null) left.Text = Text.Clock(Clock.Left(DateTime.Now)) + " left"; }; return Split(main, side, 190);
    }
    UIElement Calendar() {
        var info = CultureInfo.CurrentCulture.DateTimeFormat; var g = new System.Windows.Controls.Primitives.UniformGrid { Columns = 7 }; var days = Text.Month(month, info.FirstDayOfWeek);
        foreach (var d in days.Take(7)) g.Children.Add(Mid(T(info.GetShortestDayName(d.DayOfWeek), 10.5, Soft)));
        foreach (var d in days) { var now = d == DateTime.Today; g.Children.Add(new Border { Child = Mid(T(d.Day.ToString(), 11.5, now ? Brushes.Black : d.Month == month.Month ? Ink : B("#4DFFFFFF"), now)), Width = 34, Height = 18, CornerRadius = new(9), Background = now ? Tint : null }); }
        void Go(int n) { month = month.AddMonths(n); Draw(); }
        var t = DateTime.Today; var big = T(t.Day.ToString(), 62, null, true); var facts = Col(1, T(t.ToString("dddd"), 17, Tint, true), T(t.ToString("MMMM yyyy"), 13.5, Soft), T($"Week {ISOWeek.GetWeekOfYear(t)}, day {t.DayOfYear} of {(DateTime.IsLeapYear(t.Year) ? 366 : 365)}", 13.5, Soft)); facts.VerticalAlignment = VerticalAlignment.Center;
        var here = Row(18, big, facts); var nav = Row(6, Btn(I("\uE76B", 11), () => Go(-1), "Previous month", new(10, 8, 10, 8), 15, Tile), Pill("Today", () => { month = DateTime.Today; Draw(); }), Btn(I("\uE76C", 11), () => Go(1), "Next month", new(10, 8, 10, 8), 15, Tile), T(month.ToString("MMMM yyyy"), 13, Soft)); var c = Col(12, here, nav); c.VerticalAlignment = VerticalAlignment.Center; return Split(c, g, 300);
    }
    UIElement ShelfTab() {
        if (Shelf.Count == 0) return Empty("\uE8B7", "Drop files here", "Keep them while you switch windows, or convert them.");
        var w = Row(10);
        foreach (var f in Shelf.ToArray()) {
            var name = T(Path.GetFileName(f.TrimEnd('\\')), 11.5); name.MaxWidth = 88; name.HorizontalAlignment = HorizontalAlignment.Center; var got = Native.Icon(f, 96, true); UIElement pic = got == null ? new Grid { Width = 48, Height = 48, Children = { I("\uE8A5", 32, Soft) } } : new Image { Source = got, Width = 48, Height = 48 };
            var b = Btn(Col(7, pic, name), () => Try(() => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(f) { UseShellExecute = true })), "Open " + Path.GetFileName(f), new(8, 12, 8, 9), 16, Tile); b.Width = 104;
            Point? from = null; b.PreviewMouseLeftButtonDown += (_, e) => from = e.GetPosition(this); b.PreviewMouseLeftButtonUp += (_, _) => from = null;
            b.PreviewMouseMove += (_, e) => { if (from is { } p && e.LeftButton == MouseButtonState.Pressed && (e.GetPosition(this) - p).Length > 6) { from = null; b.ReleaseMouseCapture(); if (File.Exists(f) || Directory.Exists(f)) DragDrop.DoDragDrop(b, new DataObject(DataFormats.FileDrop, new[] { f }), DragDropEffects.Copy | DragDropEffects.Move | DragDropEffects.Link); Shelf.RemoveAll(x => !File.Exists(x) && !Directory.Exists(x)); Draw(); } };
            b.ContextMenu = Menu([.. Convert.Formats(f).Select(x => ("Convert to " + x.ToUpperInvariant(), (Action)(() => _ = Make(f, x)))), ("Show in File Explorer", () => Try(() => System.Diagnostics.Process.Start("explorer.exe", $"/select,\"{f}\""))), ("Remove from shelf", () => { Shelf.Remove(f); Draw(); })]);
            w.Put(b);
        }
        var s = new ScrollViewer { Content = w, HorizontalScrollBarVisibility = ScrollBarVisibility.Hidden, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false }; s.PreviewMouseWheel += (_, e) => { s.ScrollToHorizontalOffset(s.HorizontalOffset - e.Delta); e.Handled = true; };
        return Under(Head("Shelf", Link("Clear", () => { Shelf.Clear(); note = ""; Draw(); }, Tint)), s, note != "" ? note : "Right-click a file to convert it.");
    }
    async Task Make(string f, string to) {
        note = "Converting " + Path.GetFileName(f) + "…"; Draw();
        try { var d = await Convert.Run(f, to); AddFiles([d]); note = "Saved as " + Path.GetFileName(d) + "."; if (!Open) Say("\uE73E", note, null, 3); }
        catch (Exception e) { note = e is FileNotFoundException ? "That file has moved or been deleted." : e is NotSupportedException or FileFormatException ? "Windows can't read this file." : e.Message; if (!Open) Say("\uE783", "Couldn't convert the file", null, 4); }
        Draw();
    }
    ContextMenu Menu((string, Action)[] items) { var m = new ContextMenu(); foreach (var (n, a) in items) { var i = new MenuItem { Header = n.Replace("_", "__") }; i.Click += (_, _) => a(); m.Items.Add(i); } m.Opened += (_, _) => close.Stop(); m.Closed += (_, _) => close.Start(); return m; }
    void Try(Action a) { try { a(); } catch (Exception e) when (e is System.ComponentModel.Win32Exception or IOException or InvalidOperationException) { note = "Windows couldn't open it."; Draw(); } }
    static UIElement Under(FrameworkElement head, FrameworkElement main, string text) { var d = new DockPanel(); DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); var t = T(text, 12, Soft); t.Margin = new(0, 6, 0, 0); DockPanel.SetDock(t, Dock.Bottom); d.Children.Add(t); d.Children.Add(main); return d; }
    UIElement ClipTab() {
        if (!O.ClipHistory) return Empty("\uF0E3", "Clipboard history is off", "What you copy isn't kept.", Pill("Turn on", () => { O.ClipHistory = true; app.Save(); }, Tint));
        if (Clips.Items.Count == 0) return Empty("\uF0E3", "Nothing copied yet", "What you copy appears here until you quit Onset.");
        var g = new System.Windows.Controls.Primitives.UniformGrid { Columns = 2, VerticalAlignment = VerticalAlignment.Top, Margin = new(-4, 0, -4, 0) };
        foreach (var i in Clips.Items.OrderByDescending(x => x.Pinned)) {
            var c = i.Value; var row = new DockPanel(); UIElement lead = c.Value is BitmapSource s ? Picture(s, 26, 7, "") : I(c.Kind == "files" ? "\uE8B7" : "\uE8D2", 14, Soft); ((FrameworkElement)lead).Margin = new(0, 0, 11, 0); DockPanel.SetDock(lead, Dock.Left); row.Children.Add(lead);
            var pin = Btn(I(i.Pinned ? "\uE841" : "\uE718", 12, i.Pinned ? Tint : Soft), () => { i.Pinned = !i.Pinned; Draw(); }, i.Pinned ? "Unpin" : "Pin", new(6)); DockPanel.SetDock(pin, Dock.Right); row.Children.Add(pin); row.Children.Add(T(c.Label, 13));
            var b = Btn(row, () => Use(c), "Copy " + c.Label, new(13, 4, 7, 4), 12, Tile); b.Height = 38; b.HorizontalContentAlignment = HorizontalAlignment.Stretch; b.Margin = new(4, 0, 4, 7); g.Children.Add(b);
        }
        return Under(Head("Clipboard", Link("Clear", () => { Clips.Clear(); note = ""; Draw(); }, Tint)), new ScrollViewer { Content = g, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false }, note != "" ? note : "Select an item to copy it again.");
    }
    UIElement TimerTab() {
        var warm = B("#F59A52"); var now = DateTime.Now; var idle = Clock.State == Countdown.Phase.Idle; var phase = Clock.State; var time = T(idle ? "0:00" : Text.Clock(Clock.Left(now)), 27, idle ? Soft : Ink, true); var ring = Ring(idle ? 0 : 1 - Clock.Done(now), 132, 9, warm, Mid(time)); ring.VerticalAlignment = VerticalAlignment.Center;
        live = () => { if (Clock.State != phase) { Draw(); return; } if (phase == Countdown.Phase.Idle) return; time.Text = Text.Clock(Clock.Left(DateTime.Now)); time.FontSize = time.Text.Length > 5 ? 22 : 27; SetRing(ring, 1 - Clock.Done(DateTime.Now)); }; StackPanel c;
        if (idle) {
            var r = Row(8); foreach (var m in new[] { 1, 5, 10, 15, 30, 60 }) r.Put(Btn(T(m.ToString(), 14, null, true), () => { Clock.Start(TimeSpan.FromMinutes(m), DateTime.Now); Draw(); }, $"Start a {m} minute timer", new(16, 9, 16, 9), 17, Tile)); r.Put(T("min", 13, Soft));
            var f = Row(12, Pill("Start focus", () => { Clock.StartFocus(TimeSpan.FromMinutes(O.FocusMinutes), TimeSpan.FromMinutes(O.BreakMinutes), DateTime.Now); Draw(); }, Tint), T($"{O.FocusMinutes} min focus, then a {O.BreakMinutes} min break", 13, Soft)); c = Col(12, T("Start a timer", 16, null, true), r, f);
        } else c = Col(12, Col(2, T(phase switch { Countdown.Phase.Focus => $"Focus, round {Clock.Rounds + 1}", Countdown.Phase.Break => "Time for a break", _ => Clock.Paused ? "Timer paused" : "Timer running" }, 18, null, true), T("Ends at " + (now + Clock.Left(now)).ToShortTimeString(), 13.5, Soft)), Row(8, Pill(Clock.Paused ? "Resume" : "Pause", () => { Clock.Toggle(DateTime.Now); Draw(); }, Tint), Pill("+1 min", () => { Clock.Extend(TimeSpan.FromMinutes(1)); Draw(); }), Pill("Stop", () => { Clock.Stop(); Draw(); })));
        c.VerticalAlignment = VerticalAlignment.Center; return Row(30, ring, c);
    }
    static FrameworkElement Mid(FrameworkElement e) { e.HorizontalAlignment = HorizontalAlignment.Center; return e; }
    static (long down, long up) Net() { long d = 0, u = 0; try { foreach (var n in NetworkInterface.GetAllNetworkInterfaces()) if (n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType is not (NetworkInterfaceType.Loopback or NetworkInterfaceType.Tunnel)) { var s = n.GetIPStatistics(); d += s.BytesReceived; u += s.BytesSent; } } catch (NetworkInformationException) { } return (d, u); }
    readonly List<double> load = [];
    UIElement SystemTab() {
        (TextBlock v, Grid bar, FrameworkElement row) Line(string name) { var n = Sized(T(name, 13.5, Soft), 82); var v = T("", 13.5, null, true); v.Width = 48; v.TextAlignment = TextAlignment.Right; var b = Bar(0, 6, Tint); b.VerticalAlignment = VerticalAlignment.Center; var d = new DockPanel(); DockPanel.SetDock(n, Dock.Left); DockPanel.SetDock(v, Dock.Right); d.Children.Add(n); d.Children.Add(v); d.Children.Add(b); return (v, b, d); }
        var cpu = Line("Processor"); var mem = Line("Memory"); var disk = Line("Disk"); var foot = T("", 13, Soft); var big = T("", 40, null, true); var graph = new ContentControl { Focusable = false }; var was = Net(); var at = DateTime.Now;
        void Read() {
            var c = Native.Cpu(); load.Add(c); if (load.Count > 60) load.RemoveAt(0); cpu.v.Text = big.Text = $"{c:0%}"; SetBar(cpu.bar, c); graph.Content = Graph(load, 200, 50, ((SolidColorBrush)Tint).Color); var (u, t) = Native.Memory(); mem.v.Text = $"{u / t:0%}"; SetBar(mem.bar, u / t); var free = "";
            try { var d = new DriveInfo(Path.GetPathRoot(Environment.SystemDirectory)!); double full = 1 - (double)d.TotalFreeSpace / d.TotalSize; disk.v.Text = $"{full:0%}"; SetBar(disk.bar, full); free = $"   {Text.Size(d.AvailableFreeSpace)} free"; } catch (IOException) { disk.v.Text = "–"; }
            var n = Net(); var s = Math.Max(.5, (DateTime.Now - at).TotalSeconds); foot.Text = $"↓ {Text.Size(Math.Max(0, n.down - was.down) / s)}/s   ↑ {Text.Size(Math.Max(0, n.up - was.up) / s)}/s{free}"; was = n; at = DateTime.Now;
        }
        Read(); live = Read; var l = Col(13, cpu.row, mem.row, disk.row, foot); l.VerticalAlignment = VerticalAlignment.Center; var r = Col(0, T("Processor", 13, Soft), big, graph); r.VerticalAlignment = VerticalAlignment.Center; return Split(l, r, 200);
    }
    UIElement ToolsTab() {
        Button Big(string glyph, string name, bool on, Action a) { var b = Btn(Col(6, I(glyph, 18, on ? Brushes.Black : Ink), Mid(T(name, 12, on ? Brushes.Black : Ink))), a, name, new(4), 16, on ? Tint : Tile); b.Height = 66; b.Margin = new(4, 0, 4, 0); System.Windows.Automation.AutomationProperties.SetName(b, on ? name + ", on" : name); return b; }
        Button Small(string glyph, string name, Action a) { var b = Btn(Row(10, I(glyph, 14, Tint), T(name, 12.5)), a, name, new(14, 0, 8, 0), 14, Tile); b.Height = 38; b.HorizontalContentAlignment = HorizontalAlignment.Left; b.Margin = new(4, 0, 4, 0); return b; }
        void Open_(string what) => Try(() => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(what) { UseShellExecute = true }));
        var one = new System.Windows.Controls.Primitives.UniformGrid { Columns = 5, Margin = new(-4, 0, -4, 0) }; foreach (var b in new[] { Big("\uE708", "Dark mode", Native.Dark, () => { Native.Dark = !Native.Dark; Draw(); }), Big("\uEC32", "Keep awake", Native.Awake, () => { Native.Awake = !Native.Awake; Draw(); }), Big("\uE74F", "Mute", volume.Muted, () => { volume.Muted = !volume.Muted; }), Big("\uE8C6", "Screenshot", false, () => { Show(false); Open_("ms-screenclip:"); }), Big("\uE72E", "Lock", false, () => Native.LockWorkStation()) }) one.Children.Add(b);
        var two = new System.Windows.Controls.Primitives.UniformGrid { Columns = 4, Margin = new(-4, 0, -4, 0) }; foreach (var b in new[] { Small("\uE71D", "All apps", () => { Show(false); app.OpenLauncher(); }), Small("\uE74D", "Empty bin", () => Native.SHEmptyRecycleBin(handle, null, 0)), Small("\uE9D9", "Task Manager", () => Open_("taskmgr.exe")), Small("\uE713", "Settings", app.OpenSettings) }) two.Children.Add(b);
        var v = new DockPanel(); var i = I("\uE767", 14, Soft); i.Margin = new(2, 0, 12, 0); DockPanel.SetDock(i, Dock.Left); v.Children.Add(i); v.Children.Add(Bar(volume.Muted ? 0 : volume.Level, 6, Tint, x => { volume.Muted = false; volume.Level = x; })); v.IsEnabled = volume.Ready; var c = Col(10, one, two, v); c.VerticalAlignment = VerticalAlignment.Center; return c;
    }
}
