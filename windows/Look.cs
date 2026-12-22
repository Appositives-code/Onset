using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Shapes;
using Path = System.Windows.Shapes.Path;
namespace Onset;

/// Colors, type and small building blocks shared by every window.
static class Look {
    public static readonly FontFamily Font = new(new Uri("pack://application:,,,/"), "./fonts/#Onset Inter, Segoe UI Variable Text, Segoe UI"), Icons = new("Segoe Fluent Icons, Segoe MDL2 Assets");
    public static readonly Brush Ink = B("#F2F5FA"), Soft = B("#9AA1AD"), Tile = B("#1BFFFFFF"), Hover = B("#2AFFFFFF"), Clear = Brushes.Transparent, Page = B("#0F141D"), Side = B("#171D28"), Raised = B("#1B2230");
    public static Color C(string hex) => (Color)ColorConverter.ConvertFromString(hex);
    public static Brush B(string hex) { var b = new SolidColorBrush(C(hex)); b.Freeze(); return b; }
    public static Brush Skin(Options o) {
        Brush b = o.Skin switch {
            "gradient" => new LinearGradientBrush(C(o.Color1), C(o.Color2), 90),
            "moonlight" => new LinearGradientBrush(C("#141A2B"), C("#04060C"), 90),
            "glass" => new LinearGradientBrush(new GradientStopCollection { new(C("#8A283246"), 0), new(C("#940C111B"), 1) }, 90),
            "frosted" => new LinearGradientBrush(new GradientStopCollection { new(C("#E6222A38"), 0), new(C("#EB10151F"), 1) }, 90),
            _ => new SolidColorBrush(Colors.Black) };
        b.Freeze(); return b;
    }
    /// Moonlight brings its own silver, unless another accent color was chosen.
    public static Brush Accent(Options o) => B(o.Skin == "moonlight" && o.Accent == "#5AA9FF" ? "#C9D7F5" : o.Accent);
    static Pen Rim(double width, Point from, Point to, params (string c, double at)[] s) { var p = new Pen(new LinearGradientBrush(new GradientStopCollection(s.Select(x => new GradientStop(C(x.c), x.at))), from, to), width); p.Freeze(); return p; }
    /// The bright edge that glass and moonlight have by themselves.
    public static readonly Pen GlassRim = Rim(1.2, new(0, 0), new(1, 1), ("#A6FFFFFF", 0), ("#1FFFFFFF", .45), ("#73FFFFFF", 1)), MoonRim = Rim(1.2, new(0, 0), new(1, 0), ("#1ACCDEFF", 0), ("#38CCDEFF", .5), ("#B3CCDEFF", 1)), FrostRim = Rim(1, new(0, 0), new(0, 1), ("#30FFFFFF", 0), ("#30FFFFFF", 1));
    static readonly Brush Sheen = Froze(new LinearGradientBrush(new GradientStopCollection { new(C("#38FFFFFF"), 0), new(C("#08FFFFFF"), .38), new(C("#00FFFFFF"), .7), new(C("#17FFFFFF"), 1) }, new Point(0, 0), new Point(1, 1)));
    static readonly (double x, double y, byte a)[] Stars = [(.06, .62, 128), (.13, .86, 76), (.24, .74, 165), (.35, .9, 90), (.47, .58, 76), (.55, .88, 153), (.66, .7, 90), (.93, .8, 140), (.97, .52, 76)];
    static Brush Froze(Brush b) { b.Freeze(); return b; }
    /// The light on a surface: a sheen across clear glass, or a glow from above and a few still stars for moonlight.
    public static void Light(DrawingContext d, string skin, double w, double h) {
        if (skin == "glass") d.DrawRectangle(Sheen, null, new(0, 0, w, h)); if (skin != "moonlight") return;
        var r = Math.Max(w * .5, 60); d.DrawRectangle(Froze(new RadialGradientBrush(new GradientStopCollection { new(C("#6BCCDEFF"), 0), new(C("#26CCDEFF"), .3), new(C("#00CCDEFF"), 1) }) { MappingMode = BrushMappingMode.Absolute, Center = new(w * .8, -h * .12), GradientOrigin = new(w * .8, -h * .12), RadiusX = r, RadiusY = r }), null, new(0, 0, w, h));
        if (h > 90) foreach (var (x, y, a) in Stars) d.DrawEllipse(Froze(new SolidColorBrush(Color.FromArgb(a, 204, 222, 255))), null, new(w * x, h * y), .8, .8);
    }
    public static TextBlock T(string s, double size = 13, Brush? c = null, bool bold = false) => new() { Text = s, FontSize = size, Foreground = c ?? Ink, FontFamily = Font, LineHeight = Math.Round(size * 1.3), LineStackingStrategy = LineStackingStrategy.BlockLineHeight, FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal, TextTrimming = TextTrimming.CharacterEllipsis, VerticalAlignment = VerticalAlignment.Center };
    public static TextBlock I(string glyph, double size = 16, Brush? c = null) => new() { Text = glyph, FontSize = size, Foreground = c ?? Ink, FontFamily = Icons, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
    /// A real button, so the keyboard and screen readers can use it.
    public static Button Btn(UIElement inside, Action act, string name, Thickness? pad = null, double round = 10, Brush? back = null) {
        var f = new FrameworkElementFactory(typeof(Border)); f.SetValue(Border.CornerRadiusProperty, new CornerRadius(round));
        f.SetBinding(Border.BackgroundProperty, new System.Windows.Data.Binding("Background") { RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent });
        f.SetBinding(Border.PaddingProperty, new System.Windows.Data.Binding("Padding") { RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent });
        var c = new FrameworkElementFactory(typeof(ContentPresenter)); c.SetBinding(FrameworkElement.HorizontalAlignmentProperty, new System.Windows.Data.Binding("HorizontalContentAlignment") { RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent }); c.SetValue(FrameworkElement.VerticalAlignmentProperty, VerticalAlignment.Center); f.AppendChild(c);
        var b = new Button { Content = inside, Padding = pad ?? new Thickness(8), Background = back ?? Clear, BorderThickness = default, Cursor = Cursors.Hand, ToolTip = name, Template = new ControlTemplate(typeof(Button)) { VisualTree = f }, FocusVisualStyle = Focus(round) };
        var rest = b.Background; b.MouseEnter += (_, _) => b.Background = Hover; b.MouseLeave += (_, _) => b.Background = rest; b.Click += (_, e) => { e.Handled = true; act(); };
        var z = new ScaleTransform(1, 1); b.RenderTransform = z; b.RenderTransformOrigin = new(.5, .5); void Press(double v) { if (!Motion) return; var a = new DoubleAnimation(v, TimeSpan.FromMilliseconds(v < 1 ? 70 : 220)) { EasingFunction = new QuadraticEase { EasingMode = EasingMode.EaseOut } }; z.BeginAnimation(ScaleTransform.ScaleXProperty, a); z.BeginAnimation(ScaleTransform.ScaleYProperty, a); }
        b.PreviewMouseLeftButtonDown += (_, _) => Press(.95); b.PreviewMouseLeftButtonUp += (_, _) => Press(1); b.MouseLeave += (_, _) => { if (z.ScaleX < 1) Press(1); };
        System.Windows.Automation.AutomationProperties.SetName(b, name); return b;
    }
    static Style Focus(double r) {
        var f = new FrameworkElementFactory(typeof(Rectangle)); f.SetValue(Shape.StrokeProperty, B("#5AA9FF")); f.SetValue(Shape.StrokeThicknessProperty, 2.0); f.SetValue(Rectangle.RadiusXProperty, r); f.SetValue(Rectangle.RadiusYProperty, r);
        var s = new Style(); s.Setters.Add(new Setter(Control.TemplateProperty, new ControlTemplate { VisualTree = f })); return s;
    }
    public static StackPanel Row(double gap, params UIElement[] c) => Stack(Orientation.Horizontal, gap, c);
    public static StackPanel Col(double gap, params UIElement[] c) => Stack(Orientation.Vertical, gap, c);
    static StackPanel Stack(Orientation o, double gap, UIElement[] c) {
        var p = new StackPanel { Orientation = o, Tag = gap }; foreach (var e in c) p.Put(e); return p;
    }
    /// Adds a child with the gap its row or column was made with.
    public static void Put(this StackPanel p, UIElement e) {
        if (p.Children.Count > 0 && e is FrameworkElement f && p.Tag is double gap) f.Margin = p.Orientation == Orientation.Horizontal ? new(gap + f.Margin.Left, f.Margin.Top, f.Margin.Right, f.Margin.Bottom) : new(f.Margin.Left, gap + f.Margin.Top, f.Margin.Right, f.Margin.Bottom);
        p.Children.Add(e);
    }
    /// Five dots that fill up with the level.
    public static StackPanel Dots(double v, Brush c) { var r = Row(5); var on = (int)Math.Round(Math.Clamp(v, 0, 1) * 5); for (var i = 0; i < 5; i++) r.Put(new Ellipse { Width = 8, Height = 8, Fill = i < on ? c : Hover, VerticalAlignment = VerticalAlignment.Center }); return r; }
    /// Four small bars that move while music plays. They run at a low frame rate, and stay still if animation is off in Windows.
    public static StackPanel Wave(Brush c) {
        var r = Row(3); double[] h = [8, 14, 10, 5]; r.Height = 16;
        for (var i = 0; i < 4; i++) {
            var b = new Border { Width = 3, Height = h[i], Background = c, CornerRadius = new(1.5), VerticalAlignment = VerticalAlignment.Center }; r.Put(b); if (!Motion) continue;
            var a = new DoubleAnimation(4, 15, TimeSpan.FromMilliseconds(420 + i * 90)) { AutoReverse = true, RepeatBehavior = RepeatBehavior.Forever, BeginTime = TimeSpan.FromMilliseconds(-i * 170) }; Timeline.SetDesiredFrameRate(a, 12);
            b.Loaded += (_, _) => b.BeginAnimation(FrameworkElement.HeightProperty, a); b.Unloaded += (_, _) => b.BeginAnimation(FrameworkElement.HeightProperty, null);
        }
        return r;
    }
    public static Border Card(UIElement c, double pad = 12) => new() { Child = c, Background = Tile, CornerRadius = new(14), Padding = new(pad) };
    /// A bar from 0 to 1. Clicking it reports where, when asked to.
    public static Grid Bar(double v, double h, Brush fill, Action<double>? set = null) {
        v = double.IsFinite(v) ? Math.Clamp(v, 0, 1) : 0;
        var g = new Grid { Background = Clear, Height = Math.Max(h, set == null ? h : 18), Cursor = set == null ? null : Cursors.Hand };
        g.ColumnDefinitions.Add(new() { Width = new(v, GridUnitType.Star) }); g.ColumnDefinitions.Add(new() { Width = new(1 - v, GridUnitType.Star) });
        var back = new Border { Background = Hover, CornerRadius = new(h / 2), Height = h }; Grid.SetColumnSpan(back, 2); g.Children.Add(back);
        g.Children.Add(new Border { Background = fill, CornerRadius = new(h / 2), Height = h });
        if (set != null) g.MouseLeftButtonDown += (_, e) => { e.Handled = true; if (g.ActualWidth > 0) set(Math.Clamp(e.GetPosition(g).X / g.ActualWidth, 0, 1)); };
        return g;
    }
    public static void SetBar(Grid g, double v) { v = double.IsFinite(v) ? Math.Clamp(v, 0, 1) : 0; g.ColumnDefinitions[0].Width = new(v, GridUnitType.Star); g.ColumnDefinitions[1].Width = new(1 - v, GridUnitType.Star); }
    public static UIElement Picture(ImageSource? s, double size, double round, string glyph) => new Border { Width = size, Height = size, CornerRadius = new(round), Background = s == null ? Tile : new ImageBrush(s) { Stretch = Stretch.UniformToFill }, Child = s == null ? I(glyph, size * .4, Soft) : null };
    /// A rounded text button: filled with the accent color for the main action, gray for the rest.
    public static Button Pill(string name, Action act, Brush? fill = null) => Btn(T(name, 12.5, fill == null ? Ink : Brushes.Black, true), act, name, new(14, 7, 14, 7), 15, fill ?? Tile);
    /// A plain text button in the accent color.
    public static Button Link(string name, Action act, Brush c) => Btn(T(name, 12.5, c), act, name, new(7, 3, 7, 3), 8);
    /// A ring that fills clockwise.
    public static Grid Ring(double v, double size, double line, Brush c, UIElement inside) {
        var g = new Grid { Width = size, Height = size }; g.Children.Add(new Ellipse { Stroke = Hover, StrokeThickness = line }); g.Children.Add(new Path { Stroke = c, StrokeThickness = line, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round, Tag = line }); g.Children.Add(inside); SetRing(g, v); return g;
    }
    public static void SetRing(Grid g, double v) {
        var p = (Path)g.Children[1]; v = double.IsFinite(v) ? Math.Clamp(v, 0, .9999) : 0; double r = (g.Width - p.StrokeThickness) / 2, m = g.Width / 2, a = v * Math.Tau; if (v <= 0) { p.Data = null; return; }
        var f = new PathFigure { StartPoint = new(m, m - r) }; f.Segments.Add(new ArcSegment(new(m + r * Math.Sin(a), m - r * Math.Cos(a)), new(r, r), 0, v > .5, SweepDirection.Clockwise, true)); p.Data = new PathGeometry([f]);
    }
    /// A small filled line graph of values from 0 to 1.
    public static FrameworkElement Graph(IReadOnlyList<double> v, double w, double h, Color c) {
        var g = new Grid { Width = w, Height = h }; if (v.Count < 2) return g; var pts = v.Select((y, i) => new Point(w * i / (v.Count - 1), h - 2 - Math.Clamp(y, 0, 1) * (h - 4))).ToArray();
        var area = new Polygon { Points = [.. pts, new(w, h), new(0, h)], Fill = new LinearGradientBrush(Color.FromArgb(90, c.R, c.G, c.B), Color.FromArgb(0, c.R, c.G, c.B), 90) }; g.Children.Add(area);
        g.Children.Add(new Polyline { Points = [.. pts], Stroke = new SolidColorBrush(c), StrokeThickness = 2, StrokeLineJoin = PenLineJoin.Round }); return g;
    }
    public static bool Motion => SystemParameters.ClientAreaAnimation;
    /// Fades something in while it settles into place.
    public static void Arrive(FrameworkElement e, double fromY = 7, int ms = 220) {
        if (!Motion) return; var ease = new CubicEase { EasingMode = EasingMode.EaseOut }; var t = new TranslateTransform(0, fromY); e.RenderTransform = t; e.Opacity = 0;
        t.BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(0, TimeSpan.FromMilliseconds(ms)) { EasingFunction = ease }); e.BeginAnimation(UIElement.OpacityProperty, new DoubleAnimation(1, TimeSpan.FromMilliseconds(ms)) { EasingFunction = ease });
    }
    public static void To(FrameworkElement e, DependencyProperty p, double v, int ms = 320) {
        if (!Motion) { e.BeginAnimation(p, null); e.SetValue(p, v); return; }
        e.BeginAnimation(p, new DoubleAnimation(v, TimeSpan.FromMilliseconds(ms)) { EasingFunction = new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = .18 } });
    }
    public static DropShadowEffect Shadow => new() { BlurRadius = 34, ShadowDepth = 8, Opacity = .5, Direction = 270 };
}

/// The island's outline: it grows out of the screen edge with curved shoulders, or floats as a pill.
sealed class Shell : Decorator {
    public Brush? Fill; public Pen? Edge; public double Flare = 8, Round = 16; public bool Pill; public string Skin = ""; public Color? Glow;
    /// The cover's color, spread softly behind it.
    void Shine(DrawingContext d, double w, double h) { if (Glow is not { } g) return; var c = new Point(w * .13, h * .58); var b = new RadialGradientBrush(new GradientStopCollection { new(Color.FromArgb(96, g.R, g.G, g.B), 0), new(Color.FromArgb(34, g.R, g.G, g.B), .45), new(Color.FromArgb(0, g.R, g.G, g.B), 1) }) { MappingMode = BrushMappingMode.Absolute, Center = c, GradientOrigin = c, RadiusX = w * .46, RadiusY = h * 1.25 }; b.Freeze(); d.DrawRectangle(b, null, new(0, 0, w, h)); }
    protected override Size MeasureOverride(Size s) { Child?.Measure(s); return new(0, 0); }
    protected override Size ArrangeOverride(Size s) { var f = Pill ? 0 : Math.Min(Flare, s.Width / 2); Child?.Arrange(new(f, 0, Math.Max(0, s.Width - 2 * f), s.Height)); InvalidateVisual(); return s; }
    protected override void OnRender(DrawingContext d) {
        double w = RenderSize.Width, h = RenderSize.Height; if (w < 1 || h < 1) return;
        if (Pill) { var r = Math.Min(Round, h / 2); d.DrawRoundedRectangle(Fill, null, new(0, 0, w, h), r, r); d.PushClip(new RectangleGeometry(new(0, 0, w, h), r, r)); Look.Light(d, Skin, w, h); Shine(d, w, h); d.Pop(); if (Edge != null) d.DrawRoundedRectangle(null, Edge, new(.6, .6, w - 1.2, h - 1.2), r, r); return; }
        double f = Math.Min(Flare, h / 2), b = Math.Max(0, Math.Min(Round, Math.Min(h - f, (w - 2 * f) / 2))), k = b * .3; var g = new StreamGeometry();
        using (var c = g.Open()) {
            c.BeginFigure(new(0, 0), true, false); c.QuadraticBezierTo(new(f, 0), new(f, f), true, true); c.LineTo(new(f, h - b), true, true); c.BezierTo(new(f, h - k), new(f + k, h), new(f + b, h), true, true);
            c.LineTo(new(w - f - b, h), true, true); c.BezierTo(new(w - f - k, h), new(w - f, h - k), new(w - f, h - b), true, true); c.LineTo(new(w - f, f), true, true); c.QuadraticBezierTo(new(w - f, 0), new(w, 0), true, true);
        }
        g.Freeze(); d.DrawGeometry(Fill, null, g); d.PushClip(g); Look.Light(d, Skin, w, h); Shine(d, w, h); d.Pop();
        if (Edge != null) { d.PushClip(new RectangleGeometry(new(0, 1.5, w, h))); d.DrawGeometry(null, Edge, g); d.Pop(); }
    }
}
