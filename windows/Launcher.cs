using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using static Onset.Look;
namespace Onset;

/// Every app in the Start menu on one screen, with search.
sealed class Launcher : Window {
    public sealed class Entry(string name, string id) { public readonly string Name = name, Id = id; public BitmapSource? Icon; public bool Asked; }
    static List<Entry> all = []; static Task? loading;
    readonly App app; readonly TextBox find = new(); readonly WrapPanel grid = new() { HorizontalAlignment = HorizontalAlignment.Center }; readonly ScrollViewer scroll; readonly TextBlock none = T("", 16, Soft);
    List<Entry> shown = []; int pick; bool closing;

    /// Reads the app list on its own thread, because Windows can take a moment to answer.
    public static Task Load() {
        if (loading is { IsCompleted: false }) return loading;
        var done = new TaskCompletionSource(); loading = done.Task;
        var t = new Thread(() => {
            var l = new List<Entry>();
            try {
                dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application")!)!; dynamic items = shell.NameSpace("shell:AppsFolder").Items(); int n = items.Count;
                for (var i = 0; i < n; i++) { dynamic f = items.Item(i); string name = f.Name, id = f.Path; if (!string.IsNullOrWhiteSpace(name) && !string.IsNullOrWhiteSpace(id) && !id.StartsWith("http", StringComparison.OrdinalIgnoreCase)) l.Add(new(name, id)); }
            } catch (Exception e) { Trace.WriteLine(e); }
            var old = all.ToDictionary(e => e.Id, StringComparer.OrdinalIgnoreCase);
            if (l.Count > 0) all = [.. l.DistinctBy(e => e.Id, StringComparer.OrdinalIgnoreCase).Select(e => old.TryGetValue(e.Id, out var o) && o.Name == e.Name ? o : e).OrderBy(e => e.Name, StringComparer.CurrentCultureIgnoreCase)];
            done.SetResult();
        }) { IsBackground = true }; t.SetApartmentState(ApartmentState.STA); t.Start(); return loading;
    }
    public static int Count => all.Count;
    public int Shown => shown.Count;

    public Launcher(App a) {
        app = a; Title = "Onset apps"; WindowStyle = WindowStyle.None; AllowsTransparency = true; ResizeMode = ResizeMode.NoResize; Topmost = true; ShowInTaskbar = false; Background = Horizon();
        Left = Top = 0; Width = SystemParameters.PrimaryScreenWidth; Height = SystemParameters.PrimaryScreenHeight;
        find.FontSize = 16; find.FontFamily = Look.Font; find.Foreground = Ink; find.CaretBrush = Ink; find.Background = Clear; find.BorderThickness = default; find.VerticalContentAlignment = VerticalAlignment.Center; System.Windows.Automation.AutomationProperties.SetName(find, "Search apps");
        var hint = T("Search apps", 16, Soft); hint.IsHitTestVisible = false; hint.Margin = new(2, 0, 0, 0);
        find.TextChanged += (_, _) => { hint.Visibility = find.Text == "" ? Visibility.Visible : Visibility.Hidden; pick = 0; Fill(); };
        var box = new DockPanel(); var g = I("\uE721", 16, Soft); g.Margin = new(0, 0, 10, 0); DockPanel.SetDock(g, Dock.Left); box.Children.Add(g); box.Children.Add(new Grid { Children = { hint, find } });
        var bar = new Border { Child = box, Background = Tile, CornerRadius = new(22), Padding = new(20, 11, 20, 11), Width = 400, Margin = new(0, 64, 0, 28) }; none.HorizontalAlignment = HorizontalAlignment.Center; none.Margin = new(0, 40, 0, 0);
        scroll = new() { Content = new Grid { Children = { grid, none } }, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, Focusable = false, Margin = new(0, 0, 0, 40) };
        var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(scroll); Content = d;
        MouseLeftButtonUp += (_, _) => Leave(); Deactivated += (_, _) => Leave(); PreviewKeyDown += Keys; Closing += (_, _) => closing = true;
        Loaded += async (_, _) => { Arrive(d, 14, 260); Activate(); Native.SetForegroundWindow(new System.Windows.Interop.WindowInteropHelper(this).Handle); find.Focus(); Fill(); var n = all; await Load(); if (!closing && !n.Select(e => e.Id).SequenceEqual(all.Select(e => e.Id))) Fill(); };
    }
    /// A dark sky with light coming over the horizon at the bottom.
    static Brush Horizon() { var b = new RadialGradientBrush(new GradientStopCollection { new(C("#F0204F9C"), 0), new(C("#EE0D1E40"), .45), new(C("#EC05080F"), 1) }) { Center = new(.5, 1.12), GradientOrigin = new(.5, 1.12), RadiusX = .95, RadiusY = .8 }; b.Freeze(); return b; }
    void Leave() { if (!closing) Close(); }
    public void Fill(string? query = null) {
        if (query != null) find.Text = query;
        var cols = app.Options.LauncherColumns; double cell = Math.Min(150, (Width - 160) / cols); grid.Width = cell * cols;
        shown = [.. all.Select(e => (e, s: Text.Score(e.Name, find.Text))).Where(x => x.s > 0).OrderByDescending(x => x.s).Select(x => x.e)]; grid.Children.Clear();
        for (var i = 0; i < shown.Count; i++) {
            var e = shown[i]; var pic = new Image { Width = 56, Height = 56, Source = e.Icon }; var art = new Grid { Children = { I("\uECAA", 34, Soft), pic } }; if (e.Icon != null) art.Children.RemoveAt(0); var name = T(e.Name, 13); name.HorizontalAlignment = HorizontalAlignment.Center; name.MaxWidth = cell - 20;
            var b = Btn(Col(8, art, name), () => Run(e), e.Name, new(8, 14, 8, 12), 18, i == pick && find.Text != "" ? Hover : null); b.Width = cell; b.Focusable = false; grid.Children.Add(b);
            if (e.Icon == null) _ = Paint(e, pic, art);
        }
        none.Text = shown.Count > 0 ? "" : all.Count == 0 ? "Loading apps…" : "No apps match.";
    }
    static async Task Paint(Entry e, Image to, Grid art) { if (!e.Asked) { e.Asked = true; e.Icon = await Task.Run(() => Native.Icon("shell:AppsFolder\\" + e.Id, 96)); } if (e.Icon != null) { to.Source = e.Icon; if (art.Children.Count > 1) art.Children.RemoveAt(0); } }
    /// Opens an app by its Start menu name. Returns false if there is no such app.
    public static bool Launch(string name) { var e = all.Find(x => x.Name == name); if (e != null) Start(e); return e != null; }
    void Run(Entry e) { Start(e); Leave(); }
    static void Start(Entry e) { try { Process.Start(new ProcessStartInfo("explorer.exe") { ArgumentList = { "shell:AppsFolder\\" + e.Id }, UseShellExecute = false }); } catch (System.ComponentModel.Win32Exception x) { Trace.WriteLine(x); } }
    void Keys(object s, KeyEventArgs e) {
        var cols = app.Options.LauncherColumns; int go = e.Key switch { Key.Down => cols, Key.Up => -cols, Key.Right when find.CaretIndex == find.Text.Length => 1, Key.Left when find.Text == "" || pick > 0 => -1, _ => 0 };
        if (e.Key == Key.Escape) { e.Handled = true; if (find.Text != "") find.Text = ""; else Leave(); }
        else if (e.Key == Key.Enter) { e.Handled = true; if (pick < shown.Count) Run(shown[pick]); }
        else if (go != 0 && shown.Count > 0) { e.Handled = true; if (pick < grid.Children.Count) ((Button)grid.Children[pick]).Background = Clear; pick = Math.Clamp(pick + go, 0, shown.Count - 1); var b = (Button)grid.Children[pick]; b.Background = Hover; b.BringIntoView(); }
    }
}
