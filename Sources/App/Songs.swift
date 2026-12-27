import AppKit
import Combine
import CoreAudio
import SwiftUI
import UniformTypeIdentifiers

// MARK: Lyrics

final class Lyrics: ObservableObject {
    static let shared = Lyrics()
    @Published private(set) var lines: [Lyric] = []
    @Published private(set) var now: Int?
    /// The words came from a file of yours.
    @Published private(set) var own = false
    /// The words of a song that just began are still on their way.
    @Published private(set) var looking = false
    private var timer: Timer?, soon: DispatchSourceTimer?, watch: AnyCancellable?, key = "", saved: [String: [Lyric]] = [:]
    var line: String? { now.flatMap { lines.indices.contains($0) ? lines[$0].text : nil }.flatMap { $0.isEmpty ? nil : $0 } }
    /// Seconds the words are moved for this song. More means sooner.
    var shift: Double { Tools.shared.monitor.lyricShift[key] ?? 0 }
    /// Where the song is, as far as its words are concerned.
    var position: Double { Media.shared.position + 0.15 + shift }
    func start() { guard timer == nil else { return }; timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in self?.tick() }; timer?.tolerance = 0.08; watch = Media.shared.moved.receive(on: DispatchQueue.main).sink { [weak self] in self?.tick() } }
    func stop() { timer?.invalidate(); timer = nil; soon?.cancel(); soon = nil; watch = nil; looking = false; lines = []; now = nil; key = ""; own = false }
    func preview(_ l: [Lyric], _ i: Int?) { key = Media.shared.track.map { $0.title + "\n" + $0.artist } ?? ""; looking = false; lines = l; now = i; if timer != nil { tick() } }
    func nudge(_ by: Double) { guard !key.isEmpty else { return }; var m = Tools.shared.monitor.lyricShift; if m.count > 300 { m = [:] }; let v = ((m[key] ?? 0) + by) * 100; m[key] = v.rounded() == 0 ? nil : v.rounded() / 100; Tools.shared.monitor.lyricShift = m; objectWillChange.send(); Media.shared.moved.send() }
    /// Looks again, after a file was added.
    func again() { saved[key] = nil; key = "" }
    private func tick() {
        let m = Media.shared; guard let t = m.track, !t.title.isEmpty else { if !lines.isEmpty { lines = []; now = nil }; if looking { looking = false }; key = ""; return }
        let k = t.title + "\n" + t.artist
        if k != key {
            key = k; lines = []; now = nil; own = false; looking = true; let length = m.duration
            DispatchQueue.global(qos: .utility).async { let mine = LyricFiles.find(t); DispatchQueue.main.async {
                guard self.key == k else { return }
                if let mine { self.lines = mine; self.own = true } else if let l = self.saved[k] { self.lines = l } else if !t.artist.isEmpty, Tools.shared.monitor.lyricsOnline { self.find(t, length, k); return }; self.looking = false; self.tick()
            } }
        }
        soon?.cancel(); soon = nil; guard !lines.isEmpty else { return }; let at = position, i = Lyric.index(lines, at: at); if i != now { withAnimation(.easeOut(duration: 0.25)) { now = i } }
        // The next line comes at its own moment, not at the next look.
        let n = (i ?? -1) + 1; guard m.playing, lines.indices.contains(n), lines[n].at - at < 0.5 else { return }
        let s = DispatchSource.makeTimerSource(flags: .strict, queue: .main); s.schedule(deadline: .now() + max(0.001, lines[n].at - at + 0.002), leeway: .milliseconds(2)); s.setEventHandler { [weak self] in self?.tick() }; soon = s; s.resume()
    }
    /// LRCLIB is a free, open lyrics library. It is sent the title, artist, album and length, and nothing about you.
    private func find(_ t: Media.Track, _ length: Double, _ k: String) {
        guard Tools.shared.monitor.lyricsOnline, var c = URLComponents(string: "https://lrclib.net/api/get") else { return }
        c.queryItems = [.init(name: "track_name", value: t.title), .init(name: "artist_name", value: t.artist), .init(name: "album_name", value: t.album), .init(name: "duration", value: "\(Int(length.rounded()))")]; guard let u = c.url else { return }
        var r = URLRequest(url: u, timeoutInterval: 12); r.setValue("Onset (Mac app)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: r) { d, p, _ in
            let code = (p as? HTTPURLResponse)?.statusCode, s = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["syncedLyrics"] as? String ?? "", l = Lyric.parse(s)
            DispatchQueue.main.async { guard code == 200 || code == 404 else { if self.key == k { self.looking = false }; DispatchQueue.main.asyncAfter(deadline: .now() + 20) { if self.key == k { self.key = "" } }; return } // no answer, so ask again soon
                if self.saved.count > 60 { self.saved = [:] }; self.saved[k] = l; if self.key == k { self.lines = l; self.looking = false; self.tick() } }
        }.resume()
    }
}

/// Words you keep yourself: LRC or subtitle files, named after the song.
enum LyricFiles {
    static let kinds = ["lrc", "srt", "vtt"]
    static var folder: URL { let p = Tools.shared.monitor.lyricFolder; return p.isEmpty ? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Onset/Lyrics", isDirectory: true) : URL(fileURLWithPath: p, isDirectory: true) }
    /// Letters and numbers only, without the extra words shops add to a title.
    static func plain(_ s: String) -> String {
        var t = s.lowercased(); for cut in ["(feat", "[feat", "(with ", " - remaster", "(remaster", "[remaster", " - 20", " - 19"] { if let r = t.range(of: cut) { t = String(t[..<r.lowerBound]) } }
        return String(t.folding(options: .diacriticInsensitive, locale: nil).unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }
    /// The file that fits best: artist and title, then the title alone.
    static func pick(_ names: [String], title: String, artist: String) -> Int? {
        let t = plain(title), a = plain(artist); guard !t.isEmpty else { return nil }
        let l = names.map { n -> Int in let p = plain((n as NSString).deletingPathExtension); return !a.isEmpty && (p == a + t || p == t + a) ? 3 : !a.isEmpty && p.contains(a) && p.contains(t) ? 2 : p == t ? 1 : 0 }
        return l.enumerated().filter { $0.element > 0 }.max { $0.element < $1.element }?.offset
    }
    static func read(_ u: URL) -> [Lyric] {
        guard let d = try? Data(contentsOf: u), d.count < 2_000_000, let s = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .utf16) ?? String(data: d, encoding: .isoLatin1) else { return [] }
        return u.pathExtension.lowercased() == "lrc" ? Lyric.parse(s) : Cue.parse(s).map { Lyric(at: $0.start, text: $0.text.replacingOccurrences(of: "\n", with: " ")) }
    }
    static func find(_ t: Media.Track, in d: URL = folder) -> [Lyric]? {
        let l = ((try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: nil)) ?? []).filter { kinds.contains($0.pathExtension.lowercased()) }
        guard let i = pick(l.map(\.lastPathComponent), title: t.title, artist: t.artist) else { return nil }; let w = read(l[i]); return w.isEmpty ? nil : w
    }
    /// Copies files into the folder. One file, while a song plays, is named after that song.
    @discardableResult static func add(_ files: [URL], to d: URL = folder, song: Media.Track?) -> Int {
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); var n = 0
        for u in files where kinds.contains(u.pathExtension.lowercased()) && !read(u).isEmpty {
            var name = u.lastPathComponent
            if files.count == 1, let s = song, pick([name], title: s.title, artist: s.artist) == nil { name = [s.artist, s.title].filter { !$0.isEmpty }.joined(separator: " - ").replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") + "." + u.pathExtension.lowercased() }
            let to = d.appendingPathComponent(name); guard to.standardizedFileURL != u.standardizedFileURL else { n += 1; continue }
            if FileManager.default.fileExists(atPath: to.path) { try? FileManager.default.trashItem(at: to, resultingItemURL: nil) }
            if (try? FileManager.default.copyItem(at: u, to: to)) != nil { n += 1 }
        }
        return n
    }
    static func choose() {
        let p = NSOpenPanel(); p.allowsMultipleSelection = true; p.allowedContentTypes = kinds.compactMap { UTType(filenameExtension: $0) }; p.message = "Choose LRC, SRT or VTT files"
        NSApp.activate(ignoringOtherApps: true); if p.runModal() == .OK { take(p.urls) }
    }
    static func take(_ l: [URL]) { let n = add(l, song: Media.shared.track); if n > 0 { Lyrics.shared.again() }; Banner.shared.show(n == 0 ? "No timed words in that file" : n == 1 ? "Lyrics added" : "\(n) lyrics added", symbol: n == 0 ? "questionmark.circle" : "quote.bubble") }
}

/// A line whose words light up one after another as they are sung.
struct SungText: View {
    let l: Lyric, next: Double?, size: CGFloat
    @ObservedObject var m = Media.shared
    var body: some View {
        TimelineView(.periodic(from: .now, by: m.playing && !l.words.isEmpty ? 0.1 : 60)) { _ in
            // Without a time for each word the whole line lights up. A guess would be out of time.
            let n = l.words.isEmpty ? l.text.count : l.sung(Lyrics.shared.position, next: next), i = l.text.index(l.text.startIndex, offsetBy: n)
            (Text(l.text[..<i]).foregroundColor(Theme.ink) + Text(l.text[i...]).foregroundColor(Theme.ink.opacity(0.45))).font(.system(size: size, weight: .bold))
        }.accessibilityElement(children: .ignore).accessibilityLabel(l.text)
    }
}
/// The words being sung in a small space: as many as fit, then the next few, in step with the song.
struct SungBit: View {
    let room: CGFloat
    @ObservedObject var l = Lyrics.shared
    @ObservedObject var m = Media.shared
    /// The line in pieces that fit, always cut between words.
    static func bits(_ s: String, _ room: CGFloat, _ z: CGFloat = 11) -> [String] {
        var out: [String] = [], now = ""
        for w in s.split(separator: " ") { let t = now.isEmpty ? String(w) : now + " " + w; if !now.isEmpty, Island.width(t, z) > room { out.append(now); now = String(w) } else { now = t } }
        return now.isEmpty ? out : out + [now]
    }
    /// The piece that is being sung once this many letters of the line have been.
    static func piece(_ b: [String], _ sung: Int) -> Int { var n = 0; for (i, x) in b.enumerated() { n += x.count + 1; if sung < n { return i } }; return max(0, b.count - 1) }
    var body: some View {
        if let i = l.now, l.lines.indices.contains(i), !l.lines[i].text.isEmpty {
            let x = l.lines[i], b = Self.bits(x.text, room), next = l.lines.indices.contains(i + 1) ? l.lines[i + 1].at : nil
            TimelineView(.periodic(from: .now, by: m.playing && b.count > 1 ? 0.2 : 60)) { _ in
                let n = Self.piece(b, x.sung(l.position, next: next)), t = b.isEmpty ? "" : b[n]
                Text(t).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.white.opacity(0.9)).id("\(i)-\(n)").transition(.opacity).animation(.easeOut(duration: 0.18), value: n)
            }.frame(width: room).accessibilityElement(children: .ignore).accessibilityLabel(x.text)
        }
    }
}
struct LyricsView: View {
    @ObservedObject var l = Lyrics.shared
    @ObservedObject var t = Tools.shared
    var body: some View {
        if l.lines.isEmpty { Text("No timed lyrics for this song").font(.system(size: 11.5)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity, maxHeight: .infinity) }
        else { ScrollViewReader { r in ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: 7) { ForEach(Array(l.lines.enumerated()), id: \.offset) { i, x in
            Group {
                if i == l.now, t.monitor.lyricsFill, !x.text.isEmpty { SungText(l: x, next: l.lines.indices.contains(i + 1) ? l.lines[i + 1].at : nil, size: 13) }
                else { Text(x.text.isEmpty ? "♪" : x.text).font(.system(size: 13, weight: i == l.now ? .bold : .medium)).foregroundStyle(Theme.ink.opacity(i == l.now ? 1 : 0.4)) }
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).onTapGesture { Media.shared.seek(x.at - l.shift) }.id(i)
        } }.padding(.vertical, 40) }.onChange(of: l.now) { _, i in if let i { withAnimation(.easeOut(duration: 0.3)) { r.scrollTo(i, anchor: .center) } } }.onAppear { if let i = l.now { r.scrollTo(i, anchor: .center) } } }
            .contextMenu { Button("Words sooner") { l.nudge(0.1) }; Button("Words later") { l.nudge(-0.1) }; Divider(); Button("Use my own file…") { LyricFiles.choose() } } }
    }
}

// MARK: Up next

/// The songs that follow in Apple Music. Other players don't tell other apps what comes next.
final class UpNext: ObservableObject {
    static let shared = UpNext()
    struct Song: Identifiable, Equatable { let id: Int, title: String, artist: String }
    @Published private(set) var list: [Song] = []
    @Published private(set) var note: String?
    @Published private(set) var open = false
    private var asked = 0
    static func can(_ bundle: String?) -> Bool { bundle == "com.apple.Music" }
    func toggle() { withAnimation(Theme.spring) { open.toggle() }; if open { load() } else { asked += 1; list = []; note = nil } }
    func close() { if open { toggle() } }
    func preview(_ l: [Song]) { open = !l.isEmpty; list = l }
    private static let ask = """
    tell application id "com.apple.Music"
      set o to ((shuffle enabled) as text) & linefeed
      try
        set p to current playlist
        set i to index of current track
        set n to count of tracks of p
        set z to i + 12
        if z > n then set z to n
        repeat with k from (i + 1) to z
          set t to track k of p
          set o to o & k & tab & (name of t) & tab & (artist of t) & linefeed
        end repeat
      end try
      return o
    end tell
    """
    /// The first line says whether shuffle is on, and each one after it is a song.
    static func read(_ s: String) -> (shuffled: Bool, songs: [Song]) {
        let l = s.components(separatedBy: "\n")
        return (l.first == "true", l.dropFirst().compactMap { x in let p = x.components(separatedBy: "\t"); guard p.count >= 3, let i = Int(p[0]) else { return nil }; return Song(id: i, title: p[1], artist: p[2]) })
    }
    func load() {
        guard open, Self.can(Media.shared.track?.bundle), !Hush.on, NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == "com.apple.Music" }) else { return }
        asked += 1; let mine = asked
        DispatchQueue.global(qos: .userInitiated).async { let r = Onset.run("/usr/bin/osascript", ["-e", Self.ask]), s = Self.read(String(decoding: r.out, as: UTF8.self)), refused = r.err.contains("-1743")
            DispatchQueue.main.async { guard mine == self.asked else { return }; withAnimation(.easeOut(duration: 0.2)) { self.list = s.songs }
                self.note = refused ? "Allow Onset to control Music in System Settings, under Automation." : s.songs.isEmpty ? "Music only shares what's next when you play from a playlist." : s.shuffled ? "Shuffle is on, so Music may pick another order." : nil } }
    }
    func play(_ x: Song) { guard !Hush.on else { return }; DispatchQueue.global().async { Onset.run("/usr/bin/osascript", ["-e", "tell application id \"com.apple.Music\" to play track \(x.id) of current playlist"]) } }
}
struct UpNextView: View {
    @ObservedObject var u = UpNext.shared
    @ObservedObject var m = Media.shared
    var body: some View {
        ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: 2) {
            ForEach(u.list) { x in Button { u.play(x) } label: { HStack(spacing: 8) { Text(x.title).font(.system(size: 12.5, weight: .medium)); Text(x.artist).font(.system(size: 11.5)).foregroundStyle(Theme.dim); Spacer(minLength: 0) }.lineLimit(1).frame(height: 24).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Play \(x.title) by \(x.artist)") }
            if let n = u.note { Text(n).font(.system(size: 11.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 2) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3) }.onChange(of: m.track?.key) { _, _ in UpNext.can(m.track?.bundle) ? u.load() : u.close() }
    }
}

// MARK: Microphone level and scrolling

extension Audio {
    private static let main = AudioObjectPropertySelector(0x766D7663) // the level macOS shows for a whole device
    static func level(_ d: AudioObjectID, input: Bool) -> Double? { var a = addr(main, input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput), v: Float = 0, n = UInt32(4); return AudioObjectHasProperty(d, &a) && AudioObjectGetPropertyData(d, &a, 0, nil, &n, &v) == noErr ? Double(v) : nil }
    static func setLevel(_ d: AudioObjectID, _ v: Double, input: Bool) { var a = addr(main, input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput), x = Float(min(1, max(0, v))); _ = AudioObjectSetPropertyData(d, &a, 0, nil, 4, &x) }
}
/// How loud the microphone in use picks you up.
struct MicRow: View {
    @ObservedObject var mute = MicMute.shared
    var tight = false
    @State private var id: AudioObjectID = 0
    @State private var level: Double?
    @State private var name = ""
    var body: some View {
        Group { if let v = level {
            HStack(spacing: 10) {
                Button { mute.toggle() } label: { Image(systemName: mute.on ? "mic.slash.fill" : "mic.fill").font(.system(size: 13)).foregroundStyle(mute.on ? Theme.flare : Theme.accent).frame(width: 24, height: 24).contentShape(Rectangle()) }.buttonStyle(.plain).help(mute.on ? "Unmute" : "Mute").accessibilityLabel(mute.on ? "Unmute the microphone" : "Mute the microphone")
                if !tight { Text(name).font(.system(size: 12.5)).lineLimit(1).frame(width: 100, alignment: .leading) }
                VStack(alignment: .leading, spacing: 1) { if tight { Text(name).font(.system(size: 11.5, weight: .medium)).lineLimit(1) }; Slider(value: Binding(get: { v }, set: { level = $0; Audio.setLevel(id, $0, input: true) }), in: 0...1).controlSize(.small).disabled(mute.on).accessibilityLabel("Microphone level").nudged { level = min(1, max(0, v + $0)); Audio.setLevel(id, level!, input: true) } }
                Text("\(Int((v * 100).rounded()))%").font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
            }
        } }.onAppear { id = Audio.current(input: true); level = id == 0 ? nil : Audio.level(id, input: true); name = Audio.text(id, kAudioObjectPropertyName) ?? "Microphone" }
    }
}
/// Lets the scroll wheel move a slider while the pointer is on it, once that is turned on.
private struct Nudge: NSViewRepresentable {
    let step: (Double) -> Void
    final class Catcher: NSView {
        var step: (Double) -> Void = { _ in }
        override func hitTest(_ p: NSPoint) -> NSView? { NSApp.currentEvent?.type == .scrollWheel ? super.hitTest(p) : nil }
        override func scrollWheel(with e: NSEvent) { let d = Double(e.scrollingDeltaY); guard d != 0, e.momentumPhase == [] else { return }; step(d * (e.hasPreciseScrollingDeltas ? 0.004 : 0.03) * (e.isDirectionInvertedFromDevice ? -1 : 1)) }
    }
    func makeNSView(context: Context) -> Catcher { let v = Catcher(); v.step = step; return v }
    func updateNSView(_ v: Catcher, context: Context) { v.step = step }
}
extension View { @ViewBuilder func nudged(_ step: @escaping (Double) -> Void) -> some View { if Tools.shared.sound.scrollSliders { overlay { Nudge(step: step) } } else { self } } }
