using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using static Onset.Look;
namespace Onset;

/// The settings window. Every change shows on the island straight away.
sealed class Settings : Window {
    readonly App app; readonly ContentControl body = new(); readonly StackPanel side = new() { Margin = new(12, 18, 12, 12) }; public string Page = "Appearance"; Options O => app.Options;
    public static readonly string[] Pages = ["Appearance", "Tabs", "Features", "About"];
    static readonly Dictionary<string, (string glyph, string what)> Icons_ = new() { ["Appearance"] = ("\uE790", "Shape the island your way"), ["Tabs"] = ("\uE8A9", "Choose what opens, and in what order"), ["Features"] = ("\uE9E9", "Turn things on or off"), ["About"] = ("\uE946", "Version, privacy and help") };
    public Settings(App a) {
        app = a; Title = "Onset Settings"; Width = 800; Height = 640; MinWidth = 700; MinHeight = 420; Background = Look.Page; WindowStartupLocation = WindowStartupLocation.CenterScreen; UseLayoutRounding = true; Icon = App.Mark(64); SourceInitialized += (_, _) => Native.DarkTitle(new System.Windows.Interop.WindowInteropHelper(this).Handle, 0x281D17);
        var g = new Grid(); g.ColumnDefinitions.Add(new() { Width = new(196) }); g.ColumnDefinitions.Add(new()); g.Children.Add(new Border { Background = Side, Child = side }); Grid.SetColumn(body, 1); body.Focusable = false; g.Children.Add(body); Content = g; Draw();
    }
    void Changed(bool redraw = false) { app.Save(); if (redraw) Draw(); }
    public void Draw() {
        side.Children.Clear(); side.Children.Add(new Border { Child = Row(10, new Image { Source = App.Mark(56), Width = 28, Height = 28 }, T("Onset", 18, null, true)), Margin = new(10, 0, 0, 16) });
        foreach (var p in Pages) { var b = Btn(Row(12, I(Icons_[p].glyph, 15, p == Page ? Accent(O) : Soft), T(p, 13.5, p == Page ? Ink : B("#C4CAD4"), p == Page)), () => { Page = p; Draw(); }, p, new(12, 9, 12, 9), 10, p == Page ? Tile : null); b.HorizontalContentAlignment = HorizontalAlignment.Left; side.Put(b); }
        var c = Page switch { "Tabs" => TabsPage(), "Features" => FeaturePage(), "About" => About(), _ => Appearance() };
        c.Children.Insert(0, Col(2, T(Page, 25, null, true), T(Icons_[Page].what, 13.5, Soft))); c.Margin = new(28, 22, 28, 28); body.Content = new ScrollViewer { Content = c, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false };
    }
    static StackPanel Group(string title, params UIElement[] rows) { var s = Col(12, rows); return Col(9, T(title, 13.5, null, true), new Border { Child = s, Background = Raised, CornerRadius = new(16), Padding = new(18, 16, 18, 16) }); }
    static StackPanel Pages_(params StackPanel[] g) { foreach (var x in g) x.Margin = new(0, 20, 0, 0); return Col(0, g); }
    static DockPanel Line(string name, FrameworkElement control) { var d = new DockPanel { LastChildFill = false }; var t = T(name, 13.5); DockPanel.SetDock(t, Dock.Left); d.Children.Add(t); control.VerticalAlignment = VerticalAlignment.Center; System.Windows.Automation.AutomationProperties.SetName(control, name); DockPanel.SetDock(control, Dock.Right); d.Children.Add(control); return d; }
    DockPanel Switch(string name, bool on, Action<bool> set) { var c = new CheckBox { IsChecked = on }; c.Click += (_, _) => { set(c.IsChecked == true); Changed(); }; return Line(name, c); }
    DockPanel Number(string name, double v, double min, double max, string unit, Action<double> set) {
        var s = new Slider { Minimum = min, Maximum = max, Value = v, Width = 190, IsSnapToTickEnabled = true, TickFrequency = 1, VerticalAlignment = VerticalAlignment.Center }; var t = T($"{v:0} {unit}", 13, Soft); t.Width = 58; t.TextAlignment = TextAlignment.Right;
        s.ValueChanged += (_, e) => { t.Text = $"{e.NewValue:0} {unit}"; set(e.NewValue); Changed(); }; System.Windows.Automation.AutomationProperties.SetName(s, name); return Line(name, Row(8, s, t));
    }
    /// One control with a filled choice, instead of separate buttons.
    DockPanel Choice(string name, string now, (string id, string name)[] all, Action<string> set) { var r = Row(0); foreach (var (id, n) in all) r.Put(Btn(T(n, 12.5, id == now ? Brushes.Black : Ink, id == now), () => { set(id); Changed(true); }, n, new(14, 6, 14, 6), 8, id == now ? Accent(O) : null)); return Line(name, new Border { Child = r, Background = Tile, CornerRadius = new(10), Padding = new(2) }); }
    static readonly (string name, string skin, string a, string b)[] Skins = [("Black", "black", "#000000", "#000000"), ("Horizon", "gradient", "#04070E", "#17428C"), ("Moonlight", "moonlight", "#2A3450", "#05070D"), ("Midnight", "gradient", "#08060F", "#33206B"), ("Ember", "gradient", "#0C0605", "#7A2E14"), ("Forest", "gradient", "#040A08", "#14573C"), ("Graphite", "gradient", "#0B0C0E", "#3A3F49"), ("Clear glass", "glass", "#8C96AB", "#59627A"), ("Frosted", "frosted", "#4A5366", "#262D3A")];
    UIElement Swatches() {
        var g = new System.Windows.Controls.Primitives.UniformGrid { Columns = 5, Margin = new(-5) };
        foreach (var (n, k, a, b) in Skins) { var on = O.Skin == k && (k != "gradient" || O.Color1 == a && O.Color2 == b); var paint = new LinearGradientBrush(C(a), C(b), 90);
            var t = Btn(Col(7, new Border { Height = 46, CornerRadius = new(11), Background = paint, Child = new Lit { Skin = k }, BorderThickness = new(on ? 2 : 1), BorderBrush = on ? Accent(O) : B("#30FFFFFF") }, new Border { Child = T(n, 12, on ? Ink : Soft, on), HorizontalAlignment = HorizontalAlignment.Center }), () => { O.Skin = k; if (k == "gradient") { O.Color1 = a; O.Color2 = b; } Changed(true); }, n, new(5), 12); t.HorizontalContentAlignment = HorizontalAlignment.Stretch; g.Children.Add(t); }
        return g;
    }
    DockPanel Colors_(string name, string now, string[] all, Action<string> set) {
        var r = Row(8); foreach (var h in all) { var b = Btn(new Border { Width = 22, Height = 22, CornerRadius = new(11), Background = B(h), BorderBrush = h == now ? Ink : B("#40FFFFFF"), BorderThickness = new(h == now ? 2 : 1) }, () => { set(h); Changed(true); }, h, new(1), 13); r.Put(b); }
        r.Put(Btn(T("Other…", 12), () => { using var d = new System.Windows.Forms.ColorDialog { FullOpen = true, Color = System.Drawing.ColorTranslator.FromHtml(now) }; if (d.ShowDialog() == System.Windows.Forms.DialogResult.OK) { set($"#{d.Color.R:X2}{d.Color.G:X2}{d.Color.B:X2}"); Changed(true); } }, "Choose another color", new(10, 5, 10, 5), 9, Tile)); return Line(name, r);
    }
    StackPanel Appearance() {
        var look = Group("Material", Swatches(), Colors_("Accent", O.Accent, ["#5AA9FF", "#F58C45", "#7BE0A6", "#FF86B4", "#B79CFF"], v => O.Accent = v));
        if (O.Skin == "gradient") { var s = (StackPanel)((Border)look.Children[1]).Child; foreach (var x in new[] { Colors_("Top color", O.Color1, ["#04070E", "#0B0C0E", "#1A1030"], v => O.Color1 = v), Colors_("Bottom color", O.Color2, ["#17428C", "#33206B", "#7A2E14", "#14573C"], v => O.Color2 = v) }) { x.Margin = new(0, 12, 0, 0); s.Children.Add(x); } }
        return Pages_(look, Group("Alerts", Choice("Volume and battery", O.Hud, [("bar", "Bar"), ("slim", "Slim"), ("icon", "Dots"), ("number", "Number")], v => { O.Hud = v; app.Island?.Say("\uE767", "Volume", .6); })),
            Group("Size", Number("Closed width", O.ClosedWidth, 120, 420, "px", v => O.ClosedWidth = v), Number("Closed height", O.ClosedHeight, 24, 48, "px", v => O.ClosedHeight = v), Number("Open width", O.OpenWidth, 640, 960, "px", v => O.OpenWidth = v), Number("Corners", O.Corner, 8, 44, "px", v => O.Corner = v), Switch("Float as a pill below the screen edge", O.Pill, v => O.Pill = v)));
    }
    StackPanel TabsPage() {
        var rows = O.Tabs.ToArray().Select(t => {
            void Move(int n) { var i = O.Tabs.IndexOf(t); if (i + n < 0 || i + n >= O.Tabs.Count) return; O.Tabs.RemoveAt(i); O.Tabs.Insert(i + n, t); Changed(true); }
            var on = !O.HiddenTabs.Contains(t); var name = Island.Tabs[t].name;
            return (UIElement)Line(name, Row(4, Btn(I("\uE70E", 12), () => Move(-1), $"Move {name} up"), Btn(I("\uE70D", 12), () => Move(1), $"Move {name} down"), Btn(T(on ? "Shown" : "Hidden", 13, on ? Ink : Soft), () => { if (on) { if (O.Shown.Count() > 1) O.HiddenTabs.Add(t); } else O.HiddenTabs.Remove(t); Changed(true); }, on ? $"Hide {name}" : $"Show {name}", new(14, 6, 14, 6), 14, Tile)));
        }).ToArray(); return Pages_(Group("Show and arrange", rows));
    }
    StackPanel FeaturePage() => Pages_(
        Group("Island", Switch("Open when the pointer touches it", O.OpenOnHover, v => O.OpenOnHover = v), Switch("Show music while it plays", O.ShowMusic, v => O.ShowMusic = v), Switch("Keep clipboard history until I quit", O.ClipHistory, v => O.ClipHistory = v)),
        Group("Launcher", Switch("Open with Ctrl, Shift and Space", O.Launcher, v => { O.Launcher = v; app.Keys(); }), Number("Apps in a row", O.LauncherColumns, 4, 12, "", v => O.LauncherColumns = (int)v)),
        Group("Focus rounds", Number("Focus", O.FocusMinutes, 1, 180, "min", v => O.FocusMinutes = (int)v), Number("Break", O.BreakMinutes, 1, 60, "min", v => O.BreakMinutes = (int)v)),
        Group("General", Switch("Open Onset when I sign in", Native.AtLogin, v => Native.AtLogin = v)));
    StackPanel About() {
        void Web(string u) { try { Process.Start(new ProcessStartInfo(u) { UseShellExecute = true }); } catch (System.ComponentModel.Win32Exception) { } }
        var v = typeof(App).Assembly.GetName().Version!; TextBlock P(string s) { var t = T(s, 14, Soft); t.TextWrapping = TextWrapping.Wrap; return t; }
        return Pages_(Group("Onset for Windows", T($"Version {v.Major}.{v.Minor}.{v.Build}", 14), P("Free and open source, under the MIT license."), Row(8, Btn(T("All versions", 13), () => Web("https://github.com/Appositives-code/Onset/releases"), "All versions", new(15, 8, 15, 8), 16, Tile), Btn(T("Report a problem", 13), () => Web("https://github.com/Appositives-code/Onset/issues"), "Report a problem", new(15, 8, 15, 8), 16, Tile))),
            Group("Privacy", P("Onset for Windows makes no network requests. Clipboard history stays in memory, and copies that a password manager marks as private are skipped.")));
    }
}
/// The light of a look, for its sample in Settings.
sealed class Lit : FrameworkElement { public string Skin = ""; protected override void OnRender(DrawingContext d) { double w = ActualWidth, h = ActualHeight; if (w < 1 || h < 1) return; d.PushClip(new RectangleGeometry(new(0, 0, w, h), 10, 10)); Light(d, Skin, w, h); d.Pop(); } }
