import AppKit
import ApplicationServices
import OpenDirectory
import SwiftUI

/// The Mac's own password. It is kept by the key keeper in the keychain, read only while your face is being looked for, and never written anywhere else.
enum LoginWord {
    enum Answer { case right, wrong, unsure }
    static func read() -> String? { Secrets.read("login").map { String(decoding: $0, as: UTF8.self) } }
    @discardableResult static func keep(_ w: String?) -> Bool { Secrets.write(w.map { Data($0.utf8) }, "login") }
    /// Asks macOS whether it is right, so a wrong one is never saved or typed.
    static func check(_ w: String) -> Answer {
        guard !w.isEmpty else { return .wrong }
        do {
            let n = try ODNode(session: ODSession.default(), type: ODNodeType(kODNodeTypeAuthentication)), r = try n.record(withRecordType: kODRecordTypeUsers, name: NSUserName(), attributes: nil)
            try r.verifyPassword(w); return .right
        } catch { return (error as NSError).code == Int(kODErrorCredentialsInvalid.rawValue) ? .wrong : .unsure }
    }
}

/// Types for you, and stops the moment it would land somewhere else.
enum Typist {
    static var locked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }
    private static func key(_ c: CGKeyCode, _ text: String? = nil, _ f: CGEventFlags = [], to p: pid_t?) {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: nil, virtualKey: c, keyDown: down) else { return }; e.flags = f; e.setIntegerValueField(.eventSourceUserData, value: Input.mark)
            if let text { let u = Array(text.utf16); e.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u) }
            if let p { e.postToPid(p) } else { e.post(tap: .cghidEventTap) }; usleep(3500)
        }
    }
    /// Says whether all of it was typed.
    static func type(_ w: String, over: Bool = false, enter: Bool = true, to p: pid_t? = nil, while ok: () -> Bool) -> Bool {
        if over { guard ok() else { return false }; key(0, "a", .maskCommand, to: p); usleep(30_000) }
        for c in w { guard ok() else { return false }; key(49, String(c), to: p) }
        guard enter else { return true }; usleep(30_000); guard ok() else { return false }; key(36, to: p); return true
    }
}

/// When to look for a face on the Lock Screen. It touches nothing itself, so it can be checked.
struct LockWatch {
    enum Step { case rest, look, stop }
    /// A look lasts this long at most. After that it waits until someone touches the Mac again.
    static let long = 9.0, grace = 3.0
    private(set) var since: Double?
    private var after: Double, wakes = false
    init(locked now: Double) { after = now + Self.grace }
    /// The display came on, or the lid went up. That is as good as a touch.
    mutating func woke(_ now: Double) { wakes = true; after = min(after, now) }
    mutating func slept() { since = nil; wakes = false }
    /// Looking is over for now, for example because it knew you.
    mutating func done(_ now: Double) { since = nil; wakes = false; after = now }
    /// `idle` is how long nobody has touched the Mac.
    mutating func step(_ now: Double, idle: Double) -> Step {
        if let s = since { if now - s > Self.long { done(now); return .stop }; return .rest }
        guard wakes || (idle < 1 && now - idle > after) else { return .rest }; wakes = false; since = now; return .look
    }
}

/// Opens the Mac's own Lock Screen when it knows your face, by typing the password for you. The password field stays as macOS draws it, so typing it yourself and Touch ID work the whole time.
final class FaceLock: ObservableObject {
    static let shared = FaceLock()
    /// What it sees, while the Mac is locked and it is looking.
    @Published private(set) var say: FaceDoor.Say?
    /// Nothing, or why it can't work right now.
    @Published private(set) var trouble: String?
    @Published private(set) var saved = UserDefaults.standard.bool(forKey: "face.login")
    private var watch: LockWatch?, eye = DoorEye(), rule = DoorRule(limit: 0, move: false, most: 99), beat: Timer?, word: String?, tries = 0, turn = 0, eyes: [NSObjectProtocol] = [], took = 0.0, fits: (look: Data, at: Double)?
    private var near: Float = 9
    /// Whether it opens this Mac.
    var on: Bool { let p = Tools.shared.face; return p.unlock && saved && !KeyTap.quiet && !Hush.on }

    /// Saves the Mac's password once macOS says it is right.
    func keep(_ w: String, _ then: @escaping (String?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let a = LoginWord.check(w), ok = a == .right && LoginWord.keep(w)
            DispatchQueue.main.async { if ok { self.mark(true); self.trouble = nil; then(nil) } else { then(a == .wrong ? "That isn't your Mac's password." : a == .unsure ? "macOS couldn't check it. Try again." : "The keychain didn't save it.") } }
        }
    }
    func forget() { LoginWord.keep(nil); mark(false) }
    private func mark(_ s: Bool) { saved = s; UserDefaults.standard.set(s, forKey: "face.login"); refresh(); FaceFill.shared.refresh() }

    func refresh() {
        if !on { eyes.forEach(NSWorkspace.shared.notificationCenter.removeObserver); eyes = []; if watch != nil { end() }; return }; guard eyes.isEmpty else { return }
        FaceDoor.shared.known { _ in }; let c = NSWorkspace.shared.notificationCenter
        eyes = [c.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in guard let self, self.watch != nil else { return }; self.watch?.woke(CACurrentMediaTime()); self.run() },
                c.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in guard let self, self.watch != nil else { return }; self.watch?.slept(); self.rest(); self.beat?.invalidate(); self.beat = nil }]
    }
    func locked() { guard on else { return }; tries = 0; FaceDoor.shared.known { k in guard k != nil, Typist.locked || Activities.shared.locked else { return }; self.watch = LockWatch(locked: CACurrentMediaTime()); self.run() } }
    func unlocked() {
        // macOS took the password it typed, so that look was surely yours.
        if let f = fits, CACurrentMediaTime() - f.at < 8, let k = FaceDoor.shared.key { DispatchQueue.global(qos: .utility).async { if let n = k.learning(f.look) { DispatchQueue.main.async { FaceDoor.shared.save(n); FaceLog.add("learned a new look, \(n.late?.count ?? 0) by now") } } } }
        fits = nil; if watch != nil { FaceLog.add("unlocked"); end() }
    }
    private func end() { watch = nil; beat?.invalidate(); beat = nil; rest() }
    /// The camera goes off and the password leaves memory.
    private func rest() { turn += 1; eye.stop(); word = nil; if say != nil { say = nil } }
    private func run() { guard beat == nil else { return }; beat = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.tick() }; beat?.tolerance = 0.05; tick() }
    private func tick() {
        guard var w = watch else { return }; let s = w.step(CACurrentMediaTime(), idle: CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)); watch = w
        switch s { case .rest: break; case .stop: FaceLog.add("lock screen: gave up on \(say.map { "\($0)" } ?? "nothing"), nearest \(near) of \(FaceDoor.shared.key?.limit ?? 0)"); rest(); case .look: if tries < 2 { look() } }
    }
    private func look() {
        guard let k = FaceDoor.shared.key else { return }; guard AXIsProcessTrusted() else { trouble = "Onset needs Accessibility access to type your password."; FaceLog.add("no Accessibility access"); end(); return }; turn += 1; let mine = turn, care = Tools.shared.face.care, t0 = CACurrentMediaTime(); near = 9; rule = DoorRule(limit: k.limit, move: care > 0, strict: care > 1, most: 99); show(.looking)
        // The password is read and checked while the camera starts, so a changed one is never typed.
        DispatchQueue.global(qos: .userInitiated).async {
            let w = LoginWord.read(), a = w.map(LoginWord.check) ?? .wrong
            DispatchQueue.main.async { guard self.turn == mine else { return }
                if a == .wrong { self.trouble = w == nil ? "Onset can't read your password. Save it again." : "Your Mac's password has changed. Save the new one."; self.end(); if w != nil { self.mark(false) }; return }
                self.word = w; if self.say == .opening { self.enter() } }
        }
        eye.start(k, picky: care > 0, { [weak self] l in guard let self, self.turn == mine, self.say != .opening else { return }
            if let p = l.print, let d = l.frame.far, d <= k.limit { self.fits = (p, CACurrentMediaTime()) }; self.near = min(self.near, l.frame.far ?? 9); let s = FaceDoor.Say(self.rule.see(l.frame)); self.show(s); if s == .opening { self.took = CACurrentMediaTime() - t0; self.eye.stop(); self.enter() }
        }, { [weak self] in guard let self, self.turn == mine else { return }; self.trouble = "Onset can't use the camera."; self.end() })
    }
    private func show(_ s: FaceDoor.Say) { guard s != say else { return }; withAnimation(.easeOut(duration: 0.2)) { say = s }; Activities.shared.present(.lock(true), for: LockWatch.long + 1) }
    private func enter() {
        guard let w = word, Typist.locked else { return }; let mine = turn, again = tries > 0; tries += 1; word = nil; watch?.done(CACurrentMediaTime())
        // If someone is typing, they get a moment to finish.
        let busy = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown) < 1.2
        DispatchQueue.global(qos: .userInteractive).async {
            if busy { usleep(1_500_000) }; let ok = Typist.locked && Typist.type(w, over: again || busy, while: { Typist.locked })
            FaceLog.add("lock screen: knew you after \(String(format: "%.2f", self.took)) s, typed \(ok)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { guard self.turn == mine, self.watch != nil else { return }; FaceLog.add("lock screen: still locked"); self.rest(); if self.tries < 2 { self.watch?.woke(CACurrentMediaTime()) } }
        }
    }
    /// For pictures only.
    func pose(_ s: FaceDoor.Say?, saved v: Bool = false) { say = s; saved = v }
}

/// A few lines about how the last looks went, for when something doesn't work. Never a picture, a name or a password.
enum FaceLog {
    private static let q = DispatchQueue(label: "app.cove.facelog"); private static var lines: [String] = []
    static var url: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Onset/face.log") }
    static func add(_ s: String) {
        guard !KeyTap.quiet else { return }
        q.async { if lines.isEmpty { lines = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }; lines.append(Date().formatted(.iso8601) + " " + s); lines = lines.suffix(200); try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8) }
    }
}

/// Notices when macOS asks for the Mac's password in a window of its own, and offers to fill it in once it has seen you.
/// It never answers by itself: a window that comes up on its own could be from anything, so you click first.
final class FaceFill {
    static let shared = FaceFill()
    /// The parts of macOS that ask for a password. Nothing else is ever given one.
    static let askers: Set<String> = ["com.apple.SecurityAgent", "com.apple.LocalAuthentication.UIAgent", "com.apple.AuthenticationServicesCore.AuthenticationServicesAgent"]
    /// macOS keeps this folder sealed, so a program in it is Apple's own.
    static func apples(_ path: String) -> Bool { path.hasPrefix("/System/Library/") && !path.contains("/../") }
    private var running: NSKeyValueObservation?, ears: [pid_t: AXObserver] = [:], offered: AXUIElement?, late: DispatchWorkItem?
    private var on: Bool { let p = Tools.shared.face; return p.fill && FaceLock.shared.saved && !KeyTap.quiet && !Hush.on }

    func refresh() {
        if !on { running = nil; ears.values.forEach { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource($0), .defaultMode) }; ears = [:]; return }; guard running == nil else { return }
        running = NSWorkspace.shared.observe(\.runningApplications, options: [.initial]) { [weak self] _, _ in DispatchQueue.main.async { self?.listen() } }
    }
    private static func path(_ p: pid_t) -> String { var b = [CChar](repeating: 0, count: 4096); return proc_pidpath(p, &b, 4096) > 0 ? String(cString: b) : "" }
    private func listen() {
        let l = NSWorkspace.shared.runningApplications.filter { Self.askers.contains($0.bundleIdentifier ?? "") }.map(\.processIdentifier); ears = ears.filter { l.contains($0.key) }
        for p in l where ears[p] == nil && Self.apples(Self.path(p)) {
            var o: AXObserver?; guard AXObserverCreate(p, { _, _, _, me in Unmanaged<FaceFill>.fromOpaque(me!).takeUnretainedValue().soon() }, &o) == .success, let o else { continue }
            let app = AXUIElementCreateApplication(p); for n in [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification, kAXFocusedUIElementChangedNotification] { AXObserverAddNotification(o, app, n as CFString, Unmanaged.passUnretained(self).toOpaque()) }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(o), .defaultMode); ears[p] = o; soon()
        }
    }
    private func soon() { late?.cancel(); let w = DispatchWorkItem { [weak self] in self?.look() }; late = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: w) }

    private static func get<T>(_ e: AXUIElement, _ a: String) -> T? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v as? T : nil }
    private static func all(_ e: AXUIElement, _ deep: Int = 0) -> [AXUIElement] { deep > 9 ? [] : [e] + ((get(e, kAXChildrenAttribute) as [AXUIElement]?) ?? []).flatMap { all($0, deep + 1) } }
    private struct Ask { var window: AXUIElement, field: AXUIElement?, other: AXUIElement?, words: String }
    /// A window that wants a password, or has a button that leads to one.
    private static func ask(_ p: pid_t) -> Ask? {
        let app = AXUIElementCreateApplication(p); AXUIElementSetMessagingTimeout(app, 1)
        for w in (get(app, kAXWindowsAttribute) as [AXUIElement]?) ?? [] {
            let l = all(w), f = l.first { get($0, kAXSubroleAttribute) == kAXSecureTextFieldSubrole as String }
            let b = l.first { get($0, kAXRoleAttribute) == kAXButtonRole as String && ((get($0, kAXTitleAttribute) as String?) ?? "").localizedCaseInsensitiveContains("password") }
            guard f != nil || b != nil else { continue }
            let t = l.filter { get($0, kAXRoleAttribute) == kAXStaticTextRole as String }.compactMap { get($0, kAXValueAttribute) as String? }.max { $0.count < $1.count } ?? ""; return Ask(window: w, field: f, other: b, words: t)
        }
        return nil
    }
    private func look() {
        guard on, FaceDoor.shared.key != nil, let (p, a) = ears.keys.lazy.compactMap({ p in Self.ask(p).map { (p, $0) } }).first else { offered = nil; return }
        if let o = offered, CFEqual(o, a.window) { return }; offered = a.window; FaceLog.add("a password window: field \(a.field != nil), button \(a.other != nil)")
        FacePass.shared.offer(a.words.isEmpty ? "macOS wants your password" : a.words, still: { Self.ask(p) != nil }) { [weak self] in self?.fill(p) }
    }
    private func fill(_ p: pid_t) {
        DispatchQueue.global(qos: .userInitiated).async {
            func done(_ s: String?) { FaceLog.add("password window: " + (s ?? "filled in")); DispatchQueue.main.async { if s != nil { Banner.shared.show("macOS didn't take it. Type it this time", symbol: "person.fill.viewfinder") } } }
            guard Self.apples(Self.path(p)), var a = Self.ask(p) else { return done("gone") }
            if a.field == nil, let b = a.other { AXUIElementPerformAction(b, kAXPressAction as CFString); for _ in 0..<12 { usleep(150_000); if let n = Self.ask(p), n.field != nil { a = n; break } } }
            guard let f = a.field else { return done("no field") }; guard let w = LoginWord.read() else { return done("no password") }
            if LoginWord.check(w) == .wrong { return done("the password has changed") }
            AXUIElementSetAttributeValue(f, kAXFocusedAttribute as CFString, kCFBooleanTrue); let set = AXUIElementSetAttributeValue(f, kAXValueAttribute as CFString, w as CFString); usleep(120_000)
            let n = (Self.get(f, kAXNumberOfCharactersAttribute) as Int?) ?? (Self.get(f, kAXValueAttribute) as String?)?.count ?? 0
            // Some of these windows only take keys. They go to that one program and nowhere else.
            if set != .success || n == 0 { FaceLog.add("password window: typing instead, \(set.rawValue)"); guard Typist.type(w, over: false, enter: false, to: p, while: { Self.apples(Self.path(p)) }) else { return done("stopped") }; usleep(120_000) }
            if let b: AXUIElement = Self.get(a.window, kAXDefaultButtonAttribute) { AXUIElementPerformAction(b, kAXPressAction as CFString) } else { _ = Typist.type("", to: p, while: { true }) }
            usleep(1_600_000); done(Self.ask(p).map { CFEqual($0.window, a.window) } == true ? "still open" : nil)
        }
    }
}
