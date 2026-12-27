import AppKit
import SwiftUI

enum Theme {
    /// One color for dark surfaces and one for light ones. Views pick by their color scheme.
    static func pair(_ dark: NSColor, _ light: NSColor) -> Color { Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light }) }
    private static var kept: (RGB, Color)?
    static var accent: Color {
        let c = Prefs.shared.look.accent; if let k = kept, k.0 == c { return k.1 }
        let n = pair(c.ns, c.plain ? RGB(hex: 0x1c1c1c).ns : c.deep.ns); kept = (c, n); return n
    }
    /// What is written on something filled with the accent: black on white, white on a color.
    static var onAccent: Color { let c = Prefs.shared.look.accent; return pair(c.luminance > 0.6 ? .black : .white, .white) }
    /// Everything is black, white and gray, so a warning is told by its symbol, its words and how bright it is.
    static let ember = pair(NSColor(white: 0.82, alpha: 1), NSColor(white: 0.25, alpha: 1))
    static let flare = pair(.white, NSColor(white: 0.07, alpha: 1)), calm = pair(NSColor(white: 0.62, alpha: 1), NSColor(white: 0.45, alpha: 1))
    /// Text and icons, and what is written on a filled button.
    static let ink = pair(.white, NSColor(white: 0.07, alpha: 1)), paper = pair(.black, .white)
    static let dim = pair(NSColor(white: 1, alpha: 0.55), NSColor(white: 0, alpha: 0.58))
    static let faint = pair(NSColor(white: 1, alpha: 0.10), NSColor(white: 0, alpha: 0.065))
    /// A cover's color, made deep enough to read on a light surface.
    static func tone(_ c: Color) -> Color { pair(NSColor(c), RGB(c).deep.ns) }
    static var spring: Animation { let l = Prefs.shared.look; return .spring(response: l.speed, dampingFraction: 1 - l.bounce) }
    /// The notch closing: quicker than it opens, and without a bounce.
    static var away: Animation { .spring(response: min(0.24, Prefs.shared.look.speed), dampingFraction: 1) }
    static func heat(_ c: Double) -> Color { c >= 90 ? flare : c >= 75 ? ember : calm }
}

enum Readout: String, CaseIterable, Identifiable {
    case nothing, battery, temperature, cpu, memory, unread, clock
    var id: String { rawValue }
    var title: String { ["nothing": "Nothing", "battery": "Battery", "temperature": "CPU temperature", "cpu": "CPU use", "memory": "Memory use", "unread": "Unread count", "clock": "Time"][rawValue]! }
}

final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let d = UserDefaults.standard
    @Published var openOnHover: Bool { didSet { d.set(openOnHover, forKey: "openOnHover") } }
    @Published var replaceHUD: Bool { didSet { d.set(replaceHUD, forKey: "replaceHUD") } }
    @Published var showMedia: Bool { didSet { d.set(showMedia, forKey: "showMedia") } }
    @Published var idleLeft: Readout { didSet { d.set(idleLeft.rawValue, forKey: "idleLeft") } }
    @Published var idleRight: Readout { didSet { d.set(idleRight.rawValue, forKey: "idleRight") } }
    @Published var showMessages: Bool { didSet { d.set(showMessages, forKey: "showMessages") } }
    /// Moves macOS's own banner away when the notch shows the message.
    @Published var hideBanners: Bool { didSet { d.set(hideBanners, forKey: "hideBanners") } }
    /// The same for the ones that wait at the top right until somebody answers.
    @Published var hideAlerts: Bool { didSet { d.set(hideAlerts, forKey: "hideAlerts") } }
    @Published var messagePreviews: Bool { didSet { d.set(messagePreviews, forKey: "messagePreviews") } }
    @Published var mutedApps: [String] { didSet { d.set(mutedApps, forKey: "mutedApps") } }
    @Published var clipboardOn: Bool { didSet { d.set(clipboardOn, forKey: "clipboardOn"); Clipboard.shared.refresh() } }
    @Published var autoCheck: Bool { didSet { d.set(autoCheck, forKey: "autoCheck") } }
    @Published var unplugReminder: Bool { didSet { d.set(unplugReminder, forKey: "unplugReminder") } }
    @Published var showDevices: Bool { didSet { d.set(showDevices, forKey: "showDevices"); if showDevices != oldValue { Battery.shared.loadDevices() } } }
    @Published var deviceBattery: Bool { didSet { d.set(deviceBattery, forKey: "deviceBattery") } }
    @Published var showPower: Bool { didSet { d.set(showPower, forKey: "showPower") } }
    @Published var showFocus: Bool { didSet { d.set(showFocus, forKey: "showFocus") } }
    @Published var showCalendar: Bool { didSet { d.set(showCalendar, forKey: "showCalendar") } }
    @Published var heatAlerts: Bool { didSet { d.set(heatAlerts, forKey: "heatAlerts") } }
    @Published var lockScreen: Bool { didSet { d.set(lockScreen, forKey: "lockScreen") } }
    @Published var allDisplays: Bool { didSet { d.set(allDisplays, forKey: "allDisplays"); NotchManager.shared.rebuild() } }
    @Published var hideFullscreen: Bool { didSet { d.set(hideFullscreen, forKey: "hideFullscreen"); NotchManager.shared.rebuild() } }
    @Published var hideWhenIdle: Bool { didSet { d.set(hideWhenIdle, forKey: "hideWhenIdle") } }
    @Published var fahrenheit: Bool { didSet { d.set(fahrenheit, forKey: "fahrenheit") } }
    /// Use macOS notifications while the island can't be seen.
    @Published var awayAlerts: Bool { didSet { d.set(awayAlerts, forKey: "awayAlerts") } }
    @Published var showInput: Bool { didSet { d.set(showInput, forKey: "showInput"); InputWatch.shared.refresh() } }
    /// Draw the wings in where the front app's menus or the menu bar icons need the space.
    @Published var makeRoom: Bool { didSet { d.set(makeRoom, forKey: "makeRoom"); MenuRoom.shared.refresh() } }
    /// The bundle identifier of the only player to follow. Empty follows any.
    @Published var mediaFrom: String { didSet { d.set(mediaFrom, forKey: "mediaFrom"); if mediaFrom != oldValue { Media.shared.sourceChanged() } } }

    /// The plain switches by name, for the settings file and for starting over.
    private static let named: [(String, ReferenceWritableKeyPath<Prefs, Bool>)] = [("openOnHover", \.openOnHover), ("replaceHUD", \.replaceHUD), ("showMedia", \.showMedia), ("showMessages", \.showMessages), ("hideBanners", \.hideBanners), ("hideAlerts", \.hideAlerts), ("messagePreviews", \.messagePreviews), ("clipboardOn", \.clipboardOn), ("autoCheck", \.autoCheck), ("unplugReminder", \.unplugReminder), ("showDevices", \.showDevices), ("deviceBattery", \.deviceBattery), ("showPower", \.showPower), ("showFocus", \.showFocus), ("showCalendar", \.showCalendar), ("heatAlerts", \.heatAlerts), ("lockScreen", \.lockScreen), ("allDisplays", \.allDisplays), ("hideFullscreen", \.hideFullscreen), ("hideWhenIdle", \.hideWhenIdle), ("fahrenheit", \.fahrenheit), ("awayAlerts", \.awayAlerts), ("showInput", \.showInput), ("makeRoom", \.makeRoom)]
    var flags: [String: Bool] { get { Dictionary(uniqueKeysWithValues: Self.named.map { ($0.0, self[keyPath: $0.1]) }) } set { for (n, k) in Self.named { if let v = newValue[n], v != self[keyPath: k] { self[keyPath: k] = v } } } }
    static var usual: [String: Bool] { let r = UserDefaults.standard.volatileDomain(forName: UserDefaults.registrationDomain); return Dictionary(uniqueKeysWithValues: named.map { ($0.0, r[$0.0] as? Bool ?? false) }) }

    @Published var look: NotchLook { didSet { Saved.write(look, "look", d); if look.frame != oldValue.frame { NotchManager.shared.rebuildSoon() } } }
    @Published var bar: BarLook { didSet { Saved.write(bar, "bar", d); Backdrops.shared.refresh() } }
    @Published var windowSkin: Skin { didSet { Saved.write(windowSkin, "windowSkin", d); MainWindow.shared.restyle() } }
    @Published var launch: LaunchPrefs { didSet { Saved.write(launch, "launch", d); if launch != oldValue { Launcher.shared.settingsChanged(from: oldValue) } } }
    @Published var lock: LockPrefs { didSet { Saved.write(lock, "lock", d) } }
    @Published var convert: ConvertPrefs { didSet { Saved.write(convert, "convert", d) } }

    private init() {
        look = NotchLook.saved(d); bar = BarLook.saved(d); windowSkin = Skin(.system) // always your own wallpaper
        launch = LaunchPrefs.saved(d); convert = Saved.read("convert", ConvertPrefs(), d); lock = LockPrefs.saved(d)
        d.register(defaults: ["openOnHover": true, "replaceHUD": true, "showMedia": true, "showStats": true,
                              "showDevices": true, "deviceBattery": true, "showPower": true, "showFocus": true, "showCalendar": true,
                              "heatAlerts": true, "lockScreen": true, "allDisplays": false, "hideFullscreen": false,
                              "hideWhenIdle": false, "showMessages": true, "hideBanners": true, "hideAlerts": false, "messagePreviews": true, "clipboardOn": false, "unplugReminder": false, "autoCheck": true, "fahrenheit": false])
        // From 3.0.2 it opens by itself for everyone, once. Whoever turns that off afterwards keeps it off.
        if !d.bool(forKey: "hover302") { d.set(true, forKey: "hover302"); d.removeObject(forKey: "openOnHover") }
        openOnHover = d.bool(forKey: "openOnHover"); replaceHUD = d.bool(forKey: "replaceHUD")
        showMedia = d.bool(forKey: "showMedia")
        idleLeft = Readout(rawValue: d.string(forKey: "idleLeft") ?? "") ?? .nothing
        idleRight = Readout(rawValue: d.string(forKey: "idleRight") ?? "") ?? .nothing
        showMessages = d.bool(forKey: "showMessages"); hideBanners = d.bool(forKey: "hideBanners"); hideAlerts = d.bool(forKey: "hideAlerts"); messagePreviews = d.bool(forKey: "messagePreviews"); mutedApps = d.stringArray(forKey: "mutedApps") ?? []
        clipboardOn = d.bool(forKey: "clipboardOn"); autoCheck = d.bool(forKey: "autoCheck"); unplugReminder = d.bool(forKey: "unplugReminder")
        showDevices = d.bool(forKey: "showDevices"); deviceBattery = d.bool(forKey: "deviceBattery"); showPower = d.bool(forKey: "showPower")
        showFocus = d.bool(forKey: "showFocus"); showCalendar = d.bool(forKey: "showCalendar")
        heatAlerts = d.bool(forKey: "heatAlerts"); lockScreen = d.bool(forKey: "lockScreen")
        allDisplays = d.bool(forKey: "allDisplays"); hideFullscreen = d.bool(forKey: "hideFullscreen")
        hideWhenIdle = d.bool(forKey: "hideWhenIdle"); fahrenheit = d.bool(forKey: "fahrenheit")
        awayAlerts = d.bool(forKey: "awayAlerts"); showInput = d.bool(forKey: "showInput"); makeRoom = d.object(forKey: "makeRoom") as? Bool ?? true; mediaFrom = d.string(forKey: "mediaFrom") ?? ""
    }
    func temp(_ c: Double, digits: Int = 1) -> String {
        String(format: "%.\(digits)f°", fahrenheit ? c * 9 / 5 + 32 : c)
    }
}

/// A small tap from the trackpad, for people who leave those on.
enum Haptic { static func tap(_ p: NSHapticFeedbackManager.FeedbackPattern = .alignment) { if Prefs.shared.look.haptics { NSHapticFeedbackManager.defaultPerformer.perform(p, performanceTime: .now) } } }

func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
func rate(_ n: Double) -> String { bytes(Int64(max(0, n))) + "/s" }

@discardableResult
func run(_ path: String, _ args: [String], input: Data? = nil) -> (code: Int32, out: Data, err: String) {
    let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
    let o = Pipe(), e = Pipe(); p.standardOutput = o; p.standardError = e
    p.standardInput = FileHandle.nullDevice
    do { try p.run() } catch { return (-1, Data(), error.localizedDescription) }
    var errData = Data()
    let g = DispatchGroup()
    DispatchQueue.global().async(group: g) { errData = e.fileHandleForReading.readDataToEndOfFile() }
    let out = o.fileHandleForReading.readDataToEndOfFile()
    g.wait(); p.waitUntilExit()
    return (p.terminationStatus, out, String(data: errData, encoding: .utf8) ?? "")
}

/// Runs a fixed script as root after macOS asks for an administrator password.
/// Arguments are passed separately and quoted by AppleScript, never pasted into the script.
func runAsAdmin(_ script: String, args: [String], prompt: String) -> (ok: Bool, message: String) {
    let src = """
    on run argv
      set cmd to "/bin/sh -c " & quoted form of (item 1 of argv) & " onset"
      repeat with i from 3 to count of argv
        set cmd to cmd & " " & quoted form of (item i of argv)
      end repeat
      do shell script cmd with prompt (item 2 of argv) with administrator privileges
    end run
    """
    let r = run("/usr/bin/osascript", ["-e", src, script, prompt] + args)
    if r.code == 0 { return (true, String(data: r.out, encoding: .utf8) ?? "") }
    return (false, r.err.contains("-128") ? "Cancelled." : r.err.trimmingCharacters(in: .whitespacesAndNewlines))
}

// MARK: - Transient activities shown in the closed notch

enum Transient: Equatable {
    enum Level { case volume, brightness, keyboard }
    case level(Level, Double, muted: Bool)
    case power(charging: Bool, percent: Int)
    case lowBattery(Int)
    case device(name: String, symbol: String, battery: Int?, connected: Bool)
    case ears(name: String, EarKind, EarPower, connected: Bool)
    case focus(name: String, symbol: String, on: Bool)
    case lock(Bool)
    case event(title: String, minutes: Int)
    case heat(Double)
    case message(Note)
    case timerDone(Int)
    case mic(muted: Bool)
    case charged(Int)
    case update(String)
    case converted(String, failed: Int)
    /// Anything else: a symbol, a few words on the left, a value on the right, and whether it is a warning.
    case notice(String, String, String, warn: Bool)

    var kind: String {
        switch self {
        case .level: return "level"
        case .power, .lowBattery, .charged: return "power"
        case .device, .ears: return "device"
        case .focus: return "focus"
        case .lock: return "lock"
        case .event: return "event"
        case .heat: return "heat"
        case .message: return "message"
        case .timerDone: return "timer"
        case .mic: return "mic"
        case .update: return "update"
        case .converted: return "converted"
        case .notice: return "notice"
        }
    }
}

extension Transient {
    /// The words and symbol for the small card near the bottom of the screen. Messages, headphones and devices are shown by the notch, and what macOS already says itself is left out.
    var card: (String, String)? {
        switch self {
        case .lowBattery(let p): return ("Battery at \(p)%", "battery.25percent")
        case .charged(let p): return ("Charged to \(p)%, you can unplug", "battery.75percent")
        case .heat(let t): return ("Your Mac is hot, \(Prefs.shared.temp(t, digits: 0))", "thermometer.high")
        case .event(let t, let m): return ("\(t) in \(m) min", "calendar")
        case .timerDone: return ("Time's up", "timer")
        case .update(let v): return ("Onset \(v) is ready", "arrow.down.circle")
        case .converted(let n, let f): return (f > 0 ? "\(n), \(f) not converted" : n, "arrow.triangle.2.circlepath")
        case .mic(let m): return (m ? "Microphone off" : "Microphone on", m ? "mic.slash.fill" : "mic.fill")
        case .notice(let s, let a, let b, _): return (b.isEmpty ? a : "\(a), \(b)", s)
        case .level, .power, .device, .ears, .focus, .lock, .message: return nil
        }
    }
}

final class Activities: ObservableObject {
    static let shared = Activities()
    @Published private(set) var current: Transient?
    @Published var locked = false
    /// Raised when a level is pushed past its end, so the notch can give a little.
    @Published var bump = 0
    private var token = 0
    func dismiss() { token += 1; withAnimation(Theme.spring) { current = nil } }
    func present(_ t: Transient, for seconds: Double = 2.6) {
        DispatchQueue.main.async {
            // While locked, show nothing that reveals names or schedules.
            if self.locked { switch t { case .device, .ears, .event, .focus, .message, .converted, .notice: return; default: break } }
            if !self.locked, !KeyTap.quiet, let c = t.card { Banner.shared.show(c.0, symbol: c.1) }
            if !self.locked { Herald.shared.show(t, for: seconds) }
            self.token += 1; let mine = self.token
            withAnimation(Theme.spring) { self.current = t }
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                if self.token == mine { withAnimation(Theme.spring) { self.current = nil } }
            }
        }
    }
}
