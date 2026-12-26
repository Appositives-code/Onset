import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SwiftUI

/// Every optional tool. One that is off loads nothing and listens to nothing.
enum Feat: String, Codable, CaseIterable, Identifiable {
    case layouts, edgeSnap, dragWindows, switcher, dockPreview, dockClick, greenButton, quitOnClose, spaceOrder
    case reverseScroll, smoothScroll, linearScroll, fastScroll, sideScroll, zoomScroll, focusFollows, noAcceleration, sideButtons, buttonKeys, middleClick, clickFilter
    case keyFilter, superKey, snippets, quitGuard
    case clipHistory, clipClear, pastePlain, finderCut, finderRename, finderNew, cleanLinks, shelfNear, diskImages, links
    case mixer, outputKey, audioOrder, micKey, musicBlock, quietUnplug, earModes, airplay
    case awakeRules, displays, extraBright, bluetoothSleep, corners
    case assistant, commandBar, radial, scratchpad, colorPick, textScan, screenshot, recorder, cleaning, camera, quitApps, ports, brew, appUpdates, autoClean, trashWatch
    case readouts, alerts, lyrics, downloads, agents, watchArea, companion, weather, movingCovers
    var id: String { rawValue }
    enum Group: String, CaseIterable, Identifiable { case windows = "Windows and Dock", input = "Mouse and keyboard", clip = "Clipboard and files", sound = "Sound", energy = "Energy and displays", tools = "Everyday tools", monitor = "Notch and monitoring"; var id: String { rawValue } }
    enum Need: String { case accessibility = "Accessibility", screen = "Screen Recording", audio = "System audio", camera = "Camera", automation = "Automation" }
    private var info: (Group, String, String, String, [Need]) {
        switch self {
        case .layouts: return (.windows, "Window layouts", "rectangle.split.2x1", "Halves, thirds, quarters and sixths with a shortcut", [.accessibility])
        case .edgeSnap: return (.windows, "Edge snapping", "rectangle.lefthalf.inset.filled.arrow.left", "Drag a window to a screen edge to size it", [.accessibility])
        case .dragWindows: return (.windows, "Move and resize anywhere", "hand.draw", "Hold keys and drag anywhere in a window", [.accessibility])
        case .switcher: return (.windows, "App switcher", "rectangle.on.rectangle", "Every window with a live preview", [.accessibility, .screen])
        case .dockPreview: return (.windows, "Dock previews", "dock.rectangle", "Rest on a Dock icon to see its windows", [.accessibility, .screen])
        case .dockClick: return (.windows, "Dock clicks", "dock.arrow.down.rectangle", "Click an open app's icon to minimize, hide or cycle", [.accessibility])
        case .greenButton: return (.windows, "Green button fills the screen", "arrow.up.left.and.arrow.down.right", "No separate full screen space", [.accessibility])
        case .quitOnClose: return (.windows, "Quit on close", "xmark.rectangle", "Clicking the red button on an app's last window quits the app", [.accessibility])
        case .spaceOrder: return (.windows, "Fixed Space order", "rectangle.split.3x1", "Desktops stay in the order you set", [])
        case .reverseScroll: return (.input, "Reverse mouse scrolling", "arrow.up.arrow.down", "Leaves the trackpad as it is", [.accessibility])
        case .smoothScroll: return (.input, "Smooth scrolling", "wind", "A mouse wheel glides like a trackpad", [.accessibility])
        case .linearScroll: return (.input, "Steady scrolling", "equal", "Every click of the wheel moves the same distance", [.accessibility])
        case .fastScroll: return (.input, "Fast scroll key", "hare", "Hold a key to scroll faster", [.accessibility])
        case .sideScroll: return (.input, "Sideways scroll key", "arrow.left.and.right", "Hold a key to scroll sideways", [.accessibility])
        case .zoomScroll: return (.input, "Zoom scroll key", "plus.magnifyingglass", "Hold a key and scroll to zoom", [.accessibility])
        case .focusFollows: return (.input, "Focus follows pointer", "cursorarrow.rays", "The window under the pointer comes forward", [.accessibility])
        case .noAcceleration: return (.input, "No pointer acceleration", "cursorarrow.motionlines", "The pointer moves exactly as far as the mouse", [])
        case .sideButtons: return (.input, "Side buttons", "computermouse", "Back and forward in Finder, browsers and more", [.accessibility])
        case .buttonKeys: return (.input, "Mouse button shortcuts", "button.horizontal.top.press", "Extra buttons press keys or switch desktops", [.accessibility])
        case .middleClick: return (.input, "Middle click on the trackpad", "hand.tap", "Press or tap with three or four fingers", [.accessibility])
        case .clickFilter: return (.input, "Double click filter", "cursorarrow.click.2", "Ignores extra clicks from a worn button", [.accessibility])
        case .keyFilter: return (.input, "Repeated key filter", "keyboard.badge.ellipsis", "Ignores double letters from a worn key", [.accessibility])
        case .superKey: return (.input, "Super key", "capslock", "Caps Lock or a right-hand key becomes a shortcut key", [.accessibility])
        case .snippets: return (.input, "Text snippets", "text.badge.plus", "Short triggers turn into longer text", [.accessibility])
        case .quitGuard: return (.input, "Quit and close guard", "shield", "Stops an accidental Command-Q or Command-W", [.accessibility])
        case .clipHistory: return (.clip, "Clipboard window", "doc.on.clipboard", "Search text, pictures and files you copied", [.accessibility])
        case .clipClear: return (.clip, "Clear the clipboard", "timer", "Empties it after a delay, on sleep or on lock", [])
        case .pastePlain: return (.clip, "Paste as plain text", "textformat", "Drops fonts and colors", [.accessibility])
        case .finderCut: return (.clip, "Cut files in Finder", "scissors", "Command-X then Command-V moves them", [.accessibility])
        case .finderRename: return (.clip, "Rename with F2", "pencil", "In Finder", [.accessibility])
        case .finderNew: return (.clip, "New file in Finder", "doc.badge.plus", "Makes a file in the front folder", [.automation])
        case .cleanLinks: return (.clip, "Clean links", "link", "Copied links lose their tracking", [])
        case .shelfNear: return (.clip, "Shelf at the pointer", "tray.and.arrow.down", "Shake files while dragging to open it", [])
        case .diskImages: return (.clip, "Install disk images", "opticaldiscdrive", "Copies the app, ejects the image and tidies up", [])
        case .links: return (.clip, "Links that expire", "link.badge.plus", "Share a file by link for ten minutes, an hour or a week", [])
        case .mixer: return (.sound, "Volume mixer", "slider.vertical.3", "A volume, boost, tone and output for each app", [.audio])
        case .outputKey: return (.sound, "Output switcher", "hifispeaker.2", "Step through speakers with a shortcut", [])
        case .audioOrder: return (.sound, "Device priority", "list.number", "The best connected speaker and microphone win", [])
        case .micKey: return (.sound, "Microphone mute key", "mic.slash", "Mutes every microphone from anywhere", [])
        case .musicBlock: return (.sound, "Stop Music opening", "nosign", "When the play key has nothing to play", [.accessibility])
        case .quietUnplug: return (.sound, "Quiet when unplugged", "headphones", "Turns the volume down as headphones disconnect", [])
        case .earModes: return (.sound, "Listening modes", "airpodspro", "Noise cancelling and transparency from the notch", [])
        case .airplay: return (.sound, "AirPlay for one app", "airplayaudio", "One app plays on a speaker while the rest stays on the Mac", [.audio])
        case .awakeRules: return (.energy, "Keep awake rules", "cup.and.saucer", "On a timer, on power, or while an app is open", [])
        case .displays: return (.energy, "Display controls", "display.2", "Brightness and volume for every monitor, and an off switch for each", [])
        case .extraBright: return (.energy, "Extra brightness", "sun.max", "Beyond the normal maximum on XDR displays", [])
        case .bluetoothSleep: return (.energy, "Bluetooth off while asleep", "wave.3.right.circle", "Headphones are free to connect elsewhere", [])
        case .corners: return (.energy, "Rounded screen corners", "square.dashed", "Softens square corners on any display", [])
        case .assistant: return (.tools, "Assistant", "sparkles", "Press a key, say what you want, and it happens", [])
        case .commandBar: return (.tools, "Command bar", "command", "Apps, files, sums, units, emoji and menus in one field", [.accessibility])
        case .radial: return (.tools, "Radial menu", "circle.dashed", "Your favorites in a ring around the pointer", [])
        case .scratchpad: return (.tools, "Scratchpad", "note.text", "Notes that save themselves", [])
        case .colorPick: return (.tools, "Color picker", "eyedropper", "Copies any color on screen", [])
        case .textScan: return (.tools, "Copy text from screen", "text.viewfinder", "Also reads QR codes", [.screen])
        case .screenshot: return (.tools, "Screenshots", "camera.viewfinder", "Capture, mark up, hide details and add a background", [.screen])
        case .recorder: return (.tools, "Screen recording", "record.circle", "With system sound and microphone, as video or GIF", [.screen])
        case .cleaning: return (.tools, "Cleaning mode", "bubbles.and.sparkles", "Locks the keyboard while you wipe it", [.accessibility])
        case .camera: return (.tools, "Camera check", "web.camera", "See yourself before a call", [.camera])
        case .quitApps: return (.tools, "Quit apps", "power", "One, all, or all but the front one", [])
        case .ports: return (.tools, "Processes and ports", "network", "See what is running or listening, and stop it", [])
        case .brew: return (.tools, "Homebrew", "mug", "Search, install, update and remove packages", [])
        case .appUpdates: return (.tools, "App updates", "arrow.down.app", "Finds newer versions of your apps", [])
        case .autoClean: return (.tools, "Scheduled cleaning", "calendar.badge.clock", "Moves old caches and logs to the Trash for you", [])
        case .trashWatch: return (.tools, "Tidy after deleting apps", "trash", "Offers to remove what a deleted app left behind", [])
        case .readouts: return (.monitor, "Menu bar readings", "menubar.rectangle", "CPU, memory, heat, network and more", [])
        case .alerts: return (.monitor, "System alerts", "exclamationmark.bubble", "Heat, load, memory, disk space and battery", [])
        case .lyrics: return (.monitor, "Lyrics", "quote.bubble", "In time with the music, in the notch", [])
        case .downloads: return (.monitor, "Downloads in the notch", "arrow.down.circle", "Progress, and a notice when one finishes", [])
        case .agents: return (.monitor, "AI agents", "brain", "What your AI coding tools are using and doing", [])
        case .watchArea: return (.monitor, "Watch part of the screen", "eye", "Tells you when it changes", [.screen])
        case .weather: return (.monitor, "Weather", "cloud.sun", "The day ahead for a town you choose", [])
        case .movingCovers: return (.monitor, "Moving album covers", "square.stack.3d.forward.dottedline", "The cover comes alive in the notch and on the Lock Screen", [])
        case .companion: return (.monitor, "Companion", "face.smiling", "A small friend who lives beside the notch", [])
        }
    }
    var group: Group { info.0 }; var title: String { info.1 }; var symbol: String { info.2 }; var blurb: String { info.3 }; var needs: [Need] { info.4 }
    static let bundles: [(String, String, Set<Feat>)] = [
        ("Windows", "Layouts, snapping, the switcher and Dock previews", [.layouts, .edgeSnap, .switcher, .dockPreview, .dockClick]),
        ("Mouse", "Smooth, natural scrolling and useful side buttons", [.reverseScroll, .smoothScroll, .sideButtons, .noAcceleration]),
        ("Writing", "Snippets, clipboard, clean links and notes", [.snippets, .clipHistory, .pastePlain, .cleanLinks, .scratchpad, .commandBar]),
        ("Sound", "The mixer, output switching and microphone mute", [.mixer, .outputKey, .micKey, .quietUnplug]),
        ("Capture", "Screenshots, recording, text and colors", [.screenshot, .recorder, .textScan, .colorPick])]
}

// MARK: Options

enum HeldKey: String, Codable, CaseIterable, Identifiable {
    case control, option, shift, command
    var id: String { rawValue }
    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    var flag: CGEventFlags { switch self { case .control: return .maskControl; case .option: return .maskAlternate; case .shift: return .maskShift; case .command: return .maskCommand } }
}
struct MousePrefs: Codable, Equatable {
    var reverseX = false, reverseY = true
    var smoothStep = 60.0, smoothTime = 0.09
    var lines = 3
    var fastKey = HeldKey.option, fastTimes = 4.0
    var sideKey = HeldKey.shift, zoomKey = HeldKey.control, pinch = false
    var focusDelay = 0.25, focusRaise = true, focusSkip: [String] = []
    var buttons: [String: Shortcut] = [:], dragButton = 2, dragSpaces = false, dragFollows = true
    var tapToo = true, tapFingers = 3, clickWindow = 0.06
    var skip: [String] = []
}
struct KeyPrefs: Codable, Equatable {
    enum Source: String, Codable, CaseIterable, Identifiable { case capsLock, rightCommand, rightOption, rightControl, rightShift; var id: String { rawValue }
        var title: String { ["capsLock": "Caps Lock", "rightCommand": "Right Command", "rightOption": "Right Option", "rightControl": "Right Control", "rightShift": "Right Shift"][rawValue]! }
        /// Caps Lock is turned into F18 while the feature is on.
        var code: Int64 { switch self { case .capsLock: return 79; case .rightCommand: return 54; case .rightOption: return 61; case .rightControl: return 62; case .rightShift: return 60 } } }
    enum Solo: String, Codable, CaseIterable, Identifiable { case nothing, escape, capsLock, launcher, commandBar; var id: String { rawValue }; var title: String { ["nothing": "Nothing", "escape": "Escape", "capsLock": "Caps Lock", "launcher": "Open the launcher", "commandBar": "Open the command bar"][rawValue]! } }
    enum Guard: String, Codable, CaseIterable, Identifiable { case off, hold, twice, extra; var id: String { rawValue }; var title: String { ["off": "Off", "hold": "Hold the keys", "twice": "Press twice", "extra": "Add Option"][rawValue]! } }
    var bounce = 0.05
    var source = Source.capsLock, withShift = true, solo = Solo.escape, superSkip: [String] = []
    var quit = Guard.hold, close = Guard.off, holdTime = 0.7, twiceTime = 0.5, guardOnly: [String] = [], guardSkip: [String] = [], guardShow = true
    var snippets: [Snippet] = [], snippetSound = false
}
struct WindowPrefs: Codable, Equatable {
    enum DockAct: String, Codable, CaseIterable, Identifiable { case minimize, hide, cycle; var id: String { rawValue }; var title: String { ["minimize": "Minimize its windows", "hide": "Hide the app", "cycle": "Go to its next window"][rawValue]! } }
    var gap = 0.0, edge = 0.0, almost = 0.9, cycle = true, skip: [String] = []
    var zones: [String: Snap] = [:], zonesOff: [String] = [], unsnap = true
    var dragKeys: [HeldKey] = [.control, .command], dragRaise = true
    var takeTab = false, previews = true, preview = 200.0, thisSpace = false, thisScreen = false, minimized = true, hidden = true, fullscreen = true, oneEach = false, columns = 6, delay = 0.0, hoverPicks = true, switchSkip: [String] = [], hints = true
    var dockDelay = 0.35, dockSize = 190.0, dockThisSpace = false, dockQuit = false, dockSkip: [String] = [], dockAct = DockAct.minimize
    var greenSkip: [String] = [], quitOnly: [String] = [], quitSkip: [String] = ["com.apple.finder"]
    func action(_ z: SnapZone) -> Snap? { zonesOff.contains(z.rawValue) ? nil : zones[z.rawValue] ?? z.usual }
}
struct ClipPrefs: Codable, Equatable {
    var limit = 200, days = 30, keep = false, pictures = true, sensitive = true, skip: [String] = [], cards = false, icons = true
    var clearAfter = 0, clearSleep = false, clearLock = true
    var linkRemove: [String] = [], linkKeep: [String] = []
    var cutPictures = true, newName = "Untitled.txt", shake = true, shiftShelf = false, trashImage = true, userApps = false
    var share = Share()
    /// How links that expire are made. The storage's secret key isn't here: it stays in the keychain, and out of exported settings.
    struct Share: Codable, Equatable { var minutes = 60, uses = 0, far = false, server = "", bucket = "", region = "auto", user = "" }
}
struct SoundPrefs: Codable, Equatable {
    struct Mix: Codable, Equatable { var volume = 1.0, output = "", pinned = false, hidden = false; var tone: [Double]?; var toned: Bool { (tone ?? []).contains { $0 != 0 } }; var plain: Bool { volume == 1 && output.isEmpty && !toned } }
    var apps: [String: Mix] = [:], order: [String] = []
    var cycle: [String] = [], outputs: [String] = [], inputs: [String] = [], names: [String: String] = [:]
    var unplugLevel = 0.2, musicInstead = "", hideQuiet = true, scrollSliders = false
}
struct EnergyPrefs: Codable, Equatable {
    var rules = AwakeRules(), displaySleeps = false, pauseLocked = false, jiggle = false, jiggleMinutes = 4, lid = false
    var step = 16, names: [String: String] = [:], dimBelow = true, boost = 1.5, restoreBluetooth = true, corner = 12.0
    /// Really disconnects a display that is switched off, instead of only turning it black.
    var apart = false
}
struct ToolPrefs: Codable, Equatable {
    /// One place on the radial menu. A group holds more of them.
    struct Quick: Codable, Equatable, Identifiable { var id = UUID(); var name = "", target = ""; var symbol = "app"; var items: [Quick]?; var group: Bool { target == "group" } }
    var ring: [Quick] = [], ringHold = true, ringButton = 0
    var notes: [Note] = [Note()], noteSize = 14.0, noteStays = true
    struct Note: Codable, Equatable, Identifiable { var id = UUID(), text = "" }
    var color = ColorText.hex, oneLine = false, readQR = true
    var barAliases: [String: String] = [:], barOff: [String] = [], barUses: [String: Int] = [:]
    var shotFolder = "", shotName = "Screenshot {date} at {time}", shotNumber = 1, shotCopy = true, shotSave = true, shotEdit = false, shotShelf = false, shotPreview = 6.0, shotPointer = false, shotDelay = 0, shotHalf = false, shotMine = true, shotLast: [Double] = []
    var recFolder = "", recFPS = 30, recSound = true, recMic = false, recCount = 3, recEdit = true, recPointer = true
    var cleanDark = true, quitKeep: [String] = []
    var rounds = Rounds()
    var cleanEvery = 7, updateSkip: [String] = [], updateDays = 1, ringAgain = false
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
    var cpu = 90.0, memory = 92.0, disk = 10.0, battery = 15.0, heat = 95.0, wait = 30
    var lyricsOnline = true, lyricsFill = true, lyricFolder = "", lyricShift: [String: Double] = [:], agentAsk = true, downloadFolder = "", agentLimit = 0.0, agentDone = true, watchEvery = 5.0, coverOnline = false
    /// Minutes before an event that the island says so.
    var eventLead = 10
}

/// Which tools are on, their options and their shortcuts.
final class Tools: ObservableObject {
    static let shared = Tools()
    private let d: UserDefaults
    @Published private(set) var on: Set<Feat>
    @Published var mouse: MousePrefs { didSet { Saved.write(mouse, "t.mouse", d); if mouse != oldValue { changed([.input]) } } }
    @Published var keys: KeyPrefs { didSet { Saved.write(keys, "t.keys", d); if keys != oldValue { changed([.input]) } } }
    @Published var windows: WindowPrefs { didSet { Saved.write(windows, "t.windows", d); if windows != oldValue { changed([.input]) } } }
    @Published var clip: ClipPrefs { didSet { Saved.write(clip, "t.clip", d); if clip != oldValue { Clipboard.shared.refresh() } } }
    @Published var sound: SoundPrefs { didSet { Saved.write(sound, "t.sound", d); if sound != oldValue { changed([.sound]) } } }
    @Published var energy: EnergyPrefs { didSet { Saved.write(energy, "t.energy", d); if energy != oldValue { changed([.energy]) } } }
    @Published var tools: ToolPrefs { didSet { Saved.write(tools, "t.tools", d); if tools.ring != oldValue.ring { changed([.input]) } } }
    @Published var monitor: MonitorPrefs { didSet { Saved.write(monitor, "t.monitor", d); if monitor != oldValue { changed([.monitor]) } } }
    @Published var air: AirPrefs { didSet { Saved.write(air, "t.air", d) } }
    @Published var fall: FallPrefs { didSet { Saved.write(fall, "t.fall", d); if live, fall != oldValue { Skyfall.shared.later() } } }
    /// The moving wallpaper. It names files and pictures on this Mac, so it stays out of exported settings.
    @Published var wall: WallPrefs { didSet { Saved.write(wall, "t.wall", d); if live, wall != oldValue { LiveWall.shared.changed(from: oldValue) } } }
    /// Which AI answers. Its key isn't here: it stays in the keychain, and out of exported settings.
    @Published var mind: MindPrefs { didSet { Saved.write(mind, "t.mind", d) } }
    @Published var face: FacePrefs { didSet { Saved.write(face, "t.face", d); if live, face != oldValue { FaceApps.shared.refresh(); FaceLock.shared.refresh(); FaceFill.shared.refresh() } } }
    @Published var shortcuts: [String: Shortcut] { didSet { Saved.write(ShortcutBox(all: shortcuts), "t.shortcuts", d); bindKeys() } }
    @Published private(set) var taken: Set<String> = []
    struct ShortcutBox: Codable { var all: [String: Shortcut] }
    enum Area { case input, sound, energy, monitor }
    private var live = false
    init(_ store: UserDefaults = .standard) {
        d = store
        on = Set((d.stringArray(forKey: "t.on") ?? []).compactMap(Feat.init))
        mouse = Saved.read("t.mouse", MousePrefs(), d); keys = Saved.read("t.keys", KeyPrefs(), d); windows = Saved.read("t.windows", WindowPrefs(), d); clip = Saved.read("t.clip", ClipPrefs(), d)
        sound = Saved.read("t.sound", SoundPrefs(), d); energy = Saved.read("t.energy", EnergyPrefs(), d); tools = Saved.read("t.tools", ToolPrefs(), d); monitor = Saved.read("t.monitor", MonitorPrefs(), d); air = Saved.read("t.air", Saved.read("t.phone", AirPrefs(), d), d); face = Saved.read("t.face", FacePrefs(), d); fall = Saved.read("t.fall", FallPrefs(), d); mind = Saved.read("t.mind", MindPrefs(), d); wall = Saved.read("t.wall", WallPrefs(), d)
        shortcuts = Saved.read("t.shortcuts", ShortcutBox(all: [:]), d).all
    }
    func has(_ f: Feat) -> Bool { on.contains(f) }
    func set(_ f: Feat, _ v: Bool) {
        guard has(f) != v else { return }
        if v { on.insert(f); for a in Act.all where a.feat == f && shortcuts[a.id] == nil { if let s = a.usual, !shortcuts.values.contains(s), !Self.launcherKeys.contains(s) { shortcuts[a.id] = s } } } else { on.remove(f) }
        d.set(on.map(\.rawValue).sorted(), forKey: "t.on"); guard live else { return }
        if v, f.needs.contains(.accessibility), !AXIsProcessTrusted() { KeyTap.ask() }
        if v, !KeyTap.quiet, f.needs.contains(.screen), !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        bindKeys(); changed([.input, .sound, .energy, .monitor]); start(f, v)
    }
    func begin() {
        live = true
        // Version 2.0 gave the command bar the launcher's own keys, so it could never open.
        if let s = shortcuts["bar.open"], Self.launcherKeys.contains(s), let u = Act.all.first(where: { $0.id == "bar.open" })?.usual, !shortcuts.values.contains(u) { shortcuts["bar.open"] = u }
        bindKeys(); changed([.input, .sound, .energy, .monitor]); for f in on { start(f, true) }; Secrets.move(); FaceApps.shared.refresh(); FaceLock.shared.refresh(); FaceFill.shared.refresh(); AirCatch.shared.refresh()
    }
    /// The keys the launcher holds, which no tool can share.
    static var launcherKeys: [Shortcut] { let l = Prefs.shared.launch; return l.on ? [l.shortcut, l.modeShortcut].compactMap { $0 } : [] }
    /// Undoes everything that would outlive the app.
    func end() { guard live else { return }; live = false; Input.shared.stop(); for f in on { start(f, false) } }
    private func start(_ f: Feat, _ v: Bool) { Act.lifecycle[f]?(v) }
    private func changed(_ a: Set<Area>) {
        guard live else { return }
        DispatchQueue.main.async { if a.contains(.input) { Input.shared.refresh() }; if a.contains(.sound) { Act.soundChanged() }; if a.contains(.energy) { Act.energyChanged() }; if a.contains(.monitor) { Act.monitorChanged() } }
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
    struct File: Codable { var on: [String], mouse: MousePrefs, keys: KeyPrefs, windows: WindowPrefs, clip: ClipPrefs, sound: SoundPrefs, energy: EnergyPrefs, tools: ToolPrefs, monitor: MonitorPrefs, shortcuts: [String: Shortcut], look: NotchLook, bar: BarLook, windowSkin: Skin, launch: LaunchPrefs, convert: ConvertPrefs, lock: LockPrefs, air: AirPrefs, fall: FallPrefs, flags: [String: Bool]?, words: [String: String]?, muted: [String]? }
    func file() -> Data { let p = Prefs.shared, e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; return (try? e.encode(File(on: on.map(\.rawValue).sorted(), mouse: mouse, keys: keys, windows: windows, clip: clip, sound: sound, energy: energy, tools: tools, monitor: monitor, shortcuts: shortcuts, look: p.look, bar: p.bar, windowSkin: p.windowSkin, launch: p.launch, convert: p.convert, lock: p.lock, air: air, fall: fall, flags: p.flags, words: ["left": p.idleLeft.rawValue, "right": p.idleRight.rawValue, "player": p.mediaFrom], muted: p.mutedApps))) ?? Data() }
    func load(_ data: Data) -> Bool {
        guard let base = try? JSONDecoder().decode(File.self, from: file()), let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], o["on"] != nil, o["shortcuts"] != nil else { return false }
        let f = Saved.merge(data, base), p = Prefs.shared
        mouse = f.mouse; keys = f.keys; windows = f.windows; clip = f.clip; sound = f.sound; energy = f.energy; tools = f.tools; monitor = f.monitor; air = f.air; fall = f.fall; shortcuts = f.shortcuts
        p.look = f.look.gray; p.bar = f.bar.gray; p.windowSkin = f.windowSkin.warmed; p.launch = f.launch.gray; p.convert = f.convert; p.lock = f.lock
        if let l = f.flags { p.flags = l }; if let w = f.words { if let r = w["left"].flatMap(Readout.init), r != p.idleLeft { p.idleLeft = r }; if let r = w["right"].flatMap(Readout.init), r != p.idleRight { p.idleRight = r }; if let b = w["player"], b != p.mediaFrom { p.mediaFrom = b } }; if let m = f.muted, m != p.mutedApps { p.mutedApps = m }
        let want = Set(f.on.compactMap(Feat.init)); for x in Feat.allCases { set(x, want.contains(x)) }
        bindKeys() // the launcher may have just let go of keys a tool needs
        return true
    }
    /// Everything back to how Onset starts out. Notes and snippets are the user's own, so they stay.
    func reset() {
        let p = Prefs.shared, notes = tools.notes, snippets = keys.snippets; for f in on { set(f, false) }
        mouse = MousePrefs(); keys = { var k = KeyPrefs(); k.snippets = snippets; return k }(); windows = WindowPrefs(); clip = ClipPrefs(); sound = SoundPrefs(); energy = EnergyPrefs(); tools = { var t = ToolPrefs(); t.notes = notes; return t }(); monitor = MonitorPrefs(); air = AirPrefs(); fall = FallPrefs(); shortcuts = [:]
        p.look = NotchLook(); p.bar = BarLook(); p.windowSkin = Skin(.system); p.launch = LaunchPrefs(); p.convert = ConvertPrefs(); p.lock = LockPrefs(); p.flags = Prefs.usual; p.idleLeft = .nothing; p.idleRight = .nothing; p.mediaFrom = ""; p.mutedApps = []
    }
}

// MARK: Shortcuts

/// Global shortcuts for the whole app.
final class Hotkeys {
    static let shared = Hotkeys()
    private var refs: [String: (EventHotKeyRef, UInt32, Shortcut)] = [:], runs: [UInt32: () -> Void] = [:], next: UInt32 = 100, handler: EventHandlerRef?
    func release(_ name: String, unless s: Shortcut?) { if let t = taps[name], t.0 != s { taps[name] = nil; watch() }; if let r = refs[name], r.2 != s { UnregisterEventHotKey(r.0); runs[r.1] = nil; refs[name] = nil } }
    /// Returns false when another app holds the keys.
    @discardableResult func bind(_ name: String, _ s: Shortcut?, _ run: @escaping () -> Void) -> Bool {
        if let r = refs[name] { if r.2 == s { runs[r.1] = run; return true }; UnregisterEventHotKey(r.0); runs[r.1] = nil; refs[name] = nil }
        taps[name] = nil; if let s, s.tap { taps[name] = (s, run); watch(); return true }; watch()
        guard let s else { return true }
        if handler == nil {
            var t = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, e, _ in
                var id = EventHotKeyID(); GetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                let n = id.id; DispatchQueue.main.async { Hotkeys.shared.runs[n]?() }; return noErr }, 1, &t, nil, &handler)
        }
        next += 1; var r: EventHotKeyRef?
        guard RegisterEventHotKey(s.code, s.mods, EventHotKeyID(signature: OSType(0x4F4E5354), id: next), GetApplicationEventTarget(), 0, &r) == noErr, let r else { return false }
        refs[name] = (r, next, s); runs[next] = run; return true
    }
    /// Shortcuts made only of modifiers, such as Control and Command. macOS has no hot key for those, so Onset watches for them.
    private var taps: [String: (Shortcut, () -> Void)] = [:], monitors: [Any] = [], tap = ModTap(), trusted = false
    /// True while a shortcut is being recorded.
    var paused = false
    private func watch() {
        if taps.isEmpty { monitors.forEach(NSEvent.removeMonitor); monitors = []; return }; guard monitors.isEmpty else { return }
        trusted = AXIsProcessTrusted(); tap = ModTap()
        let see: (NSEvent) -> Void = { [weak self] e in
            guard let self else { return }; let m = self.tap.see(e.type == .flagsChanged ? Shortcut.carbon(e.modifierFlags) : nil, at: e.timestamp)
            if let m, !self.paused { self.taps.values.filter { $0.0.mods == m }.forEach { $0.1() } }
        }
        let what: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        monitors = [NSEvent.addGlobalMonitorForEvents(matching: what, handler: see), NSEvent.addLocalMonitorForEvents(matching: what) { see($0); return $0 }].compactMap { $0 }
    }
    /// A watcher made before Accessibility was allowed never hears anything, so start again when that changes.
    func recheck() { guard !taps.isEmpty, AXIsProcessTrusted() != trusted else { return }; monitors.forEach(NSEvent.removeMonitor); monitors = []; watch(); Launcher.shared.register() }
}

/// Notices modifiers pressed together and let go quickly, with no key or click in between, so ⌃⌘F never counts as ⌃⌘.
struct ModTap {
    private var most: UInt32 = 0, since = 0.0, spoiled = false
    /// Pass the modifiers now held, or nil for any other key, click or scroll. Returns the modifiers that were tapped.
    mutating func see(_ m: UInt32?, at t: Double) -> UInt32? {
        guard let m else { if most != 0 { spoiled = true }; return nil }
        if m == 0 { defer { most = 0; spoiled = false }; return !spoiled && most.nonzeroBitCount > 1 && t - since < 0.6 ? most : nil }
        if most == 0 { since = t }; most |= m; return nil
    }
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
        a += [Act(id: "pointer.display", title: "Move the pointer to the next display", feat: .layouts, usual: nil) { Layouts.shared.movePointer() },
              Act(id: "switch.windows", title: "Switch windows", feat: .switcher, usual: key(kVK_Tab, optionKey)) { Switcher.shared.step(1, all: true) },
              Act(id: "switch.app", title: "Switch windows of the front app", feat: .switcher, usual: key(kVK_ANSI_Grave, optionKey)) { Switcher.shared.step(1, all: false) },
              Act(id: "clip.open", title: "Open the clipboard window", feat: .clipHistory, usual: key(kVK_ANSI_V, cmdKey | shiftKey)) { ClipWindow.shared.toggle() },
              Act(id: "paste.plain", title: "Paste as plain text", feat: .pastePlain, usual: key(kVK_ANSI_V, cmdKey | optionKey | shiftKey)) { Clipboard.shared.pastePlain() },
              Act(id: "links.now", title: "Clean the copied link", feat: .cleanLinks, usual: nil) { Clipboard.shared.cleanNow() },
              Act(id: "snippets.open", title: "Choose a snippet", feat: .snippets, usual: nil) { SnippetPicker.shared.show() },
              Act(id: "finder.new", title: "New file in Finder", feat: .finderNew, usual: key(kVK_ANSI_N, cmdKey | optionKey)) { FinderHelp.newFile() },
              Act(id: "finder.kinds", title: "Choose a new file for Finder", feat: .finderNew, usual: nil) { Blank.choose() }]
        return a + more
    }()
    /// Work a feature does when it is turned on or off, for features that aren't only input.
    static let lifecycle: [Feat: (Bool) -> Void] = {
        var m: [Feat: (Bool) -> Void] = [
            .spaceOrder: { SpaceOrder.set($0) }, .noAcceleration: { Pointer.setAcceleration(off: $0) }, .superKey: { SuperKey.set($0) }, .middleClick: { $0 ? Touches.shared.start() : Touches.shared.stop() },
            .focusFollows: { $0 ? FocusFollow.shared.start() : FocusFollow.shared.stop() }, .quitOnClose: { $0 ? QuitOnClose.shared.start() : QuitOnClose.shared.stop() }, .dockPreview: { $0 ? DockPeek.shared.start() : DockPeek.shared.stop() },
            .edgeSnap: { $0 ? EdgeSnap.shared.start() : EdgeSnap.shared.stop() }, .clipHistory: { _ in Clipboard.shared.refresh() }, .cleanLinks: { _ in Clipboard.shared.refresh() }, .clipClear: { _ in Clipboard.shared.refresh() }]
        for (k, v) in moreLifecycle { m[k] = v }
        return m
    }()
}
