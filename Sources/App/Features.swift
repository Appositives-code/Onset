import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SwiftUI

/// Every optional tool. One that is off loads nothing and listens to nothing.
enum Feat: String, Codable, CaseIterable, Identifiable {
    case layouts, clipHistory, mixer, micKey, awakeRules, displays
    case assistant, commandBar, colorPick, textScan, screenshot, recorder, appUpdates
    case readouts, lyrics, downloads, weather, movingCovers
    var id: String { rawValue }
    enum Group: String, CaseIterable, Identifiable { case windows = "Windows", clip = "Clipboard", sound = "Sound", energy = "Energy and displays", tools = "Everyday tools", monitor = "Notch and monitoring"; var id: String { rawValue } }
    enum Need: String { case accessibility = "Accessibility", screen = "Screen Recording", audio = "System audio", automation = "Automation" }
    private var info: (Group, String, String, String, [Need]) {
        switch self {
        case .layouts: return (.windows, "Window layouts", "rectangle.split.2x1", "Halves, thirds, quarters and sixths with a shortcut", [.accessibility])
        case .clipHistory: return (.clip, "Clipboard window", "doc.on.clipboard", "Search text, pictures and files you copied", [.accessibility])
        case .mixer: return (.sound, "Volume mixer", "slider.vertical.3", "A volume, boost, tone and output for each app", [.audio])
        case .micKey: return (.sound, "Microphone mute key", "mic.slash", "Mutes every microphone from anywhere", [])
        case .awakeRules: return (.energy, "Keep awake rules", "cup.and.saucer", "On a timer, on power, or while an app is open", [])
        case .displays: return (.energy, "Display controls", "display.2", "Brightness and volume for every monitor, and an off switch for each", [])
        case .assistant: return (.tools, "Assistant", "sparkles", "Press a key, say what you want, and it happens", [])
        case .commandBar: return (.tools, "Command bar", "command", "Apps, files, sums, units, emoji and menus in one field", [.accessibility])
        case .colorPick: return (.tools, "Color picker", "eyedropper", "Copies any color on screen", [])
        case .textScan: return (.tools, "Copy text from screen", "text.viewfinder", "Also reads QR codes", [.screen])
        case .screenshot: return (.tools, "Screenshots", "camera.viewfinder", "Capture, mark up, hide details and add a background", [.screen])
        case .recorder: return (.tools, "Screen recording", "record.circle", "With system sound and microphone, as video or GIF", [.screen])
        case .appUpdates: return (.tools, "App updates", "arrow.down.app", "Finds newer versions of your apps", [])
        case .readouts: return (.monitor, "Menu bar readings", "menubar.rectangle", "CPU, memory, heat, network and more", [])
        case .lyrics: return (.monitor, "Lyrics", "quote.bubble", "In time with the music, on the Today page and the Lock Screen", [])
        case .downloads: return (.monitor, "Downloads", "arrow.down.circle", "Progress, and a notice when one finishes", [])
        case .weather: return (.monitor, "Weather", "cloud.sun", "The day ahead for a town you choose", [])
        case .movingCovers: return (.monitor, "Moving album covers", "square.stack.3d.forward.dottedline", "The cover comes alive on the Today page and the Lock Screen", [])
        }
    }
    var group: Group { info.0 }; var title: String { info.1 }; var symbol: String { info.2 }; var blurb: String { info.3 }; var needs: [Need] { info.4 }
    static let bundles: [(String, String, Set<Feat>)] = [
        ("Windows", "Halves, thirds and quarters with a shortcut", [.layouts]),
        ("Clipboard", "Everything you copied, and one field for the whole Mac", [.clipHistory, .commandBar]),
        ("Sound", "A volume for each app and microphone mute", [.mixer, .micKey]),
        ("Capture", "Screenshots, recording, text and colors", [.screenshot, .recorder, .textScan, .colorPick])]
}

// MARK: Options

struct WindowPrefs: Codable, Equatable {
    var gap = 0.0, edge = 0.0, almost = 0.9, cycle = true, skip: [String] = []
}
struct ClipPrefs: Codable, Equatable {
    var limit = 200, days = 30, keep = false, pictures = true, sensitive = true, skip: [String] = [], cards = false, icons = true
}
struct SoundPrefs: Codable, Equatable {
    struct Mix: Codable, Equatable { var volume = 1.0, output = "", pinned = false, hidden = false; var tone: [Double]?; var toned: Bool { (tone ?? []).contains { $0 != 0 } }; var plain: Bool { volume == 1 && output.isEmpty && !toned } }
    var apps: [String: Mix] = [:], order: [String] = []
    var names: [String: String] = [:]
    var hideQuiet = true, scrollSliders = false
}
struct EnergyPrefs: Codable, Equatable {
    var rules = AwakeRules(), displaySleeps = false, pauseLocked = false, lid = false
    var step = 16, names: [String: String] = [:], dimBelow = true
    /// Really disconnects a display that is switched off, instead of only turning it black.
    var apart = false
}
struct ToolPrefs: Codable, Equatable {
    var color = ColorText.hex, oneLine = false, readQR = true
    var barAliases: [String: String] = [:], barOff: [String] = [], barUses: [String: Int] = [:]
    var shotFolder = "", shotName = "Screenshot {date} at {time}", shotNumber = 1, shotCopy = true, shotSave = true, shotEdit = false, shotShelf = false, shotPreview = 6.0, shotPointer = false, shotDelay = 0, shotHalf = false, shotMine = true, shotLast: [Double] = []
    var recFolder = "", recFPS = 30, recSound = true, recMic = false, recCount = 3, recEdit = true, recPointer = true
    var rounds = Rounds()
    var updateSkip: [String] = [], updateDays = 1, ringAgain = false
    /// The timer's buttons in the island, in minutes.
    var timers = [1, 5, 10, 25, 50]
    var scriptCopy = false, chatDays = 30, takeMac = true, takeMic = false, recZoom = true
    var markText = "", markSpot = MarkSpot.bottomRight, markPale = 0.55
}
struct MonitorPrefs: Codable, Equatable {
    enum Item: String, Codable, CaseIterable, Identifiable { case cpu, gpu, memory, heat, gpuHeat, netDown, netUp, disk, battery, watts, fan; var id: String { rawValue }
        var title: String { ["cpu": "CPU", "gpu": "Graphics", "memory": "Memory", "heat": "CPU temperature", "gpuHeat": "Graphics temperature", "netDown": "Download", "netUp": "Upload", "disk": "Storage used", "battery": "Battery", "watts": "Power draw", "fan": "Fan speed"][rawValue]! }
        var short: String { ["cpu": "CPU", "gpu": "GPU", "memory": "MEM", "heat": "CPU", "gpuHeat": "GPU", "netDown": "↓", "netUp": "↑", "disk": "SSD", "battery": "BAT", "watts": "PWR", "fan": "FAN"][rawValue]! } }
    var items: [Item] = [.cpu, .memory], labels = true, bars = false, hideIcon = false
    var lyricsOnline = true, lyricsFill = true, lyricFolder = "", lyricShift: [String: Double] = [:], downloadFolder = "", coverOnline = false
    /// Minutes before an event that the island says so.
    var eventLead = 10
}

/// Which tools are on, their options and their shortcuts.
final class Tools: ObservableObject {
    static let shared = Tools()
    private let d: UserDefaults
    @Published private(set) var on: Set<Feat>
    @Published var windows: WindowPrefs { didSet { Saved.write(windows, "t.windows", d); } }
    @Published var clip: ClipPrefs { didSet { Saved.write(clip, "t.clip", d); if clip != oldValue { Clipboard.shared.refresh() } } }
    @Published var sound: SoundPrefs { didSet { Saved.write(sound, "t.sound", d); if sound != oldValue { changed([.sound]) } } }
    @Published var energy: EnergyPrefs { didSet { Saved.write(energy, "t.energy", d); if energy != oldValue { changed([.energy]) } } }
    @Published var tools: ToolPrefs { didSet { Saved.write(tools, "t.tools", d) } }
    @Published var monitor: MonitorPrefs { didSet { Saved.write(monitor, "t.monitor", d); if monitor != oldValue { changed([.monitor]) } } }
    @Published var air: AirPrefs { didSet { Saved.write(air, "t.air", d) } }
    @Published var fall: FallPrefs { didSet { Saved.write(fall, "t.fall", d); if live, fall != oldValue { Skyfall.shared.later() } } }
    /// The moving wallpaper. It names files and pictures on this Mac, so it stays out of exported settings.
    @Published var wall: WallPrefs { didSet { Saved.write(wall, "t.wall", d); if live, wall != oldValue { LiveWall.shared.changed(from: oldValue) } } }
    /// The words on the wallpaper.
    @Published var text: WallText { didSet { Saved.write(text, "t.text", d); if live, text != oldValue { WallWords.shared.refresh() } } }
    /// Which AI answers. Its key isn't here: it stays in the keychain, and out of exported settings.
    @Published var mind: MindPrefs { didSet { Saved.write(mind, "t.mind", d) } }
    @Published var shortcuts: [String: Shortcut] { didSet { Saved.write(ShortcutBox(all: shortcuts), "t.shortcuts", d); bindKeys() } }
    @Published private(set) var taken: Set<String> = []
    struct ShortcutBox: Codable { var all: [String: Shortcut] }
    enum Area { case sound, energy, monitor }
    private var live = false
    init(_ store: UserDefaults = .standard) {
        d = store
        on = Set((d.stringArray(forKey: "t.on") ?? []).compactMap(Feat.init))
        windows = Saved.read("t.windows", WindowPrefs(), d); clip = Saved.read("t.clip", ClipPrefs(), d)
        sound = Saved.read("t.sound", SoundPrefs(), d); energy = Saved.read("t.energy", EnergyPrefs(), d); tools = Saved.read("t.tools", ToolPrefs(), d); monitor = Saved.read("t.monitor", MonitorPrefs(), d); air = Saved.read("t.air", Saved.read("t.phone", AirPrefs(), d), d); fall = Saved.read("t.fall", FallPrefs(), d); mind = Saved.read("t.mind", MindPrefs(), d); wall = Saved.read("t.wall", WallPrefs(), d); text = Saved.read("t.text", WallText(), d)
        shortcuts = Saved.read("t.shortcuts", ShortcutBox(all: [:]), d).all
    }
    func has(_ f: Feat) -> Bool { on.contains(f) }
    func set(_ f: Feat, _ v: Bool) {
        guard has(f) != v else { return }
        if v { on.insert(f); for a in Act.all where a.feat == f && shortcuts[a.id] == nil { if let s = a.usual, !shortcuts.values.contains(s), !Self.launcherKeys.contains(s) { shortcuts[a.id] = s } } } else { on.remove(f) }
        d.set(on.map(\.rawValue).sorted(), forKey: "t.on"); guard live else { return }
        if v, f.needs.contains(.accessibility), !AXIsProcessTrusted() { KeyTap.ask() }
        if v, !KeyTap.quiet, f.needs.contains(.screen), !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        bindKeys(); changed([.sound, .energy, .monitor]); start(f, v)
    }
    func begin() {
        live = true; Leftovers.undo(d); Leftovers.keepWords(d); SpaceOrder.set(false); shortcuts = shortcuts.filter { !$0.value.bare }; let known = Set(Act.all.map(\.id)); if shortcuts.keys.contains(where: { !known.contains($0) }) { shortcuts = shortcuts.filter { known.contains($0.key) } }; d.set(on.map(\.rawValue).sorted(), forKey: "t.on")
        // Version 2.0 gave the command bar the launcher's own keys, so it could never open.
        if let s = shortcuts["bar.open"], Self.launcherKeys.contains(s), let u = Act.all.first(where: { $0.id == "bar.open" })?.usual, !shortcuts.values.contains(u) { shortcuts["bar.open"] = u }
        bindKeys(); changed([.sound, .energy, .monitor]); for f in on { start(f, true) }; Secrets.move(); AirCatch.shared.refresh()
    }
    /// The keys the launcher holds, which no tool can share.
    static var launcherKeys: [Shortcut] { let l = Prefs.shared.launch; return l.on ? [l.shortcut, l.modeShortcut].compactMap { $0 } : [] }
    /// Undoes everything that would outlive the app.
    func end() { guard live else { return }; live = false; for f in on { start(f, false) } }
    private func start(_ f: Feat, _ v: Bool) { Act.lifecycle[f]?(v) }
    private func changed(_ a: Set<Area>) {
        guard live else { return }
        DispatchQueue.main.async { if a.contains(.sound) { Act.soundChanged() }; if a.contains(.energy) { Act.energyChanged() }; if a.contains(.monitor) { Act.monitorChanged() } }
    }
    private func bindKeys() {
        guard live else { return }; var bad: Set<String> = []
        // Let go of every changed shortcut first, so two actions can trade keys.
        for a in Act.all { Hotkeys.shared.release(a.id, unless: has(a.feat) ? shortcuts[a.id] : nil) }
        for a in Act.all { let ok = Hotkeys.shared.bind(a.id, has(a.feat) ? shortcuts[a.id] : nil, a.run); if !ok { bad.insert(a.id) } }
        taken = bad
    }
    /// Shows tools as if they were on, for pictures. Nothing starts and nothing is saved.
    func pose(_ f: Set<Feat>) { on = f }
    /// Another action already using these keys.
    func clash(_ id: String) -> String? { guard let s = shortcuts[id] else { return nil }; if Self.launcherKeys.contains(s) { return "the launcher" }; return Act.all.first { $0.id != id && has($0.feat) && shortcuts[$0.id] == s }?.title }
    struct File: Codable { var on: [String], windows: WindowPrefs, clip: ClipPrefs, sound: SoundPrefs, energy: EnergyPrefs, tools: ToolPrefs, monitor: MonitorPrefs, shortcuts: [String: Shortcut], look: NotchLook, bar: BarLook, windowSkin: Skin, launch: LaunchPrefs, convert: ConvertPrefs, lock: LockPrefs, air: AirPrefs, fall: FallPrefs, flags: [String: Bool]?, words: [String: String]?, muted: [String]?, text: WallText? }
    func file() -> Data { let p = Prefs.shared, e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; return (try? e.encode(File(on: on.map(\.rawValue).sorted(), windows: windows, clip: clip, sound: sound, energy: energy, tools: tools, monitor: monitor, shortcuts: shortcuts, look: p.look, bar: p.bar, windowSkin: p.windowSkin, launch: p.launch, convert: p.convert, lock: p.lock, air: air, fall: fall, flags: p.flags, words: ["left": p.idleLeft.rawValue, "right": p.idleRight.rawValue, "player": p.mediaFrom], muted: p.mutedApps, text: text))) ?? Data() }
    func load(_ data: Data) -> Bool {
        guard let base = try? JSONDecoder().decode(File.self, from: file()), let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], o["on"] != nil, o["shortcuts"] != nil else { return false }
        let f = Saved.merge(data, base), p = Prefs.shared
        windows = f.windows; clip = f.clip; sound = f.sound; energy = f.energy; tools = f.tools; monitor = f.monitor; air = f.air; fall = f.fall; shortcuts = f.shortcuts; if let x = f.text { text = x }
        p.look = f.look.gray; p.bar = f.bar.gray; p.windowSkin = f.windowSkin.warmed; p.launch = f.launch.gray; p.convert = f.convert; p.lock = f.lock
        if let l = f.flags { p.flags = l }; if let w = f.words { if let r = w["left"].flatMap(Readout.init), r != p.idleLeft { p.idleLeft = r }; if let r = w["right"].flatMap(Readout.init), r != p.idleRight { p.idleRight = r }; if let b = w["player"], b != p.mediaFrom { p.mediaFrom = b } }; if let m = f.muted, m != p.mutedApps { p.mutedApps = m }
        let want = Set(f.on.compactMap(Feat.init)); for x in Feat.allCases { set(x, want.contains(x)) }
        bindKeys() // the launcher may have just let go of keys a tool needs
        return true
    }
    /// Everything back to how Onset starts out.
    func reset() {
        let p = Prefs.shared; for f in on { set(f, false) }
        windows = WindowPrefs(); clip = ClipPrefs(); sound = SoundPrefs(); energy = EnergyPrefs(); tools = ToolPrefs(); monitor = MonitorPrefs(); air = AirPrefs(); fall = FallPrefs(); shortcuts = [:]
        p.look = NotchLook(); p.bar = BarLook(); p.windowSkin = Skin(.system); p.launch = LaunchPrefs(); p.convert = ConvertPrefs(); p.lock = LockPrefs(); p.flags = Prefs.usual; p.idleLeft = .nothing; p.idleRight = .nothing; p.mediaFrom = ""; p.mutedApps = []
    }
}

// MARK: Shortcuts

/// Global shortcuts for the whole app.
final class Hotkeys {
    static let shared = Hotkeys()
    private var refs: [String: (EventHotKeyRef, UInt32, Shortcut)] = [:], runs: [UInt32: () -> Void] = [:], next: UInt32 = 100, handler: EventHandlerRef?
    func release(_ name: String, unless s: Shortcut?) { if let r = refs[name], r.2 != s { UnregisterEventHotKey(r.0); runs[r.1] = nil; refs[name] = nil } }
    /// Returns false when another app holds the keys.
    @discardableResult func bind(_ name: String, _ s: Shortcut?, _ run: @escaping () -> Void) -> Bool {
        if let r = refs[name] { if r.2 == s { runs[r.1] = run; return true }; UnregisterEventHotKey(r.0); runs[r.1] = nil; refs[name] = nil }
        guard let s, !s.bare else { return true }
        if handler == nil {
            var t = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, e, _ in
                var id = EventHotKeyID(); GetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                let n = id.id; DispatchQueue.main.async { if !Hotkeys.shared.paused { Hotkeys.shared.runs[n]?() } }; return noErr }, 1, &t, nil, &handler)
        }
        next += 1; var r: EventHotKeyRef?
        guard RegisterEventHotKey(s.code, s.mods, EventHotKeyID(signature: OSType(0x4F4E5354), id: next), GetApplicationEventTarget(), 0, &r) == noErr, let r else { return false }
        refs[name] = (r, next, s); runs[next] = run; return true
    }
    /// True while a shortcut is being recorded.
    var paused = false
}

/// Something a shortcut can do, and the feature it belongs to.
struct Act: Identifiable {
    let id: String, title: String, feat: Feat, usual: Shortcut?, run: () -> Void
    private static func key(_ c: Int, _ m: Int) -> Shortcut { Shortcut(code: UInt32(c), mods: UInt32(m)) }
    static let all: [Act] = {
        let co = controlKey | optionKey, cos = co | shiftKey
        let usual: [Snap: Shortcut] = [.left: key(kVK_LeftArrow, co), .right: key(kVK_RightArrow, co), .top: key(kVK_UpArrow, co), .bottom: key(kVK_DownArrow, co), .maximize: key(kVK_Return, co), .center: key(kVK_ANSI_C, co), .restore: key(kVK_Delete, co),
                                       .topLeft: key(kVK_ANSI_U, co), .topRight: key(kVK_ANSI_I, co), .bottomLeft: key(kVK_ANSI_J, co), .bottomRight: key(kVK_ANSI_K, co), .leftThird: key(kVK_ANSI_D, co), .centerThird: key(kVK_ANSI_F, co), .rightThird: key(kVK_ANSI_G, co),
                                       .leftTwoThirds: key(kVK_ANSI_E, co), .rightTwoThirds: key(kVK_ANSI_T, co), .nextDisplay: key(kVK_RightArrow, cos), .previousDisplay: key(kVK_LeftArrow, cos)]
        var a = Snap.allCases.map { s in Act(id: "snap." + s.rawValue, title: s.title, feat: .layouts, usual: usual[s]) { Layouts.shared.apply(s) } }
        a += [Act(id: "clip.open", title: "Open the clipboard window", feat: .clipHistory, usual: key(kVK_ANSI_V, cmdKey | shiftKey)) { ClipWindow.shared.toggle() }]
        return a + more
    }()
    /// Work a feature does when it is turned on or off, for features that aren't only input.
    static let lifecycle: [Feat: (Bool) -> Void] = {
        var m: [Feat: (Bool) -> Void] = [
            .clipHistory: { _ in Clipboard.shared.refresh() }]
        for (k, v) in moreLifecycle { m[k] = v }
        return m
    }()
}
