import AppKit
import AVFoundation
import IOKit.pwr_mgt
import LocalAuthentication
import LocalAuthenticationEmbeddedUI
import SwiftUI
import Vision

/// Decides whether the face in front of the camera opens the curtain. It touches nothing itself, so every rule can be checked.
struct DoorRule {
    struct Frame { var time: Double; var box: CGRect?, far: Float?, eyes: Double? }
    enum Say: Equatable { case nobody, looking, blink, stranger, open, lock }
    /// How near a face has to be, whether it has to blink, and how many strangers it takes until macOS locks.
    let limit: Float, move: Bool, most: Int
    private(set) var good = 0, tries = 0
    private var bad = 0, last: Frame?, wide = 0.0, shut: Double?, blinked = false
    init(limit: Float, move: Bool, most: Int) { self.limit = limit; self.move = move; self.most = most }
    private mutating func fresh() { good = 0; bad = 0; wide = 0; shut = nil; blinked = false }
    mutating func see(_ f: Frame) -> Say {
        guard let b = f.box else { fresh(); last = nil; return .nobody }
        // Another face, or one that was out of sight, starts from nothing. So a photo can't borrow someone's blink.
        if let l = last, let a = l.box { if f.time - l.time > 0.8 || Self.same(a, b) < 0.25 { fresh() } }; last = f
        if let e = f.eyes, e > 0 {
            wide = max(wide * 0.995, e); if e < wide * 0.6 { if shut == nil { shut = f.time } } else if let s = shut, e > wide * 0.78 { if f.time - s < 1 { blinked = true }; shut = nil }
        }
        if let d = f.far, d >= 0 { if d <= limit { good += 1; bad = 0 } else { bad += 1; good = max(0, good - 2); if good == 0 { blinked = false } } }
        if bad >= 8 { bad = 0; tries += 1; return tries >= most ? .lock : .stranger }
        guard good >= 3 else { return bad > 3 ? .stranger : .looking }
        return !move || blinked ? .open : .blink
    }
    /// How much two boxes overlap, from 0 to 1.
    static func same(_ a: CGRect, _ b: CGRect) -> Double { let i = a.intersection(b); guard !i.isNull else { return 0 }; let s = i.width * i.height; return Double(s / (a.width * a.height + b.width * b.height - s)) }
    /// The second nearest of the faces kept, so one odd one can't let someone in.
    static func far(_ d: [Float]) -> Float? { let l = d.filter { $0 >= 0 }.sorted(); return l.count > 1 ? l[1] : l.first }
    /// Different people measure 0.035 and more. The limit follows how much your own face varies, and always stays well below that.
    static func limit(_ own: [Float]) -> Float { min(0.026, max(0.014, (own.max() ?? 0) * 1.5)) }
    /// How open an eye is: its height against its width.
    static func open(_ p: [CGPoint], _ box: CGSize) -> Double? { guard p.count > 3, let a = p.map(\.x).min(), let b = p.map(\.x).max(), let c = p.map(\.y).min(), let d = p.map(\.y).max(), b > a, box.width > 0 else { return nil }; return Double((d - c) * box.height / ((b - a) * box.width)) }
}

/// Your face as numbers. No picture is kept, and the numbers stay in this Mac's keychain.
struct FaceKey: Codable, Equatable {
    var prints: [Data], limit: Float
    static func read() -> FaceKey? { Secrets.read("face").flatMap { try? JSONDecoder().decode(FaceKey.self, from: $0) } }
    func far(_ p: Data) -> Float? { DoorRule.far(prints.map { onset_face_far($0, p) }) }
    /// How far each one is from its nearest neighbor.
    static func make(_ l: [Data]) -> FaceKey? {
        let own = l.indices.compactMap { i in l.indices.filter { $0 != i }.map { onset_face_far(l[i], l[$0]) }.filter { $0 >= 0 }.min() }; return own.count == l.count && l.count >= 6 ? FaceKey(prints: l, limit: DoorRule.limit(own)) : nil
    }
}

/// Watches for a face, only while it is asked to.
final class DoorEye: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    struct Look { var frame: DoorRule.Frame, print: Data?, yaw: Double, count: Int }
    let session = AVCaptureSession(); private let q = DispatchQueue(label: "app.cove.eye", qos: .userInitiated), out = AVCaptureVideoDataOutput()
    private var next = 0.0, turn = 0, tell: ((Look) -> Void)?; private(set) var on = false
    /// `then` is told on the main thread, about ten times a second. Says no when there is no camera to use.
    func start(_ then: @escaping (Look) -> Void, _ no: @escaping () -> Void) {
        guard !on else { return }; guard !Hush.on, onset_can_know_faces() else { no(); return }; on = true
        AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async {
            guard self.on else { return }
            // Never a phone's camera, which would have to be woken up first.
            guard ok, let d = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external], mediaType: .video, position: .unspecified).devices.first else { self.on = false; no(); return }
            self.q.async { self.tell = then; self.next = 0; self.open(d) }
        } }
    }
    private func open(_ d: AVCaptureDevice) {
        if session.inputs.isEmpty { session.beginConfiguration(); if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }; if let i = try? AVCaptureDeviceInput(device: d), session.canAddInput(i) { session.addInput(i) }; out.alwaysDiscardsLateVideoFrames = true; out.setSampleBufferDelegate(self, queue: q); if session.canAddOutput(out) { session.addOutput(out) }; session.commitConfiguration() }
        if !session.isRunning { session.startRunning() }
    }
    func stop() { guard on else { return }; on = false; q.async { self.tell = nil; if self.session.isRunning { self.session.stopRunning() } } }
    func captureOutput(_ o: AVCaptureOutput, didOutput s: CMSampleBuffer, from c: AVCaptureConnection) {
        let now = CACurrentMediaTime(); guard now >= next, let tell, let b = CMSampleBufferGetImageBuffer(s) else { return }; next = now + 0.085; turn += 1
        let l = Self.look(b, now, print: turn % 2 == 0); DispatchQueue.main.async { tell(l) }
    }
    static func look(_ b: CVPixelBuffer, _ now: Double, print: Bool) -> Look {
        let r = VNDetectFaceLandmarksRequest(); try? VNImageRequestHandler(cvPixelBuffer: b).perform([r]); let all = (r.results ?? []).filter { $0.confidence > 0.6 }
        guard let f = all.max(by: { $0.boundingBox.width < $1.boundingBox.width }), f.boundingBox.width > 0.1 else { return Look(frame: .init(time: now), print: nil, yaw: 0, count: 0) }
        let size = CGSize(width: f.boundingBox.width * CGFloat(CVPixelBufferGetWidth(b)), height: f.boundingBox.height * CGFloat(CVPixelBufferGetHeight(b))), yaw = f.yaw?.doubleValue ?? 0
        let eyes = [f.landmarks?.leftEye, f.landmarks?.rightEye].compactMap { $0.flatMap { DoorRule.open($0.normalizedPoints, size) } }
        // A face turned far away says too little about who it is.
        let p = print && abs(yaw) < 0.7 ? onset_face_print(nil, b, f) : nil
        return Look(frame: .init(time: now, box: f.boundingBox, far: nil, eyes: eyes.isEmpty ? nil : eyes.reduce(0, +) / Double(eyes.count)), print: p, yaw: yaw, count: all.count)
    }
}

/// A curtain of Onset's own over every display. It opens for your face, for Touch ID, or once macOS itself has let you in.
/// It never asks for a password: that button opens the real Lock Screen, and only macOS sees what is typed there.
final class FaceDoor: ObservableObject {
    static let shared = FaceDoor()
    enum Say: Equatable { case waiting, looking, nobody, blink, stranger, locking, opening }
    @Published private(set) var closed = false
    @Published private(set) var say = Say.waiting
    @Published private(set) var key: FaceKey?
    /// Rises to 1 as you are recognized.
    @Published private(set) var dawn = 0.0
    @Published private(set) var touch: LAContext?
    private var panels: [NSPanel] = [], sentry: Sentry?, watch: [(NotificationCenter, Any)] = [], idle: Timer?, beat: Timer?, eye = DoorEye(), rule = DoorRule(limit: 0, move: true, most: 5)
    private var since = 0.0, seen = 0.0, asked = false, started = false, cameraGone = false, locks = false
    private var set: EnergyPrefs.Door { Tools.shared.energy.door }
    static var touchReady: Bool { var e: NSError?; return LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e) }
    var usable: Bool { (set.face && key != nil) || Self.touchReady }

    // MARK: On and off

    func start() {
        guard !started else { return }; started = true
        // The keychain may have to ask, so it is read now and never behind the curtain.
        DispatchQueue.global(qos: .userInitiated).async { let k = FaceKey.read(); DispatchQueue.main.async { if self.started, self.key == nil { self.key = k } } }
        let d = DistributedNotificationCenter.default(), w = NSWorkspace.shared.notificationCenter, n = NotificationCenter.default
        func on(_ c: NotificationCenter, _ s: Notification.Name, _ f: @escaping () -> Void) { watch.append((c, c.addObserver(forName: s, object: nil, queue: .main) { _ in f() })) }
        on(d, .init("com.apple.screenIsLocked")) { [weak self] in self?.locks = true; self?.eye.stop(); self?.touch?.invalidate(); self?.touch = nil }
        on(d, .init("com.apple.screenIsUnlocked")) { [weak self] in guard let self, self.locks else { return }; self.locks = false; self.open(quick: true) }
        on(w, NSWorkspace.willSleepNotification) { [weak self] in if self?.closed == true { self?.lock() } }
        on(n, NSApplication.didChangeScreenParametersNotification) { [weak self] in if self?.closed == true { self?.cover() } }
        refresh()
    }
    /// If the curtain is closed while Onset is told to stop, macOS locks first.
    func stop() { started = false; idle?.invalidate(); idle = nil; watch.forEach { $0.0.removeObserver($0.1) }; watch = []; if closed { onset_lock_screen(); open(quick: true) }; key = nil }
    func refresh() {
        idle?.invalidate(); idle = nil; guard started, set.idle > 0 else { return }
        idle = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in guard let self, !self.closed, Self.still() >= Double(self.set.idle) * 60, !Self.watching() else { return }; self.close(quiet: true) }; idle?.tolerance = 3
    }
    /// Seconds since anyone touched this Mac.
    static func still() -> Double { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!) }
    /// Something keeps the display on, such as a film.
    private static func watching() -> Bool { var d: Unmanaged<CFDictionary>?; guard IOPMCopyAssertionsStatus(&d) == kIOReturnSuccess, let l = d?.takeRetainedValue() as? [String: Int] else { return false }; return (l[kIOPMAssertionTypePreventUserIdleDisplaySleep as String] ?? 0) > 0 }

    // MARK: The curtain

    func close(quiet: Bool = false) {
        guard started, !closed, !locks, !Cleaning.shared.on, !Hush.on else { return }; func no(_ s: String) { if !quiet { Banner.shared.show(s, symbol: "person.fill.viewfinder") } }
        guard AXIsProcessTrusted() else { if !quiet { KeyTap.ask() }; return }
        guard usable else { no("Add your face first, under Face curtain"); return }
        guard onset_can_lock(), let s = Sentry(["lock"]) else { no("This Mac can't close the curtain safely"); return }
        sentry = s; Input.shared.locked = true; draw()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { if self.closed, !Input.shared.running { self.open(quick: true); no("Allow Accessibility access first") } }
    }
    private func draw() {
        closed = true; say = .waiting; dawn = 0; asked = false; cameraGone = false; since = CACurrentMediaTime(); seen = since; rule = DoorRule(limit: key?.limit ?? 0, move: set.move, most: set.tries)
        cover(); NSApp.activate(ignoringOtherApps: true); NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableForceQuit, .disableSessionTermination, .disableHideApplication, .disableAppleMenu]
        beat = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in self?.tick() }
    }
    /// For the checks on spare Macs: closes and opens the curtain for real, without the camera, the keyboard lock or the guard. Says what went wrong, if anything did.
    func rehearse() -> String? {
        let pump = Snapshots.pump, before = NSApp.presentationOptions; draw(); pump(1.2); let shield = Int(CGShieldingWindowLevel())
        guard panels.count == NSScreen.screens.count, zip(panels, NSScreen.screens).allSatisfy({ $0.isVisible && $0.level.rawValue == shield && $0.frame == $1.frame }) else { open(quick: true); return "the curtain doesn't cover every display" }
        guard NSApp.presentationOptions.contains([.hideDock, .disableProcessSwitching]) else { open(quick: true); return "the Dock and app switching stay on" }
        act(.blink); pump(0.6); guard dawn == 0.75, say == .blink else { open(quick: true); return "the sun doesn't rise" }
        act(.open); pump(1.2); return closed || !panels.isEmpty || NSApp.presentationOptions != before ? "the curtain doesn't open again" : nil
    }
    /// One sheet for each display. The one with the pointer also has the words.
    private func cover() {
        let l = NSScreen.screens; while panels.count > l.count { panels.removeLast().orderOut(nil) }; let main = l.firstIndex { $0.frame.contains(NSEvent.mouseLocation) } ?? 0
        for (i, s) in l.enumerated() {
            let p: NSPanel = i < panels.count ? panels[i] : { let p = NotchPanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); p.isOpaque = true; p.backgroundColor = .black; p.hasShadow = false; p.isReleasedWhenClosed = false; p.hidesOnDeactivate = false; p.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel())); p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]; panels.append(p); return p }()
            p.contentView = NotchHost(rootView: Curtain(lead: i == main)); p.setFrame(s.frame, display: true); p.orderFrontRegardless(); if i == main { p.makeKey() }
        }
    }
    private func tick() {
        guard closed, !locks else { return }; let now = CACurrentMediaTime(), here = Self.still() < 1 && now - since > 2.5
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        if set.real > 0, now - since > Double(set.real) * 60, !asked { lock(); return }
        if here { seen = now; if !eye.on, set.face, key != nil, !cameraGone, say != .locking { look() }; if touch == nil, Self.touchReady { touch = LAContext() } }
        // Nobody for a while, so the camera goes off.
        else if eye.on, now - seen > 15 { eye.stop(); say = .waiting; dawn = 0 }
    }
    private func look() {
        say = .looking; guard let k = key else { return }
        eye.start({ [weak self] l in guard let self, self.closed, self.say != .locking, self.say != .opening else { return }; var f = l.frame; f.far = l.print.flatMap(k.far); self.act(self.rule.see(f)) }, { [weak self] in self?.cameraGone = true; self?.say = .waiting })
    }
    private func act(_ s: DoorRule.Say) {
        let n: Say; switch s { case .nobody: n = .nobody; case .looking: n = .looking; case .blink: n = .blink; case .stranger: n = .stranger; case .open: open(); return; case .lock: lock(); return }
        if n != say { withAnimation(.easeOut(duration: 0.25)) { say = n } }; let d = n == .blink ? 0.75 : Double(rule.good) / 4; if d != dawn { withAnimation(.easeOut(duration: 0.4)) { dawn = d } }
    }
    /// Touch ID, drawn by macOS inside the curtain.
    func press(_ c: LAContext) {
        c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "open the curtain") { ok, _ in DispatchQueue.main.async { guard self.closed, self.touch === c else { return }; if ok { self.open() } else { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { if self.touch === c { self.touch = nil } } } } }
    }
    /// Hands over to the real Lock Screen. The curtain stays until macOS says someone has signed in.
    func lock() {
        guard closed, !asked else { return }; asked = true; say = .locking; eye.stop(); touch?.invalidate(); touch = nil; onset_lock_screen()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { if self.closed, !self.locks { self.asked = false; self.say = .waiting; Onset.run("/usr/bin/pmset", ["displaysleepnow"]) } }
    }
    private func open(quick: Bool = false) {
        guard closed, say != .opening else { return }; say = .opening; beat?.invalidate(); beat = nil; eye.stop(); touch?.invalidate(); touch = nil; withAnimation(.easeOut(duration: 0.5)) { dawn = 1 }
        let end = { [self] in panels.forEach { $0.orderOut(nil); $0.contentView = nil }; panels = []; NSApp.presentationOptions = []; closed = false; say = .waiting; dawn = 0; asked = false; sentry?.dismiss(); sentry = nil; Input.shared.locked = false; NSApp.hide(nil); NSApp.unhideWithoutActivation() }
        if quick || Island.calm { end(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { NSAnimationContext.runAnimationGroup({ c in c.duration = 0.35; self.panels.forEach { $0.animator().alphaValue = 0 } }, completionHandler: end) }
    }

    // MARK: Your face

    @discardableResult func save(_ k: FaceKey) -> Bool { guard let d = try? JSONEncoder().encode(k), Secrets.write(d, "face") else { return false }; key = k; return true }
    func forget() { Secrets.write(nil, "face"); key = nil }
    /// For pictures only.
    func pose(_ s: Say, _ d: Double) { say = s; dawn = d }
}

/// A face between four corners, drawn here in one line weight on a grid of 100.
struct FaceLines: Shape {
    enum Part { case corners, face, check }
    /// `a` pulls the corners in, or opens the eyes. `b` joins the corners into a circle.
    var part: Part, a = 0.0, b = 0.0
    var animatableData: AnimatablePair<Double, Double> { get { .init(a, b) } set { a = newValue.first; b = newValue.second } }
    func path(in r: CGRect) -> Path {
        var p = Path(); let k = min(r.width, r.height) / 100
        switch part {
        case .corners:
            let e = 46 - a * 5, arm = 21 * (1 - b), c = 18 + (e - 18) * b, soft = c * (0.33 + 0.118 * b)
            for (sx, sy) in [(1.0, 1.0), (-1, 1), (-1, -1), (1, -1)] {
                func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: 50 - sx * x, y: 50 - sy * y) }
                p.move(to: at(e, min(arm, e - c))); p.addLine(to: at(e, e - c)); p.addCurve(to: at(e - c, e), control1: at(e, e - soft), control2: at(e - soft, e)); p.addLine(to: at(min(arm, e - c), e))
            }
        case .face:
            for x in [30.0, 70] { p.move(to: CGPoint(x: x, y: 39 - 5.5 * a)); p.addLine(to: CGPoint(x: x, y: 39 + 5.5 * a)) }
            p.move(to: CGPoint(x: 51.5, y: 35)); p.addLine(to: CGPoint(x: 51.5, y: 51)); p.addQuadCurve(to: CGPoint(x: 46, y: 56), control: CGPoint(x: 51.5, y: 56))
            p.move(to: CGPoint(x: 33, y: 67)); p.addCurve(to: CGPoint(x: 67, y: 67), control1: CGPoint(x: 41, y: 77.5), control2: CGPoint(x: 59, y: 77.5))
        case .check:
            p.move(to: CGPoint(x: 31, y: 52)); p.addLine(to: CGPoint(x: 44.5, y: 65)); p.addLine(to: CGPoint(x: 70, y: 37))
        }
        return p.applying(.init(scaleX: k, y: k)).applying(.init(translationX: r.midX - 50 * k, y: r.midY - 50 * k))
    }
}
/// The mark on the curtain. It breathes while it looks, blinks when you should, shakes for a stranger, and closes into a check when it knows you.
struct FaceMark: View {
    let say: FaceDoor.Say, size: Double
    @Environment(\.accessibilityReduceMotion) private var still
    private var pen: StrokeStyle { StrokeStyle(lineWidth: size * 0.058, lineCap: .round, lineJoin: .round) }
    private var known: Bool { say == .opening }
    var body: some View {
        ZStack {
            if say == .looking, !still { PhaseAnimator([0.15, 0.95]) { FaceLines(part: .corners, a: $0).stroke(style: pen) } animation: { _ in .easeInOut(duration: 0.75) } }
            else { FaceLines(part: .corners, a: known ? 0.9 : say == .blink ? 0.6 : 0, b: known ? 1 : 0).stroke(style: pen) }
            Group {
                if say == .blink, !still { PhaseAnimator([0, 1, 2]) { FaceLines(part: .face, a: $0 == 1 ? 0.04 : 1).stroke(style: pen) } animation: { $0 == 1 ? .easeIn(duration: 0.09).delay(0.9) : .easeOut(duration: 0.15) } }
                else { FaceLines(part: .face, a: 1).stroke(style: pen) }
            }.scaleEffect(known ? 0.72 : 1).opacity(known ? 0 : 1)
            FaceLines(part: .check).trim(from: 0, to: known ? 1 : 0).stroke(style: pen).animation(still ? nil : .easeOut(duration: 0.28).delay(0.14), value: known)
        }
        .frame(width: size, height: size).foregroundStyle(known ? Theme.accent : .white)
        .animation(still ? .easeOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.58), value: say)
        .keyframeAnimator(initialValue: 0.0, trigger: say == .stranger) { v, x in v.offset(x: say == .stranger && !still ? x * size * 0.09 : 0) } keyframes: { _ in KeyframeTrack { CubicKeyframe(1, duration: 0.07); CubicKeyframe(-1, duration: 0.09); CubicKeyframe(0.6, duration: 0.09); CubicKeyframe(-0.3, duration: 0.08); CubicKeyframe(0, duration: 0.08) } }
        .opacity(say == .waiting || say == .nobody ? 0.45 : say == .locking ? 0 : 1).animation(.easeOut(duration: 0.25), value: say).accessibilityHidden(true)
    }
}
/// Night over Onset's horizon. The sun comes up as it recognizes you.
struct Curtain: View {
    let lead: Bool
    @ObservedObject var d = FaceDoor.shared
    private var words: String {
        switch d.say {
        case .waiting: return "Move the pointer when you're back"
        case .looking: return "Looking for you"
        case .nobody: return "Come into view of the camera"
        case .blink: return "Now blink"
        case .stranger: return "This isn't a face Onset knows"
        case .locking: return "macOS is taking over"
        case .opening: return "Welcome back"
        }
    }
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, line = h * 0.7, sun = h * 0.13
            ZStack {
                LinearGradient(stops: [.init(color: Color(red: 0.012, green: 0.02, blue: 0.05), location: 0), .init(color: Color(red: 0.03, green: 0.07, blue: 0.16), location: 0.45), .init(color: Color(red: 0.07, green: 0.15, blue: 0.3), location: 0.7), .init(color: Color(red: 0.01, green: 0.015, blue: 0.03), location: 0.701)], startPoint: .top, endPoint: .bottom)
                Stars().opacity(1 - d.dawn * 0.8)
                EllipticalGradient(colors: [Theme.ember.opacity(0.75), Theme.ember.opacity(0.18), .clear], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5).frame(width: w * 1.1, height: h * 0.8).position(x: w / 2, y: line).opacity(0.22 + 0.78 * d.dawn).mask { Rectangle().frame(height: line).frame(maxHeight: .infinity, alignment: .top) }
                Circle().fill(LinearGradient(colors: [Color(red: 1, green: 0.86, blue: 0.66), Theme.ember], startPoint: .top, endPoint: .bottom)).frame(width: sun, height: sun).position(x: w / 2, y: line + sun * 0.56 - sun * 1.15 * d.dawn).mask { Rectangle().frame(height: line).frame(maxHeight: .infinity, alignment: .top) }
                Rectangle().fill(LinearGradient(colors: [.clear, Theme.accent, .white.opacity(0.9), Theme.accent, .clear], startPoint: .leading, endPoint: .trailing)).frame(width: w, height: 1.5).position(x: w / 2, y: line).opacity(0.5 + 0.5 * d.dawn)
                if lead {
                    TimelineView(.everyMinute) { c in VStack(spacing: 2) { Text(c.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute()).font(.system(size: h * 0.105, weight: .semibold).width(.expanded)).monospacedDigit(); Text(c.date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: h * 0.02, weight: .medium)).opacity(0.75) } }.position(x: w / 2, y: h * 0.27)
                    FaceMark(say: d.say, size: h * 0.165).position(x: w / 2, y: h * 0.457)
                    VStack(spacing: 18) {
                        Text(words).font(.system(size: 17, weight: .semibold)).contentTransition(.opacity).id(words).transition(.opacity)
                        HStack(spacing: 22) {
                            if let t = d.touch { TouchPad(context: t).frame(width: 34, height: 34).id(ObjectIdentifier(t)).accessibilityLabel("Touch ID") }
                            Button("Use your password") { d.lock() }.buttonStyle(.plain).font(.system(size: 13, weight: .medium)).padding(.horizontal, 16).frame(height: 32).background(.white.opacity(0.13), in: Capsule()).help("Opens the Mac's own Lock Screen")
                        }.opacity(d.say == .opening || d.say == .locking ? 0 : 1)
                    }.position(x: w / 2, y: line + (h - line) * 0.45)
                }
            }.foregroundStyle(.white)
        }.background(.black).environment(\.colorScheme, .dark).ignoresSafeArea()
    }
}
/// The same quiet stars every time.
private struct Stars: View {
    var body: some View {
        Canvas { c, z in var s: UInt64 = 7; func r() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(1 << 31) }
            for _ in 0..<150 { let x = r() * z.width, y = pow(r(), 1.5) * z.height * 0.62, d = 0.8 + r() * 1.5; c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(.white.opacity(0.12 + r() * 0.5))) } }.accessibilityHidden(true)
    }
}
private struct TouchPad: NSViewRepresentable {
    let context: LAContext
    func makeNSView(context c: Context) -> LAAuthenticationView { let v = LAAuthenticationView(context: context, controlSize: .large); DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak v] in if v?.window != nil { FaceDoor.shared.press(context) } }; return v }
    func updateNSView(_ v: LAAuthenticationView, context: Context) {}
}

// MARK: Adding your face

/// Takes in your face from a few sides, or shows whether it knows you.
final class FaceStudy: ObservableObject {
    enum Part: Equatable { case straight, left, right, done, trying(DoorRule.Say), failed(String) }
    @Published private(set) var part = Part.straight
    @Published private(set) var share = 0.0
    @Published private(set) var here = false
    let eye = DoorEye(); private var got: [Data] = [], step = 0, rule = DoorRule(limit: 0, move: true, most: 99), at = 0.0
    static let each = [6, 4, 4]
    func add() { got = []; step = 0; share = 0; part = .straight; run { [weak self] in self?.learn($0) } }
    func test() { guard let k = FaceDoor.shared.key else { return }; rule = DoorRule(limit: k.limit, move: Tools.shared.energy.door.move, most: 9999); part = .trying(.looking); run { [weak self] l in var f = l.frame; f.far = l.print.flatMap(k.far); guard let self, self.part != .trying(.open) else { return }; let s = self.rule.see(f); self.here = l.count > 0; if self.part != .trying(s) { self.part = .trying(s) }; if s == .open { self.eye.stop() } } }
    private func run(_ f: @escaping (DoorEye.Look) -> Void) { eye.stop(); eye.start(f) { [weak self] in self?.part = .failed(onset_can_know_faces() ? "Onset can't use a camera. Allow it in System Settings, or connect one." : "This version of macOS no longer lets apps compare faces. Touch ID still works.") } }
    func stop() { eye.stop() }
    private func learn(_ l: DoorEye.Look) {
        here = l.count == 1; guard l.count == 1, let p = l.print, let b = l.frame.box, b.width > 0.16, l.frame.time - at > 0.25 else { return }
        // Seen by the camera, turning one way or the other. Which is which doesn't matter, only that they differ.
        let ok = step == 0 ? abs(l.yaw) < 0.2 : step == 1 ? abs(l.yaw) > 0.2 : abs(l.yaw) > 0.2 && (l.yaw < 0) != turned; guard ok else { return }; if step == 1 { turned = l.yaw < 0 }
        // The second half must be the same person.
        if let far = DoorRule.far(got.map { onset_face_far($0, p) }), got.count > 2, far > 0.034 { return }
        at = l.frame.time; got.append(p); let all = Self.each.reduce(0, +); withAnimation(.easeOut(duration: 0.2)) { share = Double(got.count) / Double(all) }
        if got.count >= Self.each[...step].reduce(0, +) { step += 1; if step < Self.each.count { part = step == 1 ? .left : .right } else { finish() } }
    }
    private var turned = false
    private func finish() { eye.stop(); part = FaceKey.make(got).map { FaceDoor.shared.save($0) } == true ? .done : .failed("That didn't work. Try again with more light on your face."); got = [] }
    /// For pictures only.
    func pose(_ p: Part, _ s: Double) { part = p; share = s; here = true }
}
private struct EyeLayer: NSViewRepresentable {
    let session: AVCaptureSession
    func makeNSView(context: Context) -> NSView { let v = NSView(), l = AVCaptureVideoPreviewLayer(session: session); l.videoGravity = .resizeAspectFill; v.layer = l; v.wantsLayer = true; return v }
    func updateNSView(_ v: NSView, context: Context) { if let c = (v.layer as? AVCaptureVideoPreviewLayer)?.connection, c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = true } }
}
struct FaceAdd: View {
    @ObservedObject var s: FaceStudy
    let trying: Bool, close: () -> Void
    private var words: (String, String) {
        switch s.part {
        case .straight: return s.here ? ("Look at the camera", "Hold still for a moment.") : ("Come into view", "Only one person, with light on your face.")
        case .left: return ("Turn your head a little", "To either side. Keep your eyes open.")
        case .right: return ("Now to the other side", "Almost done.")
        case .done: return ("Onset knows your face", "Numbers that describe it are in this Mac's keychain. No picture was kept.")
        case .failed(let w): return ("No face was added", w)
        case .trying(let v): switch v { case .open: return ("That's you", "The curtain would open now."); case .blink: return ("That's you", "Now blink, so it isn't a photo."); case .stranger, .lock: return ("Not a match", "This face would keep the curtain closed."); case .nobody: return ("Come into view", "Only one person, with light on your face."); case .looking: return ("Looking for you", "Look at the camera.") }
        }
    }
    var body: some View {
        let over = s.part == .done || { if case .failed = s.part { return true }; return s.part == .trying(.open) }()
        VStack(spacing: 18) {
            ZStack {
                if over { Circle().fill({ if case .failed = s.part { return AnyShapeStyle(Theme.ember) }; return AnyShapeStyle(Hue.tools.fill) }()).overlay { Image(systemName: { if case .failed = s.part { return "exclamationmark" }; return "checkmark" }()).font(.system(size: 54, weight: .semibold)).foregroundStyle(.white) } } else { Circle().fill(.black); EyeLayer(session: s.eye.session).clipShape(Circle()) }
                Circle().stroke(Color.primary.opacity(0.1), lineWidth: 5).padding(-9)
                Circle().trim(from: 0, to: trying ? (s.part == .trying(.blink) ? 0.75 : s.part == .trying(.open) ? 1 : 0) : s.share).stroke(LinearGradient(colors: [Theme.accent, Theme.ember], startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90)).padding(-9).animation(.easeOut(duration: 0.25), value: s.part)
            }.frame(width: 200, height: 200).padding(.top, 14)
            VStack(spacing: 5) { Text(words.0).font(.system(size: 18, weight: .semibold)); Text(words.1).font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }.frame(minHeight: 62, alignment: .top)
            HStack { if over { Button("Again") { trying ? s.test() : s.add() } }; Button(over ? "Done" : "Cancel", action: close).keyboardShortcut(over ? .defaultAction : .cancelAction) }
        }.padding(28).frame(width: 360).onAppear { if !Hush.on { trying ? s.test() : s.add() } }.onDisappear { s.stop() }
    }
}
struct DoorOptions: View {
    @ObservedObject var t = Tools.shared
    @ObservedObject var d = FaceDoor.shared
    @StateObject private var study = FaceStudy()
    @State private var sheet: Bool?
    private func small(_ s: String) -> some View { Text(s).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    private func pick(_ n: String, _ v: Binding<Int>, _ l: [Int], _ say: @escaping (Int) -> String) -> some View { HStack { Text(n).font(.system(size: 12.5)); Spacer(); Picker(n, selection: v) { ForEach(l, id: \.self) { Text(say($0)).tag($0) } }.labelsHidden().frame(width: 150, alignment: .trailing).controlSize(.small) } }
    var body: some View {
        HStack { label("Your face", !onset_can_know_faces() ? "Not on this version of macOS. Touch ID still works" : d.key == nil ? "Not added yet" : "Added. Kept as numbers in this Mac's keychain"); Spacer()
            if d.key != nil { Button("Try it") { sheet = true }; Button("Delete") { d.forget() } }; if onset_can_know_faces() { Button(d.key == nil ? "Add your face…" : "Add again…") { sheet = false } } }.controlSize(.small)
            .sheet(isPresented: Binding(get: { sheet != nil }, set: { if !$0 { sheet = nil } })) { FaceAdd(s: study, trying: sheet == true) { sheet = nil } }
        Toggle(isOn: $t.energy.door.face) { label("Open for your face", "The camera looks only when someone moves the pointer or presses a key") }
        Toggle(isOn: $t.energy.door.move) { label("Wait for a blink", "So a photo of you doesn't open it") }
        pick("Close it by itself", $t.energy.door.idle, [0, 1, 2, 5, 10, 15, 30]) { $0 == 0 ? "Never" : "After \($0) min" }
        pick("Then lock the Mac", $t.energy.door.real, [0, 1, 5, 15, 30, 60]) { $0 == 0 ? "Never" : "After \($0) min more" }
        pick("Faces it doesn't know", $t.energy.door.tries, [3, 5, 10]) { "Lock after \($0)" }
        HStack { Button("Close the curtain now") { d.close() }.controlSize(.small).disabled(!d.usable); Spacer() }
        small("Good for a short break. It isn't the Mac's own lock, and the camera sees no depth, so don't count on it against someone who wants in. macOS lets no app open its Lock Screen without your password, so Onset leaves that one alone. The password button takes you there. If Onset stops while the curtain is closed, the Mac locks.")
    }
}
