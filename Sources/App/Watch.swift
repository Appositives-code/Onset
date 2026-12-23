import AppKit
import ScreenCaptureKit
import SwiftUI

// MARK: Menu bar readings

/// One menu bar item with the readings you choose.
final class Readings: NSObject {
    static let shared = Readings()
    private var item: NSStatusItem?, timer: Timer?
    func refresh() {
        guard Tools.shared.has(.readouts), !Tools.shared.monitor.items.isEmpty else { timer?.invalidate(); timer = nil; if let i = item { NSStatusBar.system.removeStatusItem(i) }; item = nil; return }
        if item == nil { let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength); i.autosaveName = "OnsetReadings"; i.button?.target = self; i.button?.action = #selector(open); item = i; timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.draw() }; timer?.tolerance = 0.5 }
        draw()
    }
    @objc private func open() { MainWindow.shared.show(.activity) }
    /// A value from 0 to 1 for the bars, and the words.
    static func value(_ i: MonitorPrefs.Item) -> (Double, String) {
        let s = Stats.shared, b = Battery.shared; func pc(_ v: Double) -> (Double, String) { (v, "\(Int((v * 100).rounded()))%") }
        func speed(_ v: Double) -> (Double, String) { (min(1, v / 12_500_000), v >= 1e6 ? String(format: "%.1f MB", v / 1e6) : "\(Int(v / 1000)) KB") }
        switch i {
        case .cpu: return pc(s.cpu); case .gpu: return pc(s.gpu ?? 0); case .memory: return pc(s.memPressure)
        case .heat: return s.cpuTemp.map { ($0 / 105, Prefs.shared.temp($0, digits: 0)) } ?? (0, "n/a"); case .gpuHeat: return s.gpuTemp.map { ($0 / 105, Prefs.shared.temp($0, digits: 0)) } ?? (0, "n/a")
        case .netDown: return speed(s.netIn); case .netUp: return speed(s.netOut); case .disk: return pc(s.diskTotal > 0 ? 1 - Double(s.diskFree) / Double(s.diskTotal) : 0)
        case .battery: return b.present ? (Double(b.percent) / 100, "\(b.percent)%") : (0, "n/a"); case .watts: return s.watts.map { ($0 / 100, String(format: "%.0f W", $0)) } ?? (0, "n/a"); case .fan: return s.fans.first.map { ($0.rpm / 6000, "\(Int($0.rpm))") } ?? (0, "0")
        }
    }
    private func draw() {
        guard let b = item?.button else { return }; let m = Tools.shared.monitor, big = NSFont.monospacedDigitSystemFont(ofSize: m.labels ? 10.5 : 12, weight: .medium), small = NSFont.systemFont(ofSize: 7.5, weight: .semibold)
        let l = m.items.map { ($0.short, Self.value($0)) }, w = l.map { t, v -> CGFloat in m.bars ? 14 : max(26, (v.1 as NSString).size(withAttributes: [.font: big]).width, m.labels ? (t as NSString).size(withAttributes: [.font: small]).width : 0) }
        let i = NSImage(size: NSSize(width: w.reduce(0, +) + CGFloat(max(0, l.count - 1)) * 7, height: 22), flipped: false) { _ in
            var x: CGFloat = 0
            for (n, (t, v)) in l.enumerated() {
                func put(_ s: String, _ f: NSFont, _ y: CGFloat) { let z = (s as NSString).size(withAttributes: [.font: f]); (s as NSString).draw(at: NSPoint(x: x + (w[n] - z.width) / 2, y: y), withAttributes: [.font: f, .foregroundColor: NSColor.black]) }
                if m.bars { let r = NSRect(x: x + 3.5, y: m.labels ? 9 : 3, width: 7, height: m.labels ? 11 : 16); NSColor.black.withAlphaComponent(0.25).setFill(); NSBezierPath(roundedRect: r, xRadius: 2, yRadius: 2).fill(); NSColor.black.setFill(); NSBezierPath(roundedRect: NSRect(x: r.minX, y: r.minY, width: r.width, height: max(1.5, r.height * min(1, max(0, v.0)))), xRadius: 2, yRadius: 2).fill(); if m.labels { put(String(t.prefix(3)), NSFont.systemFont(ofSize: 6.5, weight: .bold), 0) } }
                else if m.labels { put(t, small, 11.5); put(v.1, big, 0) } else { put(v.1, big, 3.5) }
                x += w[n] + 7
            }
            return true }
        i.isTemplate = true; i.accessibilityDescription = zip(m.items, l).map { "\($0.title) \($1.1.1)" }.joined(separator: ", "); b.image = i
    }
}

/// Speaks up when something needs attention, once per problem.
final class Alerts {
    static let shared = Alerts()
    private var cpu = Alarm(), memory = Alarm(), disk = Alarm(), battery = Alarm(), heat = Alarm(), timer: Timer?
    func start() { guard timer == nil else { return }; timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.look() }; timer?.tolerance = 1 }
    func stop() { timer?.invalidate(); timer = nil }
    private func look() {
        let m = Tools.shared.monitor, s = Stats.shared, b = Battery.shared, t = ProcessInfo.processInfo.systemUptime, w = Double(m.wait); func tell(_ i: String, _ a: String, _ v: String) { Activities.shared.present(.notice(i, a, v, warn: true), for: 6) }
        if m.cpu > 0, cpu.check(s.cpu * 100, over: m.cpu, calm: 15, wait: w, now: t) { tell("cpu", "Busy CPU", "\(Int(s.cpu * 100))%") }
        if m.memory > 0, memory.check(s.memPressure * 100, over: m.memory, calm: 5, wait: w, now: t) { tell("memorychip", "Low memory", "\(Int(s.memPressure * 100))% used") }
        if m.heat > 0, let h = s.cpuTemp, heat.check(h, over: m.heat, calm: 8, wait: w, now: t) { tell("thermometer.high", "Hot CPU", Prefs.shared.temp(h, digits: 0)) }
        // These two warn when a value gets low, so they are measured the other way around.
        if m.disk > 0, s.diskTotal > 0, disk.check(-Double(s.diskFree) / 1e9, over: -m.disk, calm: 2, wait: 0, now: t) { tell("internaldrive", "Disk almost full", "\(bytes(s.diskFree)) left") }
        if m.battery > 0, b.present, battery.check(b.plugged ? -100 : -Double(b.percent), over: -m.battery, calm: 3, wait: 0, now: t) { tell("battery.25percent", "Low battery", "\(b.percent)% left") }
    }
}

// MARK: Lyrics

final class Lyrics: ObservableObject {
    static let shared = Lyrics()
    @Published private(set) var lines: [Lyric] = []
    @Published private(set) var now: Int?
    private var watch: Any?, timer: Timer?, key = "", saved: [String: [Lyric]] = [:]
    var line: String? { now.flatMap { lines.indices.contains($0) ? lines[$0].text : nil }.flatMap { $0.isEmpty ? nil : $0 } }
    func start() { guard timer == nil else { return }; timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in self?.tick() }; timer?.tolerance = 0.08 }
    func stop() { timer?.invalidate(); timer = nil; lines = []; now = nil; key = "" }
    private func tick() {
        let m = Media.shared; guard let t = m.track, !t.artist.isEmpty else { if !lines.isEmpty { lines = []; now = nil }; key = ""; return }
        let k = t.title + "\n" + t.artist; if k != key { key = k; lines = saved[k] ?? []; now = nil; if saved[k] == nil { find(t, m.duration, k) } }
        guard !lines.isEmpty else { return }; let i = Lyric.index(lines, at: m.position + 0.15); if i != now { withAnimation(.easeOut(duration: 0.25)) { now = i } }
    }
    /// LRCLIB is a free, open lyrics library. It is sent the title, artist, album and length, and nothing about you.
    private func find(_ t: Media.Track, _ length: Double, _ k: String) {
        guard Tools.shared.monitor.lyricsOnline, var c = URLComponents(string: "https://lrclib.net/api/get") else { return }
        c.queryItems = [.init(name: "track_name", value: t.title), .init(name: "artist_name", value: t.artist), .init(name: "album_name", value: t.album), .init(name: "duration", value: "\(Int(length.rounded()))")]; guard let u = c.url else { return }
        var r = URLRequest(url: u, timeoutInterval: 12); r.setValue("Onset (Mac app)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: r) { d, p, _ in
            let code = (p as? HTTPURLResponse)?.statusCode, s = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["syncedLyrics"] as? String ?? "", l = Lyric.parse(s)
            DispatchQueue.main.async { guard code == 200 || code == 404 else { DispatchQueue.main.asyncAfter(deadline: .now() + 20) { if self.key == k { self.key = "" } }; return } // no answer, so ask again soon
                if self.saved.count > 60 { self.saved = [:] }; self.saved[k] = l; if self.key == k { self.lines = l } }
        }.resume()
    }
}
struct LyricsView: View {
    @ObservedObject var l = Lyrics.shared
    var body: some View {
        if l.lines.isEmpty { Text("No timed lyrics for this song").font(.system(size: 11.5)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity, maxHeight: .infinity) }
        else { ScrollViewReader { r in ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: 7) { ForEach(Array(l.lines.enumerated()), id: \.offset) { i, x in
            Text(x.text.isEmpty ? "♪" : x.text).font(.system(size: 13, weight: i == l.now ? .bold : .medium)).foregroundStyle(i == l.now ? .white : .white.opacity(0.4)).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).onTapGesture { Media.shared.seek(x.at) }.id(i)
        } }.padding(.vertical, 40) }.onChange(of: l.now) { _, i in if let i { withAnimation(.easeOut(duration: 0.3)) { r.scrollTo(i, anchor: .center) } } }.onAppear { if let i = l.now { r.scrollTo(i, anchor: .center) } } } }
    }
}

// MARK: Downloads

/// Follows the unfinished files browsers leave in the Downloads folder.
final class Downloads: ObservableObject {
    static let shared = Downloads()
    struct Item: Identifiable, Equatable { let id: String, name: String; var got: Int64, total: Int64?; var share: Double? { total.flatMap { $0 > 0 ? min(1, Double(got) / Double($0)) : nil } } }
    @Published private(set) var list: [Item] = []
    private var timer: Timer?
    static var folder: URL { let p = Tools.shared.monitor.downloadFolder; return p.isEmpty ? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0] : URL(fileURLWithPath: p, isDirectory: true) }
    func start() { guard timer == nil else { return }; timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.look() }; timer?.tolerance = 0.4; look() }
    func stop() { timer?.invalidate(); timer = nil; list = [] }
    static let endings: Set<String> = ["crdownload", "download", "part", "opdownload"]
    static func scan(_ d: URL) -> [Item] {
        ((try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []).filter { endings.contains($0.pathExtension.lowercased()) }.compactMap { u in
            let name = u.deletingPathExtension().lastPathComponent, p = NSDictionary(contentsOf: u.appendingPathComponent("Info.plist"))
            // Safari keeps a small folder with the size already in it.
            if let p { let g = (p["DownloadEntryProgressBytesSoFar"] as? NSNumber)?.int64Value ?? 0, t = (p["DownloadEntryProgressTotalToLoad"] as? NSNumber)?.int64Value; return Item(id: u.path, name: name, got: g, total: t.flatMap { $0 > 0 ? $0 : nil }) }
            guard let m = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, Date().timeIntervalSince(m) < 120 else { return nil }; return Item(id: u.path, name: name.hasPrefix("Unconfirmed") ? "Download" : name, got: allocatedSize(u), total: nil)
        }.sorted { $0.name < $1.name }
    }
    private func look() {
        let d = Self.folder
        DispatchQueue.global(qos: .utility).async { let l = Self.scan(d)
            DispatchQueue.main.async { guard self.timer != nil else { return }
                for x in self.list where !l.contains(where: { $0.id == x.id }) { let u = d.appendingPathComponent(x.name); if FileManager.default.fileExists(atPath: u.path) || x.name == "Download" { Activities.shared.present(.notice("arrow.down.circle.fill", x.name, "Downloaded", warn: false), for: 4) } }
                if l != self.list { withAnimation(Theme.spring) { self.list = l } } } }
    }
}

// MARK: AI agents

/// Adds up what coding agents write in their own logs on this Mac. Nothing leaves it.
final class Agents: ObservableObject {
    static let shared = Agents()
    struct Bot: Identifiable, Equatable { let id: String, name: String, symbol: String; var input = 0, cached = 0, output = 0, working = false, folder = "", last = Date.distantPast, limit: Double?, resets: Date?; var total: Int { input + output } }
    @Published private(set) var bots: [Bot] = []
    private struct Src { let id: String, name: String, dir: String, ext: String, parse: (Data) -> AgentLine? }
    private static var sources: [Src] { let h = NSHomeDirectory(); return [Src(id: "claude", name: "Claude Code", dir: h + "/.claude/projects", ext: "jsonl", parse: AgentLine.claude), Src(id: "codex", name: "Codex", dir: h + "/.codex/sessions", ext: "jsonl", parse: AgentLine.codex), Src(id: "opencode", name: "OpenCode", dir: h + "/.local/share/opencode/storage/message", ext: "json", parse: AgentLine.openCode)] }
    private let q = DispatchQueue(label: "app.cove.agents", qos: .utility); private var timer: Timer?, state: [String: Bot] = [:], read: [String: UInt64] = [:], seen: [String: (Int, Int, Int)] = [:], day = Date.distantPast, warned = false
    func start() { guard timer == nil else { return }; timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in self?.look() }; timer?.tolerance = 1; look() }
    func stop() { timer?.invalidate(); timer = nil; bots = []; q.async { self.state = [:]; self.read = [:]; self.seen = [:] } }
    private func look() {
        let apps = NSWorkspace.shared.runningApplications, others = [("com.todesktop.230313mzl4w4u92", "Cursor"), ("com.github.CopilotForXcode", "Copilot for Xcode")].filter { b in apps.contains { $0.bundleIdentifier == b.0 } }
        q.async { self.scan(); let l = Self.sources.compactMap { self.state[$0.id] } + others.map { Bot(id: $0.0, name: $0.1, symbol: "app") }; DispatchQueue.main.async { if self.timer != nil { self.show(l) } } }
    }
    private func show(_ l: [Bot]) {
        let m = Tools.shared.monitor
        for b in l where !b.working { if bots.first(where: { $0.id == b.id })?.working == true, m.agentDone { Activities.shared.present(.notice("checkmark.circle.fill", b.name, "Finished", warn: false), for: 5) } }
        let sum = Double(l.reduce(0) { $0 + $1.total }) / 1e6; if m.agentLimit > 0 { if sum >= m.agentLimit, !warned { warned = true; Activities.shared.present(.notice("brain", "AI agents", "\(AgentLine.short(Int(sum * 1e6))) today", warn: true), for: 6) } else if sum < m.agentLimit { warned = false } }
        if l != bots { bots = l }
    }
    private func scan() {
        let fm = FileManager.default, today = Calendar.current.startOfDay(for: Date()); if day != today { day = today; state = [:]; read = [:]; seen = [:] }
        for s in Self.sources where fm.fileExists(atPath: s.dir) {
            var b = state[s.id] ?? Bot(id: s.id, name: s.name, symbol: "brain")
            guard let e = fm.enumerator(at: URL(fileURLWithPath: s.dir), includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]) else { continue }
            for case let u as URL in e where u.pathExtension == s.ext {
                guard let v = try? u.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]), let m = v.contentModificationDate, m >= today, let size = v.fileSize else { continue }
                var at = read[u.path] ?? 0; if s.ext == "json" { if at == UInt64(size) { continue }; at = 0 } else if UInt64(size) < at { at = 0 }
                guard UInt64(size) > at, let f = try? FileHandle(forReadingFrom: u) else { continue }; defer { try? f.close() }
                if s.ext == "json" { read[u.path] = UInt64(size); if let d = try? f.readToEnd(), let l = s.parse(d) { add(l, &b, today) }; continue }
                // Large logs are read a piece at a time, and a half-written last line waits for the next look.
                var rest = Data(); try? f.seek(toOffset: at)
                while let d = autoreleasepool(invoking: { try? f.read(upToCount: 1 << 20) }), !d.isEmpty {
                    rest.append(d); var from = rest.startIndex; while let n = rest[from...].firstIndex(of: 10) { if let l = s.parse(rest.subdata(in: from..<n)) { add(l, &b, today) }; at += UInt64(n - from) + 1; from = n + 1 }; rest = rest.subdata(in: from..<rest.endIndex)
                }
                read[u.path] = at
            }
            // Agents that stop without saying so count as finished after a while.
            if b.working, Date().timeIntervalSince(b.last) > 600 { b.working = false }; state[s.id] = b
        }
    }
    private func add(_ l: AgentLine, _ b: inout Bot, _ today: Date) {
        if l.at >= b.last { if l.at > .distantPast { b.last = l.at; if l.ended { b.working = false } else if Date().timeIntervalSince(l.at) < 600 { b.working = true } }; if !l.folder.isEmpty { b.folder = (l.folder as NSString).lastPathComponent }; if let p = l.limit { b.limit = p; b.resets = l.resets } }
        guard l.at >= today else { return }
        // The same answer can be logged several times as it grows.
        let old = l.id.isEmpty ? (0, 0, 0) : seen[b.id + l.id] ?? (0, 0, 0); b.input += max(0, l.input - old.0); b.cached += max(0, l.cached - old.1); b.output += max(0, l.output - old.2); if !l.id.isEmpty { seen[b.id + l.id] = (max(l.input, old.0), max(l.cached, old.1), max(l.output, old.2)) }
    }
}
struct AgentsView: View {
    @ObservedObject var a = Agents.shared
    var body: some View {
        if a.bots.isEmpty { VStack(spacing: 6) { Image(systemName: "brain").font(.system(size: 20)).foregroundStyle(Theme.accent); Text("No agents used on this Mac today").font(.system(size: 12)).foregroundStyle(Theme.dim) }.frame(maxWidth: .infinity, maxHeight: .infinity) }
        else { ScrollView(showsIndicators: false) { VStack(spacing: 7) { ForEach(a.bots) { b in
            HStack(spacing: 10) {
                Image(systemName: b.symbol).foregroundStyle(b.working ? Theme.accent : Theme.dim).frame(width: 20)
                VStack(alignment: .leading, spacing: 1) { Text(b.name).font(.system(size: 12.5, weight: .semibold)); Text(b.working ? "Working in \(b.folder.isEmpty ? "a project" : b.folder)" : b.total > 0 ? "Idle" : "Open").font(.system(size: 11)).foregroundStyle(Theme.dim).lineLimit(1) }; Spacer()
                if let l = b.limit { VStack(alignment: .trailing, spacing: 3) { Meter(value: l / 100, tint: l > 85 ? Theme.flare : Theme.accent).frame(width: 60); Text("\(Int(l))% of plan").font(.system(size: 10)).foregroundStyle(Theme.dim) } }
                if b.total > 0 { VStack(alignment: .trailing, spacing: 1) { Text(AgentLine.short(b.total)).font(.system(size: 14, weight: .semibold)); Text("tokens today").font(.system(size: 10)).foregroundStyle(Theme.dim) }.help("\(b.input) in, \(b.output) out, \(b.cached) more read from cache") }
            }.monospacedDigit().padding(.horizontal, 12).frame(height: 46).background(Theme.faint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        } } } }
    }
}

// MARK: Watching part of the screen

final class AreaWatch: ObservableObject {
    static let shared = AreaWatch()
    @Published private(set) var on = false
    private var timer: Timer?, first: [Double] = [], screen: NSScreen?, rect = CGRect.zero, busy = false
    func toggle() { on ? stop() : Capture.shared.begin(.watch) }
    func start(_ s: NSScreen, _ r: CGRect) {
        stop(); on = true; screen = s; rect = r; first = []; Banner.shared.show("Watching. You'll hear when it changes.", symbol: "eye")
        timer = Timer.scheduledTimer(withTimeInterval: max(1, Tools.shared.monitor.watchEvery), repeats: true) { [weak self] _ in self?.look() }; look()
    }
    func stop() { on = false; timer?.invalidate(); timer = nil; screen = nil }
    static func grid(_ i: CGImage) -> [Double] { let n = 32; var b = [UInt8](repeating: 0, count: n * n); guard let c = CGContext(data: &b, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return [] }; c.interpolationQuality = .high; c.draw(i, in: CGRect(x: 0, y: 0, width: n, height: n)); return b.map(Double.init) }
    /// The share of small squares that clearly changed.
    static func changed(_ a: [Double], _ b: [Double]) -> Double { guard a.count == b.count, !a.isEmpty else { return 0 }; return Double(zip(a, b).filter { abs($0 - $1) > 12 }.count) / Double(a.count) }
    private func look() {
        guard on, !busy, !Activities.shared.locked, let s = screen else { return }; busy = true
        Task { @MainActor in
            defer { busy = false }; guard let p = await Capture.picture(of: s, pointer: false), on else { return }; let k = CGFloat(p.width) / s.frame.width; guard let c = p.cropping(to: CGRect(x: rect.minX * k, y: rect.minY * k, width: rect.width * k, height: rect.height * k)) else { return }
            let g = Self.grid(c); if first.isEmpty { first = g } else if Self.changed(first, g) > 0.012 { stop(); NSSound(named: "Glass")?.play(); Activities.shared.present(.notice("eye.fill", "Screen area", "Changed", warn: false), for: 8) }
        }
    }
}

// MARK: Companion

/// A little sun that sits beside the notch, looks at the pointer and naps when you do.
final class Companion: ObservableObject {
    static let shared = Companion()
    enum Mood { case awake, music, busy, asleep, happy }
    @Published var look = CGSize.zero
    @Published var mood = Mood.awake
    private var panel: NSPanel?, timer: Timer?, watch: Any?
    func start() {
        guard panel == nil else { return }; let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 44, height: 34), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.isReleasedWhenClosed = false; p.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2); p.ignoresMouseEvents = true; p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]; p.contentView = NSHostingView(rootView: CompanionView()); panel = p; place(); p.orderFrontRegardless()
        watch = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.place() }
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }; timer?.tolerance = 0.05
    }
    func stop() { timer?.invalidate(); timer = nil; if let w = watch { NotificationCenter.default.removeObserver(w) }; watch = nil; panel?.orderOut(nil); panel = nil }
    private func place() { guard let s = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }; let bar = max(24, s.frame.maxY - s.visibleFrame.maxY); panel?.setFrameOrigin(NSPoint(x: s.frame.midX + 150, y: s.frame.maxY - bar - 30)) }
    private func tick() {
        guard let p = panel else { return }; let m = NSEvent.mouseLocation, dx = m.x - p.frame.midX, dy = p.frame.midY - m.y, d = max(1, hypot(dx, dy)), n = CGSize(width: dx / d * min(2.4, d / 40), height: dy / d * min(1.6, d / 40)); if abs(n.width - look.width) + abs(n.height - look.height) > 0.2 { look = n }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!), w: Mood = idle > 180 ? .asleep : Jobs.shared.active != nil || Stats.shared.cpu > 0.85 ? .busy : Media.shared.playing ? .music : d < 40 ? .happy : .awake; if w != mood { mood = w }
    }
}
struct CompanionView: View {
    @ObservedObject var c = Companion.shared
    @State private var beat = false
    private let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    var body: some View {
        let shut = c.mood == .asleep || c.mood == .happy
        ZStack {
            Circle().fill(LinearGradient(colors: [Theme.accent, RGB(hex: 0xffb36b).color], startPoint: .top, endPoint: .bottom)).frame(width: 25, height: 25).shadow(color: Theme.accent.opacity(0.6), radius: c.mood == .busy ? 7 : 3)
            HStack(spacing: 5) { ForEach(0..<2, id: \.self) { _ in Capsule().fill(.black).frame(width: 3.4, height: shut ? 1.2 : 5) } }.offset(x: c.mood == .asleep ? 0 : c.look.width, y: (c.mood == .asleep ? 1 : c.look.height) - 1.5)
            if c.mood == .asleep { Text("z").font(.system(size: 8, weight: .bold)).foregroundStyle(.white).offset(x: 15, y: -10) }
        }.scaleEffect(x: beat ? 1.05 : 1, y: beat ? 0.93 : 1, anchor: .bottom).offset(y: beat ? 1 : 0).frame(width: 44, height: 34).animation(.easeOut(duration: 0.2), value: c.look).animation(.easeInOut(duration: 0.25), value: c.mood)
            .onChange(of: c.mood, initial: true) { _, m in guard !still else { return }; withAnimation(m == .music ? .easeInOut(duration: 0.4).repeatForever(autoreverses: true) : m == .asleep ? .easeInOut(duration: 1.8).repeatForever(autoreverses: true) : .default) { beat = m == .music || m == .asleep } }.accessibilityHidden(true)
    }
}

/// Measures the connection with the tool built into macOS, which uses Apple's servers.
final class SpeedTest: ObservableObject {
    static let shared = SpeedTest()
    @Published var busy = false
    @Published var result: String?
    func start() {
        guard !busy else { return }; busy = true; result = nil
        DispatchQueue.global().async { let r = run("/usr/bin/networkQuality", ["-c"]), o = try? JSONSerialization.jsonObject(with: r.out) as? [String: Any], d = (o?["dl_throughput"] as? NSNumber)?.doubleValue, u = (o?["ul_throughput"] as? NSNumber)?.doubleValue
            DispatchQueue.main.async { self.busy = false; self.result = d.flatMap { d in u.map { String(format: "%.0f Mbps down, %.0f Mbps up", d / 1e6, $0 / 1e6) } } ?? "The test didn't finish. Check your connection." } }
    }
}

// MARK: Shortcuts and switches for everything above

extension Act {
    private static func k(_ c: Int, _ m: Int) -> Shortcut { Shortcut(code: UInt32(c), mods: UInt32(m)) }
    static let more: [Act] = [
        Act(id: "bar.open", title: "Open the command bar", feat: .commandBar, usual: k(11, ctlBit | optBit)) { CommandBar.shared.toggle() },
        Act(id: "ring.open", title: "Open the radial menu", feat: .radial, usual: k(15, ctlBit | optBit)) { RadialMenu.shared.toggle() },
        Act(id: "notes.open", title: "Show the scratchpad", feat: .scratchpad, usual: k(45, ctlBit | optBit)) { Scratchpad.shared.toggle() },
        Act(id: "color.pick", title: "Pick a color", feat: .colorPick, usual: k(35, ctlBit | optBit)) { ColorPick.start() },
        Act(id: "text.scan", title: "Copy text from the screen", feat: .textScan, usual: k(19, cmdBit | shiftBit)) { Capture.shared.begin(.text) },
        Act(id: "shot.area", title: "Capture an area or window", feat: .screenshot, usual: k(1, ctlBit | optBit)) { Capture.shared.begin(.shot) },
        Act(id: "shot.screen", title: "Capture the whole screen", feat: .screenshot, usual: nil) { Capture.shared.whole() },
        Act(id: "shot.long", title: "Capture a scrolling page", feat: .screenshot, usual: nil) { Capture.shared.begin(.long) },
        Act(id: "rec.toggle", title: "Start or stop recording", feat: .recorder, usual: k(18, ctlBit | optBit)) { Recorder.shared.toggle() },
        Act(id: "rec.pause", title: "Pause recording", feat: .recorder, usual: nil) { Recorder.shared.pause() },
        Act(id: "clean.start", title: "Lock the keyboard for cleaning", feat: .cleaning, usual: nil) { Cleaning.shared.start() },
        Act(id: "camera.open", title: "Show the camera", feat: .camera, usual: nil) { Mirror.shared.toggle() },
        Act(id: "quit.all", title: "Quit every app", feat: .quitApps, usual: nil) { Quitter.all() },
        Act(id: "quit.others", title: "Quit all but the front app", feat: .quitApps, usual: nil) { Quitter.all(butFront: true) },
        Act(id: "out.next", title: "Next speaker or headphones", feat: .outputKey, usual: k(31, ctlBit | optBit)) { SoundDesk.shared.nextOutput() },
        Act(id: "mic.toggle", title: "Mute or unmute the microphone", feat: .micKey, usual: k(46, ctlBit | optBit)) { MicMute.shared.toggle() },
        Act(id: "awake.toggle", title: "Keep awake on or off", feat: .awakeRules, usual: nil) { if Power.shared.awake { Awake.shared.stop() } else { Awake.shared.start(minutes: Tools.shared.energy.rules.minutes) } },
        Act(id: "area.watch", title: "Watch part of the screen", feat: .watchArea, usual: nil) { AreaWatch.shared.toggle() }]
    // Carbon's names for the modifier keys.
    private static let cmdBit = 256, shiftBit = 512, optBit = 2048, ctlBit = 4096
    static let moreLifecycle: [Feat: (Bool) -> Void] = [
        .mixer: { $0 ? Mixer.shared.start() : Mixer.shared.stop() }, .musicBlock: { MusicBlock.set($0) }, .micKey: { if !$0 { MicMute.shared.release() } },
        .displays: { $0 ? Displays.shared.start() : Displays.shared.stop() }, .extraBright: { $0 ? ExtraBright.shared.start() : ExtraBright.shared.stop() }, .bluetoothSleep: { $0 ? BluetoothSleep.shared.start() : BluetoothSleep.shared.stop() }, .awakeRules: { _ in Awake.shared.refresh() },
        .shelfNear: { $0 ? ShelfNear.shared.start() : ShelfNear.shared.stop() }, .diskImages: { $0 ? DiskImages.shared.start() : DiskImages.shared.stop() },
        .appUpdates: { $0 ? AppUpdates.shared.start() : AppUpdates.shared.stop() }, .autoClean: { $0 ? AutoClean.shared.start() : AutoClean.shared.stop() }, .trashWatch: { $0 ? TrashWatch.shared.start() : TrashWatch.shared.stop() },
        .readouts: { _ in Readings.shared.refresh() }, .alerts: { $0 ? Alerts.shared.start() : Alerts.shared.stop() }, .lyrics: { $0 ? Lyrics.shared.start() : Lyrics.shared.stop() }, .downloads: { $0 ? Downloads.shared.start() : Downloads.shared.stop() },
        .agents: { $0 ? Agents.shared.start() : Agents.shared.stop() }, .watchArea: { if !$0 { AreaWatch.shared.stop() } }, .companion: { $0 ? Companion.shared.start() : Companion.shared.stop() }]
    static func soundChanged() { SoundDesk.shared.refresh(); if Tools.shared.has(.mixer) { Mixer.shared.refresh() } }
    static func energyChanged() { Awake.shared.refresh(); if Tools.shared.has(.extraBright) { ExtraBright.shared.start() } }
    static func monitorChanged() { Readings.shared.refresh() }
}
