using System.Diagnostics;
using System.Windows.Media;
using System.Windows.Media.Imaging;
namespace Onset;

/// Converts files on this PC. Pictures use Windows itself, and sound and video need FFmpeg, if the user has installed it.
static class Convert {
    static readonly string[] Pictures = ["png", "jpg", "jpeg", "bmp", "tif", "tiff", "gif", "heic", "webp", "ico", "jxr"];
    static readonly string[] Sounds = ["mp3", "wav", "flac", "m4a", "ogg", "wma", "aac"], Videos = ["mp4", "mov", "mkv", "avi", "webm", "wmv", "m4v"];
    static string Ext(string f) => Path.GetExtension(f).TrimStart('.').ToLowerInvariant();
    public static string? FFmpeg => (Environment.GetEnvironmentVariable("PATH") ?? "").Split(';').Where(d => d.Trim() != "" && Path.IsPathRooted(d.Trim('"', ' '))).Select(d => Path.Combine(d.Trim('"', ' '), "ffmpeg.exe")).FirstOrDefault(File.Exists);

    public static string[] Formats(string file) {
        var e = Ext(file); string[] all = Pictures.Contains(e) ? ["png", "jpg", "tiff", "bmp"] : FFmpeg == null ? [] : Sounds.Contains(e) ? ["mp3", "wav", "flac", "m4a"] : Videos.Contains(e) ? ["mp4", "webm", "gif", "mp3"] : [];
        return [.. all.Where(f => f != e && !(f == "jpg" && e == "jpeg") && !(f == "tiff" && e == "tif"))];
    }
    public static Task<string> Run(string file, string to, CancellationToken stop = default) => Task.Run(async () => {
        var dest = Text.Free(file, to, p => File.Exists(p) || Directory.Exists(p));
        try { if (Pictures.Contains(Ext(file))) Picture(file, dest, to); else await Movie(file, dest, to, stop); } catch { try { File.Delete(dest); } catch (IOException) { } throw; }
        return dest;
    }, stop);
    static void Picture(string file, string dest, string to) {
        BitmapSource s; BitmapMetadata? meta;
        using (var i = File.OpenRead(file)) { var f = BitmapDecoder.Create(i, BitmapCreateOptions.PreservePixelFormat, BitmapCacheOption.OnLoad).Frames[0]; s = f; meta = f.Metadata as BitmapMetadata; }
        s = Upright(s, meta);
        BitmapEncoder e = to switch { "png" => new PngBitmapEncoder(), "jpg" => new JpegBitmapEncoder { QualityLevel = 92 }, "tiff" => new TiffBitmapEncoder(), _ => new BmpBitmapEncoder() };
        if (to is "jpg" or "bmp") s = OnWhite(s);
        e.Frames.Add(BitmapFrame.Create(s)); using var o = new FileStream(dest, FileMode.CreateNew); e.Save(o);
    }
    /// Phone photos store their rotation separately, and it would be lost in formats that can't hold it.
    static BitmapSource Upright(BitmapSource s, BitmapMetadata? m) {
        ushort turn = 1; try { if (m?.GetQuery("System.Photo.Orientation") is ushort o) turn = o; } catch (Exception e) when (e is NotSupportedException or InvalidOperationException or ArgumentException) { }
        Transform? t = turn switch { 2 => new ScaleTransform(-1, 1), 3 => new RotateTransform(180), 4 => new ScaleTransform(1, -1), 5 => Both(90), 6 => new RotateTransform(90), 7 => Both(270), 8 => new RotateTransform(270), _ => null };
        return t == null ? s : new TransformedBitmap(s, t);
        static Transform Both(double a) => new TransformGroup { Children = { new ScaleTransform(-1, 1), new RotateTransform(a == 90 ? 270 : 90) } };
    }
    /// JPEG and BMP have no transparency, so clear areas become white and not black.
    static BitmapSource OnWhite(BitmapSource s) {
        var c = new FormatConvertedBitmap(s, PixelFormats.Bgra32, null, 0); int w = c.PixelWidth, h = c.PixelHeight, row = w * 4; var line = new byte[row];
        var o = new WriteableBitmap(w, h, s.DpiX, s.DpiY, PixelFormats.Bgr32, null);
        for (var y = 0; y < h; y++) {
            c.CopyPixels(new System.Windows.Int32Rect(0, y, w, 1), line, row, 0);
            for (var i = 0; i < row; i += 4) { int a = line[i + 3]; if (a == 255) continue; for (var k = 0; k < 3; k++) line[i + k] = (byte)((line[i + k] * a + 255 * (255 - a)) / 255); }
            o.WritePixels(new System.Windows.Int32Rect(0, y, w, 1), line, row, 0);
        }
        o.Freeze(); return o;
    }
    static async Task Movie(string file, string dest, string to, CancellationToken stop) {
        var i = new ProcessStartInfo(FFmpeg ?? throw new InvalidOperationException("Install FFmpeg to convert sound and video.")) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardError = true };
        string[] how = to switch { "mp3" => ["-vn", "-q:a", "2"], "gif" => ["-vf", "fps=12,scale='min(640,iw)':-2"], "mp4" => ["-pix_fmt", "yuv420p", "-movflags", "+faststart"], _ => [] };
        foreach (var a in (string[])["-nostdin", "-v", "error", "-n", "-i", file, .. how, dest]) i.ArgumentList.Add(a);
        using var p = Process.Start(i)!; var err = p.StandardError.ReadToEndAsync(CancellationToken.None);
        try { await p.WaitForExitAsync(stop); } catch (OperationCanceledException) { p.Kill(true); p.WaitForExit(2000); throw; }
        if (p.ExitCode != 0) throw new InvalidOperationException((await err).Trim().Split('\n').LastOrDefault() is { Length: > 0 } l ? l.Trim() : "FFmpeg couldn't convert this file.");
    }
}
