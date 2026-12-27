import AppKit
import CoreBluetooth
import CoreLocation
import EventKit
import ServiceManagement
import SwiftUI
import UserNotifications

/// Everything macOS asks about before Onset may use it. Only what the code really needs is here.
enum Permit: String, CaseIterable, Identifiable {
    case accessibility, screen, sound, bluetooth, calendar, location, notifications, disk, login
    var id: String { rawValue }
    var title: String { ["accessibility": "Accessibility", "screen": "Screen recording", "sound": "System audio", "bluetooth": "Bluetooth", "calendar": "Calendar", "location": "Location", "notifications": "Notifications", "disk": "Full Disk Access", "login": "Open at login"][rawValue]! }
    var symbol: String { ["accessibility": "macwindow", "screen": "camera.viewfinder", "sound": "waveform", "bluetooth": "headphones", "calendar": "calendar", "location": "location", "notifications": "bell.badge", "disk": "internaldrive", "login": "power"][rawValue]! }
    /// Why it is needed, in one sentence.
    var why: String {
        switch self {
        case .accessibility: return "Lets Onset move windows when you ask, paste for you, and read notifications as they appear."
        case .screen: return "Lets Onset take the screenshots and recordings you ask for."
        case .sound: return "Lets the waveform follow your music and gives each app its own volume. Nothing is kept."
        case .bluetooth: return "Shows your headphones when they connect, with how full they are."
        case .calendar: return "Shows what's next, and a Join button when a call starts."
        case .location: return "Gets the forecast for where you are. A rough position is enough."
        case .notifications: return "Lets Onset tell you about a finished timer while the notch is hidden."
        case .disk: return "Lets the cleaner see everything it can clear, and shows when Focus changes. You can skip this."
        case .login: return "Starts Onset with your Mac, so the notch is always there. You can skip this."
        }
    }
    /// What stops working without it.
    var lost: String {
        switch self {
        case .accessibility: return "Window layouts, pasting and notifications"
        case .screen: return "Screenshots, recording and text from the screen"
        case .sound: return "The live waveform and the volume mixer"
        case .bluetooth: return "Headphones and other devices"
        case .calendar: return "Events and Join buttons"
        case .location: return "Weather for where you are"
        case .notifications: return "Alerts while the notch is hidden"
        case .disk: return "Focus changes and parts of the cleaner"
        case .login: return "Opening with your Mac"
        }
    }
    private var pane: String? { ["accessibility": "Privacy_Accessibility", "screen": "Privacy_ScreenCapture", "sound": "Privacy_AudioCapture", "bluetooth": "Privacy_Bluetooth", "calendar": "Privacy_Calendars", "location": "Privacy_LocationServices", "disk": "Privacy_AllFiles"][rawValue] }
    /// macOS often keeps saying no to the running app until it has been opened again.
    var reopens: Bool { self == .screen || self == .disk }

    enum State { case on, off, unasked }
    /// What macOS says now. Notifications answer later, through `PermitBook`.
    var state: State {
        switch self {
        case .accessibility: return AXIsProcessTrusted() ? .on : .off
        case .screen: return CGPreflightScreenCaptureAccess() ? .on : .off
        case .sound: return Self.audio()
        case .bluetooth: switch CBManager.authorization { case .allowedAlways: return .on; case .notDetermined: return .unasked; default: return .off }
        case .calendar: switch EKEventStore.authorizationStatus(for: .event) { case .fullAccess: return .on; case .notDetermined: return .unasked; default: return .off }
        case .location: switch Locator.shared.status { case .authorizedAlways, .authorized: return .on; case .notDetermined: return .unasked; default: return .off }
        case .notifications: return PermitBook.shared.notes
        case .disk: return SettingsPage.fullDisk ? .on : .off
        case .login: return Self.opens ? .on : .off
        }
    }
    /// macOS goes through every login item to answer this, so one answer counts for a while.
    private static var loginAt = Date.distantPast, loginOn = false
    static func loginChanged() { loginAt = .distantPast }
    private static var opens: Bool { if Date().timeIntervalSince(loginAt) > 12 { loginAt = Date(); loginOn = SMAppService.mainApp.status == .enabled }; return loginOn }
    /// macOS has no public way to ask about system audio without starting to listen, so this looks the answer up. Where that doesn't work it counts as not asked.
    private static func audio() -> State {
        typealias F = @convention(c) (CFString, CFDictionary?) -> Int32
        guard let h = dlopen("/System/Library/PrivateFrameworks/TCC.framework/TCC", RTLD_LAZY), let p = dlsym(h, "TCCAccessPreflight") else { return .unasked }
        switch unsafeBitCast(p, to: F.self)("kTCCServiceAudioCapture" as CFString, nil) { case 0: return .on; case 1: return .off; default: return .unasked }
    }
    /// Opens the real macOS prompt, or the right page of System Settings once macOS has stopped asking.
    /// Your face first, if Onset knows it. Then macOS asks in its own window, as always.
    func ask() { guard !KeyTap.quiet else { return }; askNow() }
    private func askNow() {
        let was = state
        switch self {
        case .accessibility: KeyTap.ask()
        case .screen: if !CGRequestScreenCaptureAccess() { settings() }
        case .sound: if was == .off { settings() } else { SoundTap.shared.want(true); DispatchQueue.main.asyncAfter(deadline: .now() + 6) { SoundTap.shared.want(false) } }
        case .bluetooth: if was == .off { settings() } else { Bluetooth.shared.start() }
        case .calendar: if was == .off { settings() } else { CalendarStore.shared.ask() }
        case .location: if was == .off { settings() } else { Locator.shared.ask() }
        case .notifications: PermitBook.shared.askNotes()
        case .disk: settings()
        case .login: Self.loginChanged(); if (try? SMAppService.mainApp.register()) == nil || SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
    }
    func settings() {
        if self == .notifications { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(Bundle.main.bundleIdentifier ?? "")")!) }
        else if self == .login { SMAppService.openSystemSettingsLoginItems() } else if let p = pane { openPrivacy(p) }
    }

    // MARK: What needs it

    /// Whether anything that is switched on needs this.
    var wanted: Bool {
        let p = Prefs.shared, t = Tools.shared
        switch self {
        case .accessibility: return p.showMessages || t.has(.assistant) || t.on.contains { $0.needs.contains(.accessibility) }
        case .screen: return t.on.contains { $0.needs.contains(.screen) }
        case .sound: return p.look.wave == .live || t.on.contains { $0.needs.contains(.audio) }
        case .bluetooth: return p.showDevices
        case .calendar: return p.showCalendar
        case .location: return t.has(.weather) && (Weather.shared.here || Weather.shared.place == nil)
        case .notifications: return p.awayAlerts
        case .disk: return p.showFocus
        case .login: return true
        }
    }
    /// Turns off only what can't work without it, and remembers what that was, so allowing it later brings the same things back.
    func skip() {
        let p = Prefs.shared, t = Tools.shared; var off: [String] = []
        func drop(_ n: Feat.Need) { for f in t.on where f.needs.contains(n) { t.set(f, false); off.append(f.rawValue) } }
        switch self {
        case .accessibility: if p.showMessages { p.showMessages = false; off.append("+messages") }; drop(.accessibility)
        case .screen: drop(.screen)
        case .sound: if p.look.wave == .live { p.look.wave = .bars; off.append("+wave") }; drop(.audio)
        case .bluetooth: if p.showDevices { p.showDevices = false; off.append("+devices") }
        case .calendar: if p.showCalendar { p.showCalendar = false; off.append("+calendar") }
        case .location: Weather.shared.here = false
        case .notifications: if p.awayAlerts { p.awayAlerts = false; off.append("+away") }
        case .disk: if p.showFocus { p.showFocus = false; off.append("+focus") }
        case .login: break
        }
        if !off.isEmpty { UserDefaults.standard.set(off, forKey: "permit.off." + rawValue) }
    }
    func restore() {
        let k = "permit.off." + rawValue; guard let off = UserDefaults.standard.stringArray(forKey: k) else { return }; UserDefaults.standard.removeObject(forKey: k)
        let p = Prefs.shared
        for x in off { switch x { case "+messages": p.showMessages = true; case "+wave": p.look.wave = .live; case "+devices": p.showDevices = true; case "+calendar": p.showCalendar = true; case "+away": p.awayAlerts = true; case "+focus": p.showFocus = true; default: if let f = Feat(rawValue: x) { Tools.shared.set(f, true) } } }
    }
    /// Starts what was waiting for this.
    func granted() {
        restore()
        switch self {
        case .accessibility: Launcher.shared.register(); Inbox.shared.start()
        case .bluetooth: Bluetooth.shared.start()
        case .calendar: CalendarStore.shared.start()
        case .location: Weather.shared.here = true
        default: break
        }
    }
}

/// Keeps an eye on what macOS allows, only while someone is looking at a page about it.
final class PermitBook: ObservableObject {
    static let shared = PermitBook()
    @Published private(set) var states: [Permit: Permit.State] = [:]
    fileprivate var notes = Permit.State.unasked
    private var timer: Timer?, users = 0, asking = false
    /// macOS can take half a second to answer some of these, so they are never asked on the main thread.
    private static let q = DispatchQueue(label: "onset.permits", qos: .utility)
    /// Made-up answers for pictures and checks.
    var pretend: [Permit: Permit.State]? { didSet { look() } }
    func watch(_ on: Bool) {
        users = max(0, users + (on ? 1 : -1))
        if users > 0, timer == nil { timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.look() }; timer?.tolerance = 0.3; look() } else if users == 0 { timer?.invalidate(); timer = nil }
    }
    func on(_ p: Permit) -> Bool { states[p] == .on }
    func look() {
        if let made = pretend { settle(Dictionary(uniqueKeysWithValues: Permit.allCases.map { ($0, made[$0] ?? .unasked) })); return }
        guard !asking else { return }; asking = true; readNotes(); let here = Permit.location.state, told = notes
        Self.q.async {
            var n: [Permit: Permit.State] = [.location: here, .notifications: told]; for p in Permit.allCases where n[p] == nil { n[p] = p.state }
            DispatchQueue.main.async { self.asking = false; if self.pretend == nil { self.settle(n) } }
        }
    }
    private func settle(_ n: [Permit: Permit.State]) {
        guard n != states else { return }; let old = states; states = n
        guard pretend == nil, !old.isEmpty else { return }
        for p in Permit.allCases where n[p] == .on && old[p] != .on { p.granted() }
    }
    private func readNotes() {
        guard Bundle.main.bundleIdentifier != nil, pretend == nil else { return }
        UNUserNotificationCenter.current().getNotificationSettings { s in let v: Permit.State = s.authorizationStatus == .notDetermined ? .unasked : s.authorizationStatus == .denied ? .off : .on; DispatchQueue.main.async { self.notes = v } }
    }
    fileprivate func askNotes() {
        if notes == .off { Permit.notifications.settings(); return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in DispatchQueue.main.async { if !ok { Permit.notifications.settings() }; self.look() } }
    }
}

/// Where the Mac is, asked for once and only roughly unless told otherwise.
final class Locator: NSObject, CLLocationManagerDelegate {
    static let shared = Locator()
    private let m = CLLocationManager(); private var then: ((CLLocation) -> Void)?
    var status: CLAuthorizationStatus { m.authorizationStatus }
    override init() { super.init(); m.delegate = self }
    func ask() { m.requestWhenInUseAuthorization() }
    func find(precise: Bool, _ f: @escaping (CLLocation) -> Void) { then = f; m.desiredAccuracy = precise ? kCLLocationAccuracyHundredMeters : kCLLocationAccuracyReduced; m.requestLocation() }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { if let x = l.last, let f = then { then = nil; f(x) } }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { then = nil }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) { DispatchQueue.main.async { PermitBook.shared.look() } }
}

/// Onset's own notifications, for the times the island can't be seen.
enum Away {
    /// A full-screen app hides the island unless that is switched off.
    static var hidden: Bool { !NotchManager.shared.controllers.contains { $0.panel.occlusionState.contains(.visible) && $0.panel.isOnActiveSpace } }
    static func post(_ t: String, _ body: String) {
        guard Prefs.shared.awayAlerts, !KeyTap.quiet, hidden, Bundle.main.bundleIdentifier != nil else { return }
        let c = UNMutableNotificationContent(); c.title = t; c.body = body; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }
}

/// A few seconds of what a permission makes possible, drawn rather than described.
struct PermitDemo: View {
    let p: Permit
    var body: some View {
        Group {
            if Island.calm || Effects.plain { scene(true) }
            else { PhaseAnimator([false, true]) { scene($0) } animation: { $0 ? .spring(response: 0.62, dampingFraction: 0.86).delay(0.55) : .spring(response: 0.5, dampingFraction: 1).delay(1.5) } }
        }.frame(maxWidth: .infinity).frame(height: 88).clipped().tile(corner: Island.inner).clipShape(RoundedRectangle(cornerRadius: Island.inner, style: .continuous)).accessibilityHidden(true)
    }
    private var desk: some View { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(LinearGradient(colors: [Theme.accent.opacity(0.42), Theme.ember.opacity(0.30)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 112, height: 68) }
    @ViewBuilder private func scene(_ on: Bool) -> some View {
        switch p {
        case .accessibility:
            ZStack { desk
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.white.opacity(0.92)).frame(width: 52, height: on ? 60 : 38).overlay(alignment: .topLeading) { HStack(spacing: 2.5) { ForEach([Theme.flare, Theme.ember, Theme.accent], id: \.self) { Circle().fill($0).frame(width: 4, height: 4) } }.padding(5) }.offset(x: on ? -26 : 14, y: on ? 0 : 4) }
        case .screen:
            ZStack { desk
                RoundedRectangle(cornerRadius: 2).strokeBorder(.white, style: StrokeStyle(lineWidth: 1.4, dash: [4, 3])).background(.white.opacity(on ? 0.22 : 0.04)).frame(width: on ? 76 : 16, height: on ? 44 : 10).offset(x: on ? 0 : -30, y: on ? 0 : -17)
                Image(systemName: "plus").font(.system(size: 11, weight: .medium)).foregroundStyle(.white).offset(x: on ? 38 : -22, y: on ? 22 : -12) }
        case .sound:
            HStack(spacing: 5) { ForEach(0..<13, id: \.self) { i in let a = [0.3, 0.7, 0.45, 0.95, 0.6, 1, 0.5, 0.85, 0.35, 0.75, 0.55, 0.9, 0.4][i], b = [0.8, 0.35, 0.9, 0.5, 1, 0.4, 0.95, 0.45, 0.8, 0.3, 0.85, 0.4, 0.7][i]; Capsule().fill(i % 3 == 1 ? Theme.ember : Theme.accent).frame(width: 5, height: 50 * (on ? a : b)) } }
        case .bluetooth:
            HStack(spacing: 18) { Image(systemName: "airpodspro").font(.system(size: 38)).offset(y: on ? 0 : 10).opacity(on ? 1 : 0.35); Ring(value: on ? 0.84 : 0.03, tint: Theme.accent, line: 4) { Text(on ? "84" : "0").font(.system(size: 13, weight: .semibold)).monospacedDigit() }.frame(width: 42, height: 42) }
        case .calendar:
            HStack(spacing: 10) { Capsule().fill(Theme.ember).frame(width: 3, height: 32); VStack(alignment: .leading, spacing: 2) { Text("Design review").font(.system(size: 13, weight: .semibold)); Text(on ? "Starting now" : "In 5 minutes").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }; Spacer(); Text("Join").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.paper).padding(.horizontal, 12).padding(.vertical, 5).background(Theme.accent, in: Capsule()).scaleEffect(on ? 1 : 0.3).opacity(on ? 1 : 0) }.padding(.horizontal, 24)
        case .location:
            HStack(spacing: 20) { ZStack { Ellipse().fill(Theme.accent.opacity(on ? 0.35 : 0.1)).frame(width: on ? 46 : 14, height: on ? 15 : 5).offset(y: 23); Image(systemName: "mappin").font(.system(size: 36, weight: .medium)).foregroundStyle(Theme.accent).offset(y: on ? 0 : -14) }.frame(width: 50); HStack(spacing: 8) { Image(systemName: "cloud.sun.fill").symbolRenderingMode(.hierarchical).font(.system(size: 26)); Text("18°").font(.system(size: 30, weight: .medium)) }.opacity(on ? 1 : 0).offset(x: on ? 0 : -14) }
        case .notifications:
            ZStack(alignment: .top) { desk.frame(maxHeight: .infinity); HStack(spacing: 7) { Image(systemName: "timer").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.paper).frame(width: 18, height: 18).background(Theme.ember, in: RoundedRectangle(cornerRadius: 5)); VStack(alignment: .leading, spacing: 2) { Capsule().fill(.black.opacity(0.7)).frame(width: 34, height: 4); Capsule().fill(.black.opacity(0.35)).frame(width: 46, height: 3.5) } }.padding(6).background(.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 8, style: .continuous)).offset(x: 4, y: on ? 17 : -36) }
        case .disk:
            HStack(spacing: 14) { ForEach(["internaldrive", "doc.text", "shippingbox"], id: \.self) { s in
                ZStack(alignment: .bottomTrailing) { Image(systemName: s).font(.system(size: 21)).foregroundStyle(Theme.ink.opacity(on ? 0.95 : 0.4)).frame(width: 52, height: 52).background(Theme.ink.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous)); Image(systemName: "checkmark.circle.fill").font(.system(size: 16)).foregroundStyle(Theme.accent).background(.black, in: Circle()).offset(x: 4, y: 4).scaleEffect(on ? 1 : 0.2).opacity(on ? 1 : 0) }
            } }
        case .login:
            ZStack(alignment: .top) { desk.frame(maxHeight: .infinity); Capsule().fill(.black).frame(width: on ? 34 : 4, height: 8).opacity(on ? 1 : 0).offset(y: 13); Image(systemName: "power").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).opacity(on ? 0.25 : 1).frame(maxHeight: .infinity) }
        }
    }
}

/// Settings, Permissions: what macOS allows, what each is for, and a button that fixes it.
struct PermissionsPage: View {
    @ObservedObject var b = PermitBook.shared
    @ObservedObject var tools = Tools.shared
    @ObservedObject var prefs = Prefs.shared
    @State private var asked: Set<Permit> = []
    var body: some View {
        Scroll {
            Head(t: "Permissions", d: "What macOS lets Onset do. Each one is optional.")
            let need = Permit.allCases.filter { $0.wanted }, rest = Permit.allCases.filter { !$0.wanted }
            Panel { ForEach(Array(need.enumerated()), id: \.element) { i, p in if i > 0 { Divider() }; row(p) } }
            if !rest.isEmpty { Panel { Text("Nothing that is switched on needs these").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.secondary); ForEach(Array(rest.enumerated()), id: \.element) { i, p in if i > 0 { Divider() }; row(p) } } }
            Panel { HStack { label("Asked when they are first used", "Camera for the mirror, microphone for a recording, and Finder for new files and the Trash"); Spacer(); Button("Open Privacy settings") { openPrivacy("Privacy") }.controlSize(.small) } }
            if Signing.adhoc { Panel { Label("macOS forgets these after an update", systemImage: "exclamationmark.triangle").font(.system(size: 13, weight: .semibold)); Text("This copy was built without a certificate, so macOS takes every new version for a different app. Versions signed with Onset's own free certificate keep what you allowed. If you build Onset yourself, run certificate.sh once.").font(.system(size: 12.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) } }
        }.onAppear { b.watch(true) }.onDisappear { b.watch(false) }
    }
    private func row(_ p: Permit) -> some View {
        let on = b.on(p)
        return HStack(spacing: 12) {
            Glyph(symbol: p.symbol, size: 28, on: on)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.title).font(.system(size: 13, weight: .medium))
                Text(on ? p.wanted ? p.lost : "Nothing that is switched on uses this. You can take it back in System Settings." : "Off: " + p.lost.prefix(1).lowercased() + p.lost.dropFirst()).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if !on, asked.contains(p), p.reopens { Text("Switched it on already? macOS notices once Onset has been opened again.").font(.system(size: 11.5)).foregroundStyle(Theme.ember) }
            }
            Spacer(minLength: 10)
            if on { Label("Allowed", systemImage: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(Theme.accentDeep) }
            else { if asked.contains(p), p.reopens { Button("Reopen Onset") { Signing.reopen() }.controlSize(.small) }; Button("Allow…") { asked.insert(p); p.ask() }.controlSize(.small) }
        }.frame(minHeight: 34)
    }
}

/// How this copy of the app is signed.
enum Signing {
    /// Signed on this Mac without a certificate. macOS then ties permissions to one exact build.
    static let adhoc: Bool = {
        var c: SecCode?, s: SecStaticCode?, i: CFDictionary?
        guard SecCodeCopySelf([], &c) == errSecSuccess, let c, SecCodeCopyStaticCode(c, [], &s) == errSecSuccess, let s, SecCodeCopySigningInformation(s, SecCSFlags(rawValue: kSecCSSigningInformation), &i) == errSecSuccess, let d = i as? [String: Any] else { return true }
        return ((d[kSecCodeInfoCertificates as String] as? [Any]) ?? []).isEmpty
    }()
    /// Whether another copy comes from the same maker as this one: signed with the same certificate, so it also keeps this one's permissions. A copy without a certificate has no maker to compare.
    static func follows(_ app: URL) -> Bool {
        var me: SecCode?, mine: SecStaticCode?; guard !adhoc, SecCodeCopySelf([], &me) == errSecSuccess, let me, SecCodeCopyStaticCode(me, [], &mine) == errSecSuccess, let mine else { return true }
        return same(app, as: mine)
    }
    static func same(_ app: URL, as mine: SecStaticCode) -> Bool {
        var rule: SecRequirement?, new: SecStaticCode?
        guard SecCodeCopyDesignatedRequirement(mine, [], &rule) == errSecSuccess, let rule, SecStaticCodeCreateWithPath(app as CFURL, [], &new) == errSecSuccess, let new else { return false }
        return SecStaticCodeCheckValidity(new, SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode), rule) == errSecSuccess
    }
    /// Closes the app and opens it again. The first launch carries on where it was.
    static func reopen() { Onset.run("/usr/bin/open", ["-n", Bundle.main.bundlePath, "--args", "--relaunched", "--in-place"]); NSApp.terminate(nil) }
}
