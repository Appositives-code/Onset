using System.Globalization;
using System.Text;
using System.Text.Json;
namespace Onset;

/// Settings, kept in %APPDATA%\Onset\options.json.
public class Options {
    public string Skin { get; set; } = "black";          // black, gradient, glass, frosted
    public string Color1 { get; set; } = "#0E1B33";
    public string Color2 { get; set; } = "#05070B";
    public string Accent { get; set; } = "#5AA9FF";
    public string Hud { get; set; } = "bar";             // bar, slim, icon, number
    public double ClosedWidth { get; set; } = 200;
    public double ClosedHeight { get; set; } = 32;
    public double OpenWidth { get; set; } = 620;
    public double Corner { get; set; } = 26;
    public bool OpenOnHover { get; set; } = true;
    public bool Pill { get; set; }                        // floats below the edge instead of touching it
    public bool ShowMusic { get; set; } = true;
    public bool ClipHistory { get; set; } = true;
    public bool Launcher { get; set; } = true;
    public int LauncherColumns { get; set; } = 7;
    public int FocusMinutes { get; set; } = 25;
    public int BreakMinutes { get; set; } = 5;
    public List<string> Tabs { get; set; } = [];
    public List<string> HiddenTabs { get; set; } = [];

    public static readonly string[] AllTabs = ["now", "calendar", "shelf", "clipboard", "timer", "system", "tools"];
    static readonly string[] Skins = ["black", "gradient", "glass", "frosted"], Huds = ["bar", "slim", "icon", "number"];

    /// Puts every value back in range, so a damaged or older file can never break the island.
    public Options Clean() {
        static double In(double v, double a, double b, double d) => double.IsFinite(v) ? Math.Clamp(v, a, b) : d;
        static string Hex(string? s, string d) => s is { Length: 7 } && s[0] == '#' && s[1..].All(Uri.IsHexDigit) ? s : d;
        if (!Skins.Contains(Skin)) Skin = "black";
        if (!Huds.Contains(Hud)) Hud = "bar";
        Color1 = Hex(Color1, "#0E1B33"); Color2 = Hex(Color2, "#05070B"); Accent = Hex(Accent, "#5AA9FF");
        ClosedWidth = In(ClosedWidth, 120, 420, 200); ClosedHeight = In(ClosedHeight, 24, 48, 32);
        OpenWidth = In(OpenWidth, 520, 900, 620); Corner = In(Corner, 8, 40, 26);
        LauncherColumns = Math.Clamp(LauncherColumns, 4, 12);
        FocusMinutes = Math.Clamp(FocusMinutes, 1, 180); BreakMinutes = Math.Clamp(BreakMinutes, 1, 60);
        Tabs = [.. (Tabs ?? []).Where(AllTabs.Contains).Distinct(), .. AllTabs.Except(Tabs ?? [])];
        HiddenTabs = [.. (HiddenTabs ?? []).Where(AllTabs.Contains).Distinct()];
        if (HiddenTabs.Count == AllTabs.Length) HiddenTabs.Remove("now");
        return this;
    }
    public IEnumerable<string> Shown => Tabs.Where(t => !HiddenTabs.Contains(t));
    static readonly JsonSerializerOptions J = new() { WriteIndented = true };
    public string Write() => JsonSerializer.Serialize(this, J);
    public static Options Read(string? json) {
        try { return ((json == null ? null : JsonSerializer.Deserialize<Options>(json)) ?? new()).Clean(); } catch (JsonException) { return new Options().Clean(); }
    }
}

/// A countdown that can repeat as focus and break rounds. It works from clock times, so sleep doesn't make it drift.
public class Countdown {
    public enum Phase { Idle, Timer, Focus, Break }
    public Phase State { get; private set; }
    public TimeSpan Length { get; private set; }
    public int Rounds { get; private set; }
    DateTime end; TimeSpan? paused; TimeSpan focus, rest;
    public bool Running => State != Phase.Idle && paused == null;
    public bool Paused => paused != null;
    public TimeSpan Left(DateTime now) => State == Phase.Idle ? TimeSpan.Zero : paused ?? (end > now ? end - now : TimeSpan.Zero);
    public double Done(DateTime now) => Length > TimeSpan.Zero ? 1 - Left(now) / Length : 0;
    void Go(Phase p, TimeSpan t, DateTime now) { State = p; Length = t; end = now + t; paused = null; }
    public void Start(TimeSpan t, DateTime now) { Rounds = 0; Go(Phase.Timer, t, now); }
    public void StartFocus(TimeSpan f, TimeSpan b, DateTime now) { Rounds = 0; focus = f; rest = b; Go(Phase.Focus, f, now); }
    public void Toggle(DateTime now) { if (State == Phase.Idle) return; if (paused is { } p) { end = now + p; paused = null; } else paused = Left(now); }
    public void Stop() { State = Phase.Idle; paused = null; Rounds = 0; }
    /// Returns the phase that just ended, or null.
    public Phase? Tick(DateTime now) {
        if (!Running || Left(now) > TimeSpan.Zero) return null;
        var was = State;
        if (was == Phase.Focus) { Rounds++; Go(Phase.Break, rest, now); } else if (was == Phase.Break) Go(Phase.Focus, focus, now); else State = Phase.Idle;
        return was;
    }
}

/// Decides when a change in power is worth an alert. Low battery is said once, until the PC is charged again.
public class PowerWatch(bool plugged) {
    public enum News { None, Charging, Unplugged, Low }
    bool was = plugged, said;
    public News Next(bool plug, double? level) {
        var turned = plug != was; was = plug; if (plug || level > .25) said = false;
        if (level is not { } v) return News.None;
        if (!plug && v <= .2 && !said) { said = true; return News.Low; }
        return turned ? plug ? News.Charging : News.Unplugged : News.None;
    }
}

/// Recent copies, newest first. Copying the same thing again moves it up, and pinned items are never pushed out.
public class History<T>(int limit) where T : class {
    public record Item(string Key, T Value) { public bool Pinned; }
    public List<Item> Items { get; } = [];
    public void Add(string key, T value) {
        var old = Items.Find(i => i.Key == key); if (old != null) Items.Remove(old);
        Items.Insert(0, new Item(key, value) { Pinned = old?.Pinned ?? false });
        while (Items.Count > limit && Items.FindLast(i => !i.Pinned) is { } last && last != Items[0]) Items.Remove(last);
    }
    public void Clear() => Items.RemoveAll(i => !i.Pinned);
}

public static class Text {
    /// Lower case without accents, so "Éditeur" is found by "edi".
    public static string Fold(string s) {
        var b = new StringBuilder();
        foreach (var c in s.Normalize(NormalizationForm.FormD)) if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark) b.Append(char.ToLowerInvariant(c));
        return b.ToString().Normalize(NormalizationForm.FormC);
    }
    /// How well a name matches: 0 is no match, higher is better.
    public static int Score(string name, string query) {
        string n = Fold(name), q = Fold(query.Trim());
        if (q.Length == 0) return 1;
        if (n == q) return 5;
        if (n.StartsWith(q)) return 4;
        var words = n.Split([' ', '-', '.', '_'], StringSplitOptions.RemoveEmptyEntries);
        if (words.Any(w => w.StartsWith(q))) return 3;
        if (string.Concat(words.Select(w => w[0])).StartsWith(q)) return 2;
        return n.Contains(q) ? 1 : 0;
    }
    public static string Clock(TimeSpan t) { var s = (long)Math.Ceiling(Math.Max(0, t.TotalSeconds)); return s >= 3600 ? $"{s / 3600}:{s / 60 % 60:00}:{s % 60:00}" : $"{s / 60}:{s % 60:00}"; }
    public static string Size(double b) {
        string[] u = ["B", "KB", "MB", "GB", "TB"]; var i = 0;
        while (b >= 1000 && i < u.Length - 1) { b /= 1000; i++; }
        return (i == 0 || b >= 100 ? b.ToString("0", CultureInfo.InvariantCulture) : b.ToString("0.#", CultureInfo.InvariantCulture)) + " " + u[i];
    }
    /// A name beside the original that isn't taken, so nothing is ever replaced.
    public static string Free(string source, string ext, Func<string, bool> taken) {
        string dir = Path.GetDirectoryName(source) ?? "", name = Path.GetFileNameWithoutExtension(source), p = Path.Combine(dir, name + "." + ext);
        for (var i = 2; taken(p); i++) p = Path.Combine(dir, $"{name} {i}.{ext}");
        return p;
    }
    /// The 42 days shown for a month, starting on the user's first day of the week.
    public static DateTime[] Month(DateTime any, DayOfWeek first) {
        var d = new DateTime(any.Year, any.Month, 1); d = d.AddDays(-(((int)d.DayOfWeek - (int)first + 7) % 7));
        return [.. Enumerable.Range(0, 42).Select(i => d.AddDays(i))];
    }
}

/// Checks that need no screen.
public static class LogicTests {
    public static void Run(Action<string, bool> ok) {
        var t = new DateTime(2026, 12, 22, 9, 0, 0); var c = new Countdown();
        c.Start(TimeSpan.FromMinutes(5), t); ok("timer runs", c.Running && c.Left(t.AddMinutes(1)) == TimeSpan.FromMinutes(4));
        c.Toggle(t.AddMinutes(1)); ok("timer pauses", c.Paused && c.Left(t.AddHours(3)) == TimeSpan.FromMinutes(4));
        c.Toggle(t.AddHours(3)); ok("timer resumes", c.Tick(t.AddHours(3).AddMinutes(3)) == null && c.Tick(t.AddHours(3).AddMinutes(4)) == Countdown.Phase.Timer && c.State == Countdown.Phase.Idle);
        c.StartFocus(TimeSpan.FromMinutes(25), TimeSpan.FromMinutes(5), t);
        ok("focus turns into a break", c.Tick(t.AddMinutes(25)) == Countdown.Phase.Focus && c.State == Countdown.Phase.Break && c.Rounds == 1);
        ok("break turns into focus", c.Tick(t.AddMinutes(30)) == Countdown.Phase.Break && c.State == Countdown.Phase.Focus);
        c.Stop(); ok("timer stops", c.Tick(t.AddDays(1)) == null && c.Left(t) == TimeSpan.Zero && c.Done(t) == 1);

        var h = new History<string>(3); foreach (var k in new[] { "a", "b", "c" }) h.Add(k, k); h.Items[2].Pinned = true; h.Add("d", "d");
        ok("history keeps pins", string.Concat(h.Items.Select(i => i.Key)) == "dca"); h.Add("a", "a"); ok("history moves repeats up", h.Items[0].Key == "a" && h.Items[0].Pinned && h.Items.Count == 3);
        h.Clear(); ok("clearing keeps pins", h.Items.Count == 1);
        var p = new History<string>(1); p.Add("x", "x"); p.Items[0].Pinned = true; p.Add("y", "y"); ok("a full pinned history still takes a copy", p.Items[0].Key == "y");

        var w = new PowerWatch(true); ok("power alerts", w.Next(true, .5) == PowerWatch.News.None && w.Next(false, .5) == PowerWatch.News.Unplugged && w.Next(false, .2) == PowerWatch.News.Low && w.Next(false, .19) == PowerWatch.News.None && w.Next(true, .19) == PowerWatch.News.Charging && w.Next(false, .19) == PowerWatch.News.Low);
        ok("a PC without a battery stays quiet", new PowerWatch(true).Next(false, null) == PowerWatch.News.None);
        ok("search ignores accents", Text.Score("Éditeur de texte", "edi") == 4); ok("search finds initials", Text.Score("Visual Studio Code", "vsc") == 2);
        ok("search ranks", Text.Score("Word", "word") > Text.Score("WordPad", "word") && Text.Score("Paint", "zz") == 0);
        ok("clock", Text.Clock(TimeSpan.FromSeconds(59.2)) == "1:00" && Text.Clock(TimeSpan.FromSeconds(3661)) == "1:01:01" && Text.Clock(TimeSpan.FromSeconds(-4)) == "0:00");
        ok("sizes", Text.Size(999) == "999 B" && Text.Size(1500) == "1.5 KB" && Text.Size(2e12) == "2 TB");
        var src = Path.Combine("d", "a.png"); ok("free name", Text.Free(src, "jpg", _ => false) == Path.Combine("d", "a.jpg") && Text.Free(src, "png", x => x == src) == Path.Combine("d", "a 2.png"));
        var m = Text.Month(new DateTime(2026, 12, 22), DayOfWeek.Monday); ok("month grid", m[0] == new DateTime(2026, 11, 30) && m.Length == 42);

        var o = Options.Read("{\"Skin\":\"x\",\"ClosedWidth\":9999,\"Accent\":\"red\",\"Tabs\":[\"timer\",\"bad\",\"timer\"],\"HiddenTabs\":[\"now\",\"calendar\",\"shelf\",\"clipboard\",\"timer\",\"system\",\"tools\"]}");
        ok("bad settings are repaired", o.Skin == "black" && o.ClosedWidth == 420 && o.Accent == "#5AA9FF" && o.Tabs[0] == "timer" && o.Tabs.Count == 7 && o.Shown.Any());
        ok("null lists are repaired", Options.Read("{\"Tabs\":null,\"HiddenTabs\":null}").Tabs.Count == 7);
        ok("damaged settings are replaced", Options.Read("{oops").OpenWidth == 620); o.OpenWidth = 700; ok("settings survive saving", Options.Read(o.Write()).OpenWidth == 700);
    }
}
