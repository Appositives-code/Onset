using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Shapes;
namespace Onset;

/// Colors, type and small building blocks shared by every window.
static class Look {
    public static readonly FontFamily Font = new("Segoe UI Variable Text, Segoe UI"), Icons = new("Segoe Fluent Icons, Segoe MDL2 Assets");
    public static readonly Brush Ink = B("#F2F5FA"), Soft = B("#98A3B5"), Tile = B("#18FFFFFF"), Hover = B("#2AFFFFFF"), Clear = Brushes.Transparent, Page = B("#0B0E14"), Side = B("#10141C");
    public static Color C(string hex) => (Color)ColorConverter.ConvertFromString(hex);
    public static Brush B(string hex) { var b = new SolidColorBrush(C(hex)); b.Freeze(); return b; }
    public static Brush Skin(Options o) {
        Brush b = o.Skin switch {
            "gradient" => new LinearGradientBrush(C(o.Color1), C(o.Color2), 90),
            "glass" => new LinearGradientBrush(new GradientStopCollection { new(C("#8C1A2130"), 0), new(C("#A605070B"), 1) }, 90),
            "frosted" => new LinearGradientBrush(new GradientStopCollection { new(C("#E6222A38"), 0), new(C("#EB10151F"), 1) }, 90),
            _ => new SolidColorBrush(Colors.Black) };
        b.Freeze(); return b;
    }
    public static TextBlock T(string s, double size = 13, Brush? c = null, bool bold = false) => new() { Text = s, FontSize = size, Foreground = c ?? Ink, FontFamily = Font, FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal, TextTrimming = TextTrimming.CharacterEllipsis, VerticalAlignment = VerticalAlignment.Center };
    public static TextBlock I(string glyph, double size = 16, Brush? c = null) => new() { Text = glyph, FontSize = size, Foreground = c ?? Ink, FontFamily = Icons, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
    /// A real button, so the keyboard and screen readers can use it.
    public static Button Btn(UIElement inside, Action act, string name, Thickness? pad = null, double round = 10, Brush? back = null) {
        var f = new FrameworkElementFactory(typeof(Border)); f.SetValue(Border.CornerRadiusProperty, new CornerRadius(round));
        f.SetBinding(Border.BackgroundProperty, new System.Windows.Data.Binding("Background") { RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent });
        f.SetBinding(Border.PaddingProperty, new System.Windows.Data.Binding("Padding") { RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent });
        var c = new FrameworkElementFactory(typeof(ContentPresenter)); c.SetBinding(FrameworkElement.HorizontalAlignmentProperty, new System.Windows.Data.Binding("HorizontalContentAlignment") { RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent }); c.SetValue(FrameworkElement.VerticalAlignmentProperty, VerticalAlignment.Center); f.AppendChild(c);
        var b = new Button { Content = inside, Padding = pad ?? new Thickness(8), Background = back ?? Clear, BorderThickness = default, Cursor = Cursors.Hand, ToolTip = name, Template = new ControlTemplate(typeof(Button)) { VisualTree = f }, FocusVisualStyle = Focus(round) };
        var rest = b.Background; b.MouseEnter += (_, _) => b.Background = Hover; b.MouseLeave += (_, _) => b.Background = rest; b.Click += (_, e) => { e.Handled = true; act(); };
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
    public static bool Motion => SystemParameters.ClientAreaAnimation;
    public static void To(FrameworkElement e, DependencyProperty p, double v, int ms = 320) {
        if (!Motion) { e.BeginAnimation(p, null); e.SetValue(p, v); return; }
        e.BeginAnimation(p, new DoubleAnimation(v, TimeSpan.FromMilliseconds(ms)) { EasingFunction = new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = .18 } });
    }
    public static DropShadowEffect Shadow => new() { BlurRadius = 26, ShadowDepth = 6, Opacity = .45, Direction = 270 };
}
