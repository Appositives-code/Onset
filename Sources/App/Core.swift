import AppKit
import SwiftUI

enum Theme {
    static var accent: Color { Prefs.shared.look.accent.color }
    static let ember = Color(red: 0.96, green: 0.55, blue: 0.27)
    static let flare = Color(red: 0.94, green: 0.33, blue: 0.31)
    static let dim = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.10)
    static var spring: Animation { let l = Prefs.shared.look; return .spring(response: l.speed, dampingFraction: 1 - l.bounce) }
    static func heat(_ c: Double) -> Color { c >= 90 ? flare : c >= 75 ? ember : accent }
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
    @Published var replaceHUD: Bool { didSet { d.set(replaceHUD, forKey: "replaceHUD"); KeyTap.shared.refresh() } }
    @Published var showMedia: Bool { didSet { d.set(showMedia, forKey: "showMedia") } }
    @Published var idleLeft: Readout { didSet { d.set(idleLeft.rawValue, forKey: "idleLeft") } }
    @Published var idleRight: Readout { didSet { d.set(idleRight.rawValue, forKey: "idleRight") } }
    @Published var showMessages: Bool { didSet { d.set(showMessages, forKey: "showMessages") } }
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

    @Published var look: NotchLook { didSet { Saved.write(look, "look", d); if look.frame != oldValue.frame { NotchManager.shared.rebuildSoon() } } }
    @Published var bar: BarLook { didSet { Saved.write(bar, "bar", d); Backdrops.shared.refresh() } }
    @Published var windowSkin: Skin { didSet { Saved.write(windowSkin, "windowSkin", d); MainWindow.shared.restyle() } }
    @Published var launch: LaunchPrefs { didSet { Saved.write(launch, "launch", d); if launch != oldValue { Launcher.shared.settingsChanged(from: oldValue) } } }
    @Published var lock: LockPrefs { didSet { Saved.write(lock, "lock", d) } }
    @Published var convert: ConvertPrefs { didSet { Saved.write(convert, "convert", d) } }

    private init() {
        look = Saved.read("look", NotchLook(), d); bar = Saved.read("bar", BarLook(), d); windowSkin = Saved.read("windowSkin", Skin(.system), d)
        launch = Saved.read("launch", LaunchPrefs(), d); convert = Saved.read("convert", ConvertPrefs(), d); lock = Saved.read("lock", LockPrefs(), d)
        d.register(defaults: ["openOnHover": true, "replaceHUD": true, "showMedia": true, "showStats": true,
                              "showDevices": true, "deviceBattery": true, "showPower": true, "showFocus": true, "showCalendar": true,
                              "heatAlerts": true, "lockScreen": true, "allDisplays": false, "hideFullscreen": true,
                              "hideWhenIdle": false, "showMessages": true, "messagePreviews": true, "clipboardOn": false, "unplugReminder": false, "autoCheck": true, "fahrenheit": false])
        openOnHover = d.bool(forKey: "openOnHover"); replaceHUD = d.bool(forKey: "replaceHUD")
        showMedia = d.bool(forKey: "showMedia")
        let on = d.bool(forKey: "showStats") // version 1.0 had a single switch for this
        idleLeft = Readout(rawValue: d.string(forKey: "idleLeft") ?? "") ?? (on ? .temperature : .nothing)
        idleRight = Readout(rawValue: d.string(forKey: "idleRight") ?? "") ?? (on ? .battery : .nothing)
        showMessages = d.bool(forKey: "showMessages"); messagePreviews = d.bool(forKey: "messagePreviews"); mutedApps = d.stringArray(forKey: "mutedApps") ?? []
        clipboardOn = d.bool(forKey: "clipboardOn"); autoCheck = d.bool(forKey: "autoCheck"); unplugReminder = d.bool(forKey: "unplugReminder")
        showDevices = d.bool(forKey: "showDevices"); deviceBattery = d.bool(forKey: "deviceBattery"); showPower = d.bool(forKey: "showPower")
        showFocus = d.bool(forKey: "showFocus"); showCalendar = d.bool(forKey: "showCalendar")
        heatAlerts = d.bool(forKey: "heatAlerts"); lockScreen = d.bool(forKey: "lockScreen")
        allDisplays = d.bool(forKey: "allDisplays"); hideFullscreen = d.bool(forKey: "hideFullscreen")
        hideWhenIdle = d.bool(forKey: "hideWhenIdle"); fahrenheit = d.bool(forKey: "fahrenheit")
    }
    func temp(_ c: Double, digits: Int = 1) -> String {
        String(format: "%.\(digits)f°", fahrenheit ? c * 9 / 5 + 32 : c)
    }
}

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
            self.token += 1; let mine = self.token
            withAnimation(Theme.spring) { self.current = t }
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                if self.token == mine { withAnimation(Theme.spring) { self.current = nil } }
            }
        }
    }
}
