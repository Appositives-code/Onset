import AppKit
import CoreAudio
import SwiftUI

// MARK: Shelf

/// Holds links to files dropped on the notch. The files themselves stay where they are.
final class Shelf: ObservableObject {
    static let shared = Shelf()
    @Published private(set) var files: [URL] = []
    private let store: UserDefaults?
    init(store: UserDefaults? = .standard) {
        self.store = store
        files = (store?.stringArray(forKey: "shelf") ?? []).map { URL(fileURLWithPath: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }
    private func save() { store?.set(files.map(\.path), forKey: "shelf") }
    func add(_ u: [URL]) { for x in u where x.isFileURL && !files.contains(x) { files.append(x) }; save() }
    func remove(_ u: URL) { files.removeAll { $0 == u }; save() }
    func clear() { files = []; save() }
    /// Shows sample files without saving them.
    func preview(_ u: [URL]) { files = u }
    func airDrop() { NSSharingService(named: .sendViaAirDrop)?.perform(withItems: files) }
    func choose() {
        let p = NSOpenPanel(); p.allowsMultipleSelection = true; p.canChooseDirectories = true
        NSApp.activate(ignoringOtherApps: true); if p.runModal() == .OK { add(p.urls) }
    }
    func take(_ providers: [NSItemProvider]) -> Bool { Self.each(providers) { self.add([$0]) } }
    /// Hands over every dropped file, one at a time. Returns false when there were none.
    static func each(_ providers: [NSItemProvider], _ use: @escaping (URL) -> Void) -> Bool {
        var any = false
        for p in providers where p.canLoadObject(ofClass: URL.self) { any = true; _ = p.loadObject(ofClass: URL.self) { u, _ in if let u { DispatchQueue.main.async { use(u) } } } }
        return any
    }
    @Published private(set) var zipping = false
    /// Puts everything on the shelf into one zip in Downloads, and the zip on the shelf.
    func zip() {
        guard !zipping, !files.isEmpty else { return }; zipping = true; let l = files, d = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        DispatchQueue.global(qos: .userInitiated).async {
            let z = Self.pack(l, into: d)
            DispatchQueue.main.async { self.zipping = false; if let z { self.files.insert(z, at: 0); self.save() } else { Banner.shared.show("The files couldn't be zipped", symbol: "doc.zipper") } }
        }
    }
    static func pack(_ l: [URL], into d: URL) -> URL? {
        let fm = FileManager.default, one = l.count == 1, t = fm.temporaryDirectory.appendingPathComponent("onset-zip-" + UUID().uuidString), box = t.appendingPathComponent("Files"); defer { try? fm.removeItem(at: t) }
        guard let first = l.first, (try? fm.createDirectory(at: box, withIntermediateDirectories: true)) != nil else { return nil }
        // Copies on the same disk share their data, so gathering the files takes no extra space.
        for u in l { guard (try? fm.copyItem(at: u, to: FinderHelp.free(u.lastPathComponent, in: box))) != nil else { return nil } }
        let name = (one ? first.deletingPathExtension().lastPathComponent : "Files") + ".zip", made = t.appendingPathComponent(name), out = FinderHelp.free(name, in: d)
        guard run("/usr/bin/ditto", ["-ck", "--sequesterRsrc"] + (one ? ["--keepParent", box.appendingPathComponent(first.lastPathComponent).path] : [box.path]) + [made.path]).code == 0, (try? fm.moveItem(at: made, to: out)) != nil else { return nil }
        return out
    }
}

// MARK: Timer

final class Countdown: ObservableObject {
    static let shared = Countdown()
    @Published private(set) var end: Date?
    @Published private(set) var paused: Double?
    @Published private(set) var total = 0.0
    private var t: Timer?, wake: Any?
    /// A timer stands still while the Mac sleeps, so it is set again on waking.
    init() { wake = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.catchUp() } }
    deinit { if let w = wake { NSWorkspace.shared.notificationCenter.removeObserver(w) } }
    func catchUp() { guard let e = end else { return }; let s = e.timeIntervalSinceNow; if s <= 0 { finish() } else { run(s) } }
    var active: Bool { end != nil || paused != nil }
    var left: Double { paused ?? max(0, end?.timeIntervalSinceNow ?? 0) }
    var progress: Double { total > 0 ? 1 - left / total : 0 }
    static func clock(_ s: Double) -> String { let i = Int(s.rounded(.up)); return i >= 3600 ? String(format: "%d:%02d:%02d", i / 3600, i / 60 % 60, i % 60) : String(format: "%d:%02d", i / 60, i % 60) }
    // Focus rounds: stretches of work and rest that follow each other.
    @Published private(set) var stage: String?
    private var round: Int?
    func startRounds() { round = 0; stretch() }
    func skip() { guard let r = round else { return }; round = r + 1; stretch() }
    private func stretch() {
        let r = Tools.shared.tools.rounds, s = r.step(round ?? 0); guard s != .done else { cancel(); Activities.shared.present(.notice("checkmark.circle.fill", "Focus rounds", "All done", warn: false), for: 8); return }
        switch s { case .focus(let n): stage = "Focus, round \(n) of \(r.total)"; case .short: stage = "Short break"; default: stage = "Long break" }
        total = Double(max(1, r.minutes(s))) * 60; paused = nil; run(total)
    }
    func start(_ seconds: Double) { round = nil; stage = nil; total = seconds; paused = nil; run(seconds) }
    private func run(_ s: Double) {
        t?.invalidate(); end = Date().addingTimeInterval(s)
        t = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in self?.finish() }
    }
    func toggle() { if let p = paused { paused = nil; run(p) } else if end != nil { paused = left; end = nil; t?.invalidate() } }
    func add(_ s: Double) { guard active else { return }; let n = max(1, left + s); total = max(total + s, n); if paused != nil { paused = n } else { run(n) } }
    func cancel() { t?.invalidate(); end = nil; paused = nil; total = 0; round = nil; stage = nil }
    private func finish() {
        t?.invalidate()
        if let r = round { Chime.play("Glass"); round = r + 1; stretch(); if round != nil, let s = stage { Activities.shared.present(.notice("timer", s.components(separatedBy: ",")[0], "\(Int(total / 60)) min", warn: false), for: 6) }; return }
        let mins = Int((total / 60).rounded()), again = Tools.shared.tools.ringAgain; cancel(); Chime.play("Glass"); Haptic.tap(.levelChange); Away.post("Time's up", mins > 0 ? "Your \(mins) minute timer has finished." : "Your timer has finished."); Activities.shared.present(.timerDone(mins), for: again ? 60 : 8); if again { ring(24) } }
    /// Rings again until the message has gone, a new timer starts or the minute is over.
    private func ring(_ left: Int) {
        guard left > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in guard let self, !self.active, case .timerDone = Activities.shared.current else { return }; Chime.play("Glass"); self.ring(left - 1) }
    }
}

// MARK: Quick switches

final class Switches: ObservableObject {
    static let shared = Switches()
    @Published var dark = false
    @Published var micMuted = false
    private var savedMic: Float = 0.7
    func refresh() { dark = onset_dark_get(); micMuted = Self.micIsMuted() }
    func setDark(_ on: Bool) { onset_dark_set(on); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.refresh() } }
    func toggleMic() {
        let want = !Self.micIsMuted()
        if !want || setMic(want) { if !want { _ = setMic(false) }; refresh(); Activities.shared.present(.mic(muted: micMuted), for: 1.8) }
    }
    func screenshot() { NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"), configuration: .init()) }
    func displayOff() { DispatchQueue.global().async { run("/usr/bin/pmset", ["displaysleepnow"]) } }

    private static func input() -> AudioObjectID {
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0), d: AudioObjectID = 0, n = UInt32(4)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &d); return d
    }
    private static func addr(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress { AudioObjectPropertyAddress(mSelector: s, mScope: kAudioDevicePropertyScopeInput, mElement: 0) }
    private static let gain = AudioObjectPropertySelector(0x766D7663)
    static func micIsMuted() -> Bool {
        let d = input(); var m = addr(kAudioDevicePropertyMute), v: UInt32 = 0, n = UInt32(4)
        if AudioObjectHasProperty(d, &m), AudioObjectGetPropertyData(d, &m, 0, nil, &n, &v) == noErr, v != 0 { return true }
        var g = addr(gain), f: Float = 1; n = 4
        return AudioObjectHasProperty(d, &g) && AudioObjectGetPropertyData(d, &g, 0, nil, &n, &f) == noErr && f == 0
    }
    @discardableResult func setMic(_ mute: Bool) -> Bool {
        let d = Self.input(); var m = Self.addr(kAudioDevicePropertyMute), can: DarwinBoolean = false, ok = false
        if AudioObjectHasProperty(d, &m), AudioObjectIsPropertySettable(d, &m, &can) == noErr, can.boolValue { var v: UInt32 = mute ? 1 : 0; ok = AudioObjectSetPropertyData(d, &m, 0, nil, 4, &v) == noErr }
        var g = Self.addr(Self.gain), f: Float = 0, n = UInt32(4)
        guard AudioObjectHasProperty(d, &g), AudioObjectGetPropertyData(d, &g, 0, nil, &n, &f) == noErr else { return ok }
        if mute && !ok { if f > 0 { savedMic = f }; var z: Float = 0; return AudioObjectSetPropertyData(d, &g, 0, nil, 4, &z) == noErr }
        if !mute && f == 0 { var r = savedMic; return AudioObjectSetPropertyData(d, &g, 0, nil, 4, &r) == noErr }
        return ok || f > 0
    }
}
