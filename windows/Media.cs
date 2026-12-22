using System.Diagnostics;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Windows.Media;
using Windows.Media.Control;
using Session = Windows.Media.Control.GlobalSystemMediaTransportControlsSession;
namespace Onset;

/// What is playing in any app that tells Windows about it, such as Spotify, browsers and Media Player.
sealed class Media(Dispatcher ui, Action<bool> changed) {
    public string Title = "", Artist = ""; public BitmapSource? Art; public Color? Color; public bool Playing, Active, CanSeek, Shuffle; public MediaPlaybackAutoRepeatMode Repeat;
    public TimeSpan Length; TimeSpan at; DateTimeOffset seen;
    GlobalSystemMediaTransportControlsSessionManager? manager; Session? now; int turn;
    public TimeSpan Position { get { var p = Playing ? at + (DateTimeOffset.Now - seen) : at; return p < TimeSpan.Zero ? TimeSpan.Zero : Length > TimeSpan.Zero && p > Length ? Length : p; } }

    public async Task Begin() {
        try { manager = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync(); } catch (Exception e) { Trace.WriteLine(e); return; }
        manager.CurrentSessionChanged += (_, _) => ui.BeginInvoke(Choose); Choose();
    }
    void Choose() {
        var s = manager?.GetCurrentSession();
        if (now != null) { now.MediaPropertiesChanged -= Song; now.PlaybackInfoChanged -= State; now.TimelinePropertiesChanged -= Line; }
        now = s;
        if (s != null) { s.MediaPropertiesChanged += Song; s.PlaybackInfoChanged += State; s.TimelinePropertiesChanged += Line; }
        _ = Load();
    }
    void Song(Session s, MediaPropertiesChangedEventArgs e) => ui.BeginInvoke(() => _ = Load());
    void State(Session s, PlaybackInfoChangedEventArgs e) => ui.BeginInvoke(() => { Read(); changed(false); });
    void Line(Session s, TimelinePropertiesChangedEventArgs e) => ui.BeginInvoke(() => { Read(); changed(false); });
    void Read() {
        try {
            var i = now?.GetPlaybackInfo(); var t = now?.GetTimelineProperties();
            Playing = i?.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing;
            Shuffle = i?.IsShuffleActive ?? false; Repeat = i?.AutoRepeatMode ?? MediaPlaybackAutoRepeatMode.None; CanSeek = i?.Controls.IsPlaybackPositionEnabled ?? false;
            if (t != null) { Length = t.EndTime - t.StartTime; at = t.Position - t.StartTime; seen = t.LastUpdatedTime.Year < 2000 ? DateTimeOffset.Now : t.LastUpdatedTime; }
        } catch (Exception e) { Trace.WriteLine(e); Playing = false; }
    }
    static Color? Pick(BitmapSource? s) {
        if (s == null) return null; var c = new FormatConvertedBitmap(new TransformedBitmap(s, new ScaleTransform(24.0 / s.PixelWidth, 24.0 / s.PixelHeight)), PixelFormats.Bgra32, null, 0);
        var b = new byte[c.PixelWidth * c.PixelHeight * 4]; c.CopyPixels(b, c.PixelWidth * 4, 0); return Tone.From(b) is { } t ? System.Windows.Media.Color.FromRgb(t.r, t.g, t.b) : null;
    }
    async Task Load() {
        var mine = ++turn; var s = now; string t = "", a = ""; BitmapSource? art = null;
        try {
            if (s != null && await s.TryGetMediaPropertiesAsync() is { } p) {
                t = p.Title ?? ""; a = string.IsNullOrEmpty(p.Artist) ? p.AlbumArtist ?? "" : p.Artist;
                if (p.Thumbnail != null) {
                    using var r = await p.Thumbnail.OpenReadAsync(); using var m = new MemoryStream(); await r.AsStreamForRead().CopyToAsync(m); m.Position = 0;
                    var b = new BitmapImage(); b.BeginInit(); b.CacheOption = BitmapCacheOption.OnLoad; b.DecodePixelWidth = 240; b.StreamSource = m; b.EndInit(); b.Freeze(); art = b;
                }
            }
        } catch (Exception e) { Trace.WriteLine(e); }
        if (mine != turn) return; // a newer song has already been asked for
        var fresh = t != Title && t != ""; Title = t; Artist = a; Art = art; Color = Pick(art); Active = s != null && t != ""; Read(); changed(fresh);
    }
    async void Do(Func<Session, Windows.Foundation.IAsyncOperation<bool>> f) { try { if (now != null) await f(now); } catch (Exception e) { Trace.WriteLine(e); } }
    public void PlayPause() => Do(s => s.TryTogglePlayPauseAsync());
    public void Next() => Do(s => s.TrySkipNextAsync());
    public void Previous() => Do(s => s.TrySkipPreviousAsync());
    public void ToggleShuffle() => Do(s => s.TryChangeShuffleActiveAsync(!Shuffle));
    public void NextRepeat() => Do(s => s.TryChangeAutoRepeatModeAsync(Repeat switch { MediaPlaybackAutoRepeatMode.None => MediaPlaybackAutoRepeatMode.List, MediaPlaybackAutoRepeatMode.List => MediaPlaybackAutoRepeatMode.Track, _ => MediaPlaybackAutoRepeatMode.None }));
    public void Seek(double part) { if (CanSeek) Do(s => s.TryChangePlaybackPositionAsync((s.GetTimelineProperties().StartTime + Length * part).Ticks)); }
    /// Sample music, for pictures of the app.
    public void Sample() { Title = "First Light"; Artist = "Sample Artist"; Active = Playing = true; Length = TimeSpan.FromSeconds(214); at = TimeSpan.FromSeconds(82); seen = DateTimeOffset.Now;
        var v = new DrawingVisual(); using (var d = v.RenderOpen()) { d.DrawRectangle(new LinearGradientBrush(System.Windows.Media.Color.FromRgb(0x3C, 0x37, 0x80), System.Windows.Media.Color.FromRgb(0xF5, 0x8C, 0x5A), 120), null, new(0, 0, 240, 240)); d.DrawEllipse(new SolidColorBrush(System.Windows.Media.Color.FromArgb(230, 245, 240, 238)), null, new(120, 96), 48, 48); }
        var b = new RenderTargetBitmap(240, 240, 96, 96, PixelFormats.Pbgra32); b.Render(v); b.Freeze(); Art = b; Color = Pick(b);
    }
}
