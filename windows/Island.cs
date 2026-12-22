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
    public static readonly Dictionary<string, (string glyph, string name)> Tabs = new() { ["now"] = ("\uEC4F", "Now playing"), ["calendar"] = ("\uE787", "Calendar"), ["shelf"] = ("\uE8B7", "Shelf"), ["clipboard"] = ("\uE8C8", "Clipboard"), ["timer"] = ("\uE916", "Timer"), ["system"] = ("\uE9D9", "System"), ["tools"] = ("\uE90F", "Tools") };
    const double OpenHeight = 268;
    readonly App app; readonly Border shape = new() { SnapsToDevicePixels = true }; readonly Grid stage = new() { ClipToBounds = true };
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
    void Place() { Width = O.OpenWidth + 80; Height = OpenHeight + 60; Left = (SystemParameters.PrimaryScreenWidth - Width) / 2; Top = 0; }
    public void Apply() { Place(); if (ready) Listen(); if (!O.Shown.Contains(Tab)) Tab = O.Shown.First(); Fit(); }
    public void Show(bool on) { if (Open == on) return; Open = on; if (on) { Native.Cpu(); if (!O.Shown.Contains(Tab)) Tab = O.Shown.First(); } else note = ""; Fit(); }
    public void Fit(bool move = true) {
        double w = O.ClosedWidth, h = O.ClosedHeight;
        if (Open) (w, h) = (O.OpenWidth, OpenHeight); else if (alert != null) w = Math.Max(w, O.Hud == "number" ? 240 : 340); else if (Music || Clock.State != Countdown.Phase.Idle) w += 90;
        double r = Open ? O.Corner : Math.Min(O.Corner, h / 2); shape.CornerRadius = O.Pill ? new(Open ? r : h / 2) : new(0, 0, r, r); shape.Margin = new(0, O.Pill ? 8 : 0, 0, 0);
        shape.Background = Skin(O); shape.BorderBrush = B("#30FFFFFF"); shape.BorderThickness = O.Skin is "glass" or "frosted" ? new(1, O.Pill ? 1 : 0, 1, 1) : default; shape.Effect = Open && O.Skin is ("black" or "gradient") ? Shadow : null;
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
    public void Draw() { live = null; stage.Children.Clear(); stage.Children.Add(Open ? Opened() : Closed_()); }
    Brush Tint => B(O.Accent);
    UIElement Closed_() {
        var g = new Grid { Margin = new(14, 0, 14, 0) };
        void Left(UIElement e) { ((FrameworkElement)e).HorizontalAlignment = HorizontalAlignment.Left; g.Children.Add(e); }
        void Right(UIElement e) { ((FrameworkElement)e).HorizontalAlignment = HorizontalAlignment.Right; g.Children.Add(e); }
        if (alert is { } a) {
            var words = T(a.text, 12.5, null, true); words.MaxWidth = 250; Left(Row(9, I(a.glyph, 14, Tint), words));
            if (a.level is { } v) Right(O.Hud switch { "icon" => Dots(v, Tint), "number" => T($"{v:0%}", 13, null, true), _ => Sized(Bar(v, O.Hud == "slim" ? 3 : 7, Tint), 130) });
            return g;
        }
        if (Music) Left(Picture(Media.Art, O.ClosedHeight - 10, 6, "\uEC4F"));
        if (Clock.State != Countdown.Phase.Idle) { var t = T(Text.Clock(Clock.Left(DateTime.Now)), 12.5, Tint, true); live = () => t.Text = Text.Clock(Clock.Left(DateTime.Now)); Right(t); }
        else if (Music) Right(Wave(Tint));
        return g;
    }
    static FrameworkElement Sized(FrameworkElement e, double w) { e.Width = w; return e; }
    UIElement Opened() {
        var top = new DockPanel { Margin = new(16, 10, 16, 0), LastChildFill = false };
        var strip = Row(2); foreach (var t in O.Shown) { var on = t == Tab; strip.Put(Btn(I(Tabs[t].glyph, 15, on ? Tint : Soft), () => { Tab = t; note = ""; Draw(); }, Tabs[t].name, new(11, 7, 11, 7), 10, on ? Tile : null)); }
        DockPanel.SetDock(strip, Dock.Left); top.Children.Add(strip);
        var side = Row(4); if (Battery is { } b) side.Put(T($"{b:0%}", 12, Soft)); var clock = T(DateTime.Now.ToShortTimeString(), 12, Soft); clock.Margin = new(6, 0, 4, 0); side.Put(clock);
        side.Put(Btn(I("\uE713", 14, Soft), app.OpenSettings, "Settings")); DockPanel.SetDock(side, Dock.Right); top.Children.Add(side);
        var body = Tab switch { "calendar" => Calendar(), "shelf" => ShelfTab(), "clipboard" => ClipTab(), "timer" => TimerTab(), "system" => SystemTab(), "tools" => ToolsTab(), _ => Now() };
        ((FrameworkElement)body).Margin = new(20, 8, 20, 16);
        var then = live; live = () => { clock.Text = DateTime.Now.ToShortTimeString(); then?.Invoke(); };
        var g = new Grid { Width = O.OpenWidth, Height = OpenHeight, HorizontalAlignment = HorizontalAlignment.Center }; g.RowDefinitions.Add(new() { Height = GridLength.Auto }); g.RowDefinitions.Add(new()); g.Children.Add(top); Grid.SetRow(body, 1); g.Children.Add(body); return g;
    }
    static UIElement Empty(string glyph, string title, string text) { var c = Col(6, I(glyph, 28, Soft), T(title, 15, null, true), T(text, 13, Soft)); foreach (FrameworkElement e in c.Children) e.HorizontalAlignment = HorizontalAlignment.Center; c.VerticalAlignment = VerticalAlignment.Center; return c; }

    UIElement Now() {
        if (!Media.Active) return Empty("\uEC4F", "Nothing playing", "Music and video from most apps appear here.");
        var d = new DockPanel(); var art = Picture(Media.Art, 150, 16, "\uEC4F"); DockPanel.SetDock(art, Dock.Left); d.Children.Add(art);
        double Part() => Media.Length > TimeSpan.Zero ? Media.Position / Media.Length : 0;
        var bar = Bar(Part(), 5, Tint, Media.CanSeek ? Media.Seek : null); var at = T(Text.Clock(Media.Position), 11, Soft); var end = T(Text.Clock(Media.Length), 11, Soft); end.HorizontalAlignment = HorizontalAlignment.Right;
        live = () => { SetBar(bar, Part()); at.Text = Text.Clock(Media.Position); };
        var keys = Row(8, Btn(I("\uE8B1", 14, Media.Shuffle ? Tint : Soft), Media.ToggleShuffle, "Shuffle"), Btn(I("\uE892", 18), Media.Previous, "Previous"), Btn(I(Media.Playing ? "\uE769" : "\uE768", 22), Media.PlayPause, Media.Playing ? "Pause" : "Play", new(12), 24, Tile), Btn(I("\uE893", 18), Media.Next, "Next"),
            Btn(I(Media.Repeat == global::Windows.Media.MediaPlaybackAutoRepeatMode.Track ? "\uE8ED" : "\uE8EE", 14, Media.Repeat == global::Windows.Media.MediaPlaybackAutoRepeatMode.None ? Soft : Tint), Media.NextRepeat, "Repeat"));
        keys.HorizontalAlignment = HorizontalAlignment.Center;
        var c = Col(4, T(Media.Title, 18, null, true), T(Media.Artist, 14, Soft)); if (Media.Length > TimeSpan.Zero) { bar.Margin = new(0, 14, 0, 0); c.Children.Add(bar); c.Children.Add(new Grid { Children = { at, end } }); }
        keys.Margin = new(0, 10, 0, 0); c.Children.Add(keys); c.Margin = new(22, 0, 0, 0); c.VerticalAlignment = VerticalAlignment.Center; d.Children.Add(c); return d;
    }
    UIElement Calendar() {
        var info = CultureInfo.CurrentCulture.DateTimeFormat; var g = new System.Windows.Controls.Primitives.UniformGrid { Columns = 7 };
        var days = Text.Month(month, info.FirstDayOfWeek); foreach (var d in days.Take(7)) { var h = T(info.GetShortestDayName(d.DayOfWeek), 11, Soft); h.HorizontalAlignment = HorizontalAlignment.Center; g.Children.Add(h); }
        foreach (var d in days) { var today = d == DateTime.Today; var t = T(d.Day.ToString(), 12.5, today ? Brushes.Black : d.Month == month.Month ? Ink : B("#55FFFFFF"), today); t.HorizontalAlignment = HorizontalAlignment.Center; g.Children.Add(new Border { Child = t, Width = 25, Height = 22, CornerRadius = new(8), Background = today ? Tint : null }); }
        void Go(int n) { month = month.AddMonths(n); Draw(); }
        var left = Col(2, T(DateTime.Today.Day.ToString(), 54, null, true), T(DateTime.Today.ToString("dddd"), 15, Tint, true), T(month.ToString("MMMM yyyy"), 14, Soft), Row(4, Btn(I("\uE76B", 12), () => Go(-1), "Previous month"), Btn(T("Today", 12), () => { month = DateTime.Today; Draw(); }, "Go to today", new(10, 6, 10, 6)), Btn(I("\uE76C", 12), () => Go(1), "Next month")));
        left.Width = 170; left.VerticalAlignment = VerticalAlignment.Center; var p = new DockPanel(); DockPanel.SetDock(left, Dock.Left); p.Children.Add(left); p.Children.Add(g); return p;
    }
    UIElement ShelfTab() {
        if (Shelf.Count == 0) return Empty("\uE8B7", "Drop files here", "Keep them while you switch windows, or convert them.");
        var w = new WrapPanel();
        foreach (var f in Shelf.ToArray()) {
            var name = T(Path.GetFileName(f.TrimEnd('\\')), 11); name.MaxWidth = 92; name.HorizontalAlignment = HorizontalAlignment.Center; var got = Native.Icon(f, 96, true); UIElement pic = got == null ? new Grid { Width = 48, Height = 48, Children = { I("\uE8A5", 30, Soft) } } : new Image { Source = got, Width = 48, Height = 48 };
            var b = Btn(Col(4, pic, name), () => Try(() => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(f) { UseShellExecute = true })), "Open " + Path.GetFileName(f), new(6)); b.Width = 106;
            Point? from = null; b.PreviewMouseLeftButtonDown += (_, e) => from = e.GetPosition(this); b.PreviewMouseLeftButtonUp += (_, _) => from = null;
            b.PreviewMouseMove += (_, e) => { if (from is { } p && e.LeftButton == MouseButtonState.Pressed && (e.GetPosition(this) - p).Length > 6) { from = null; b.ReleaseMouseCapture(); if (File.Exists(f) || Directory.Exists(f)) DragDrop.DoDragDrop(b, new DataObject(DataFormats.FileDrop, new[] { f }), DragDropEffects.Copy | DragDropEffects.Move | DragDropEffects.Link); Shelf.RemoveAll(x => !File.Exists(x) && !Directory.Exists(x)); Draw(); } };
            b.ContextMenu = Menu([.. Convert.Formats(f).Select(x => ("Convert to " + x.ToUpperInvariant(), (Action)(() => _ = Make(f, x)))), ("Show in File Explorer", () => Try(() => System.Diagnostics.Process.Start("explorer.exe", $"/select,\"{f}\""))), ("Remove from shelf", () => { Shelf.Remove(f); Draw(); })]);
            w.Children.Add(b);
        }
        var bottom = Foot(note != "" ? note : "Right-click a file to convert it.", ("Clear", () => { Shelf.Clear(); note = ""; Draw(); })); return Filled(Scroll(w), bottom);
    }
    async Task Make(string f, string to) {
        note = "Converting " + Path.GetFileName(f) + "…"; Draw();
        try { var d = await Convert.Run(f, to); AddFiles([d]); note = "Saved as " + Path.GetFileName(d) + "."; if (!Open) Say("\uE73E", note, null, 3); }
        catch (Exception e) { note = e is FileNotFoundException ? "That file has moved or been deleted." : e is NotSupportedException or FileFormatException ? "Windows can't read this file." : e.Message; if (!Open) Say("\uE783", "Couldn't convert the file", null, 4); }
        Draw();
    }
    ContextMenu Menu((string, Action)[] items) { var m = new ContextMenu(); foreach (var (n, a) in items) { var i = new MenuItem { Header = n.Replace("_", "__") }; i.Click += (_, _) => a(); m.Items.Add(i); } m.Opened += (_, _) => close.Stop(); m.Closed += (_, _) => close.Start(); return m; }
    void Try(Action a) { try { a(); } catch (Exception e) when (e is System.ComponentModel.Win32Exception or IOException or InvalidOperationException) { note = "Windows couldn't open it."; Draw(); } }
    static ScrollViewer Scroll(UIElement e) => new() { Content = e, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false };
    static UIElement Filled(UIElement main, UIElement bottom) { var d = new DockPanel(); DockPanel.SetDock(bottom, Dock.Bottom); d.Children.Add(bottom); d.Children.Add(main); return d; }
    static UIElement Foot(string text, params (string, Action)[] acts) { var d = new DockPanel { Margin = new(0, 6, 0, 0) }; var r = Row(6); foreach (var (n, a) in acts) r.Put(Btn(T(n, 12), a, n, new(12, 6, 12, 6), 9, Tile)); DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); d.Children.Add(T(text, 12, Soft)); return d; }
    UIElement ClipTab() {
        if (!O.ClipHistory) return Empty("\uE8C8", "Clipboard history is off", "Turn it on in Settings.");
        if (Clips.Items.Count == 0) return Empty("\uE8C8", "Nothing copied yet", "What you copy appears here until you quit Onset.");
        var l = Col(4);
        foreach (var i in Clips.Items.OrderByDescending(x => x.Pinned)) {
            var c = i.Value; var d = new DockPanel(); var pin = Btn(I("\uE718", 12, i.Pinned ? Tint : Soft), () => { i.Pinned = !i.Pinned; Draw(); }, i.Pinned ? "Unpin" : "Pin"); DockPanel.SetDock(pin, Dock.Right); d.Children.Add(pin);
            UIElement lead = c.Value is BitmapSource s ? Picture(s, 26, 6, "") : I(c.Kind == "files" ? "\uE8B7" : "\uE8D2", 14, Soft); var words = T(c.Label, 13);
            var row = new DockPanel(); ((FrameworkElement)lead).Margin = new(0, 0, 10, 0); DockPanel.SetDock(lead, Dock.Left); row.Children.Add(lead); row.Children.Add(words);
            var b = Btn(row, () => Use(c), "Copy again", new(10, 6, 10, 6), 9, Tile); b.HorizontalContentAlignment = HorizontalAlignment.Left; d.Children.Add(b); l.Put(d);
        }
        return Filled(Scroll(l), Foot(note != "" ? note : "Select an item to copy it again.", ("Clear", () => { Clips.Clear(); note = ""; Draw(); })));
    }
    UIElement TimerTab() {
        var now = DateTime.Now;
        if (Clock.State == Countdown.Phase.Idle) {
            var r = Row(8); foreach (var m in new[] { 1, 5, 10, 15, 30, 60 }) r.Put(Btn(Col(0, Mid(T(m.ToString(), 22, null, true)), Mid(T("min", 11, Soft))), () => { Clock.Start(TimeSpan.FromMinutes(m), DateTime.Now); Draw(); }, $"Start {m} minutes", new(17, 10, 17, 10), 14, Tile));
            r.HorizontalAlignment = HorizontalAlignment.Center;
            var f = Btn(T($"Start focus rounds: {O.FocusMinutes} min focus, {O.BreakMinutes} min break", 13, null, true), () => { Clock.StartFocus(TimeSpan.FromMinutes(O.FocusMinutes), TimeSpan.FromMinutes(O.BreakMinutes), DateTime.Now); Draw(); }, "Start focus rounds", new(18, 11, 18, 11), 14, Tile); f.HorizontalAlignment = HorizontalAlignment.Center;
            var c = Col(14, r, f); c.VerticalAlignment = VerticalAlignment.Center; return c;
        }
        var t = T(Text.Clock(Clock.Left(now)), 60, null, true); var bar = Sized(Bar(Clock.Done(now), 6, Tint), 320); var what = T(Clock.State switch { Countdown.Phase.Focus => $"Focus, round {Clock.Rounds + 1}", Countdown.Phase.Break => "Break", _ => "Timer" }, 14, Tint, true);
        var phase = Clock.State; live = () => { if (Clock.State != phase) { Draw(); return; } t.Text = Text.Clock(Clock.Left(DateTime.Now)); SetBar((Grid)bar, Clock.Done(DateTime.Now)); };
        var all = Col(8, Mid(what), Mid(t), Mid(bar), Mid(Row(8, Btn(T(Clock.Paused ? "Resume" : "Pause", 13, null, true), () => { Clock.Toggle(DateTime.Now); Draw(); }, Clock.Paused ? "Resume" : "Pause", new(20, 9, 20, 9), 14, Tile), Btn(T("Stop", 13), () => { Clock.Stop(); Draw(); }, "Stop", new(20, 9, 20, 9), 14, Tile)))); all.VerticalAlignment = VerticalAlignment.Center; return all;
    }
    static FrameworkElement Mid(FrameworkElement e) { e.HorizontalAlignment = HorizontalAlignment.Center; return e; }
    static (long down, long up) Net() { long d = 0, u = 0; try { foreach (var n in NetworkInterface.GetAllNetworkInterfaces()) if (n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType is not (NetworkInterfaceType.Loopback or NetworkInterfaceType.Tunnel)) { var s = n.GetIPStatistics(); d += s.BytesReceived; u += s.BytesSent; } } catch (NetworkInformationException) { } return (d, u); }
    UIElement SystemTab() {
        (TextBlock big, TextBlock small, Grid bar, Border card) Make(string name) { var a = T("–", 24, null, true); var s = T("", 11.5, Soft); var b = Bar(0, 6, Tint); return (a, s, b, Card(Col(7, T(name, 12.5, Soft), a, b, s), 14)); }
        var cpu = Make("Processor"); var mem = Make("Memory"); var disk = Make("Disk"); var net = Make("Network"); net.bar.Visibility = Visibility.Hidden; var was = Net(); var at = DateTime.Now;
        void Read() {
            var c = Native.Cpu(); cpu.big.Text = $"{c:0%}"; SetBar(cpu.bar, c); cpu.small.Text = Environment.ProcessorCount + " threads";
            var (u, t) = Native.Memory(); mem.big.Text = $"{u / t:0%}"; SetBar(mem.bar, u / t); mem.small.Text = $"{Text.Size(u)} of {Text.Size(t)}";
            try { var d = new DriveInfo(Path.GetPathRoot(Environment.SystemDirectory)!); double full = 1 - (double)d.TotalFreeSpace / d.TotalSize; disk.big.Text = $"{full:0%}"; SetBar(disk.bar, full); disk.small.Text = Text.Size(d.AvailableFreeSpace) + " free"; } catch (IOException) { disk.small.Text = "Not available"; }
            var n = Net(); var s = Math.Max(.5, (DateTime.Now - at).TotalSeconds); net.big.Text = Text.Size(Math.Max(0, n.down - was.down) / s) + "/s"; net.small.Text = "Up " + Text.Size(Math.Max(0, n.up - was.up) / s) + "/s"; was = n; at = DateTime.Now;
        }
        Read(); live = Read; var g = new System.Windows.Controls.Primitives.UniformGrid { Columns = 4, VerticalAlignment = VerticalAlignment.Center }; foreach (var x in new[] { cpu, mem, disk, net }) { x.card.Margin = new(4); x.big.FontSize = 20; g.Children.Add(x.card); } return g;
    }
    UIElement ToolsTab() {
        UIElement Tool(string glyph, string name, bool on, Action a) { var b = Btn(Col(7, I(glyph, 19, on ? Brushes.Black : Ink), Mid(T(name, 11.5, on ? Brushes.Black : Ink))), a, name, new(4, 12, 4, 10), 14, on ? Tint : Tile); b.Margin = new(4); return b; }
        var g = new System.Windows.Controls.Primitives.UniformGrid { Columns = 4 };
        g.Children.Add(Tool("\uEC32", "Keep awake", Native.Awake, () => { Native.Awake = !Native.Awake; Draw(); }));
        g.Children.Add(Tool("\uE708", "Dark mode", Native.Dark, () => { Native.Dark = !Native.Dark; Draw(); }));
        g.Children.Add(Tool("\uE8C6", "Screenshot", false, () => { Show(false); Try(() => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("ms-screenclip:") { UseShellExecute = true })); }));
        g.Children.Add(Tool("\uE72E", "Lock", false, () => Native.LockWorkStation()));
        g.Children.Add(Tool("\uE71D", "All apps", false, () => { Show(false); app.OpenLauncher(); }));
        g.Children.Add(Tool("\uE74D", "Empty bin", false, () => Native.SHEmptyRecycleBin(handle, null, 0)));
        g.Children.Add(Tool("\uE90F", "Task Manager", false, () => Try(() => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("taskmgr.exe") { UseShellExecute = true }))));
        g.Children.Add(Tool("\uE713", "Settings", false, app.OpenSettings));
        var v = new DockPanel { Margin = new(4, 8, 4, 0) }; var mute = Btn(I(volume.Muted ? "\uE74F" : "\uE767", 16), () => { volume.Muted = !volume.Muted; }, volume.Muted ? "Unmute" : "Mute"); mute.Margin = new(0, 0, 10, 0); DockPanel.SetDock(mute, Dock.Left); v.Children.Add(mute); v.Children.Add(Bar(volume.Muted ? 0 : volume.Level, 8, Tint, x => { volume.Muted = false; volume.Level = x; })); v.IsEnabled = volume.Ready; return Filled(g, v);
    }
}
