import AppKit
import AVFoundation
import CoreImage
import LocalAuthentication
import SwiftUI
import Vision

// Finding, lining up and comparing faces, and telling a face from a photo, come from glance by Jonathan Zhou (Sources/Glance, MIT).

/// Your face as numbers. No picture is kept, and the numbers stay in this Mac's keychain.
struct FaceKey: Codable, Equatable {
    /// Each is 128 numbers. How alike two faces are goes from -1 to 1.
    var prints: [Data], limit: Float
    /// Looks picked up later, each time it knew you although you looked a little different: a beard, glasses, evening light.
    var late: [Data]?
    enum Match { case yes, unsure, no }
    /// Measured on about 100 faces in the photos that come with macOS: one person in different photos scores 0.69 to 0.95, two adults rarely 0.4, and children who look like siblings up to 0.59.
    /// OpenCV's own limit of 0.363 would let those in. Below `other` it is surely someone else.
    static let lowest: Float = 0.6, highest: Float = 0.68, other: Float = 0.35
    static let name = "face3"
    static func read() -> FaceKey? { Secrets.read(name).flatMap { try? JSONDecoder().decode(FaceKey.self, from: $0) }.map { FaceKey(prints: $0.prints, limit: min(highest, max(lowest, $0.limit)), late: $0.late) } }
    static func pack(_ l: [Float]) -> Data { l.withUnsafeBytes { Data($0) } }
    static func numbers(_ d: Data) -> [Float] { let n = d.count / 4; return [Float](unsafeUninitializedCapacity: n) { b, c in d.copyBytes(to: UnsafeMutableRawBufferPointer(b), count: n * 4); c = n } }
    static func alike(_ a: Data, _ b: Data) -> Float {
        let x = numbers(a), y = numbers(b); guard x.count == y.count, !x.isEmpty else { return -1 }; var t: Float = 0, p: Float = 0, q: Float = 0
        for i in x.indices { t += x[i] * y[i]; p += x[i] * x[i]; q += y[i] * y[i] }; let l = (p * q).squareRoot(); return l > 0 && l.isFinite ? t / l : -1
    }
    /// The middle of the looks you added yourself.
    var middle: Data { let l = prints.map(Self.numbers); guard let n = l.first?.count, l.allSatisfy({ $0.count == n }) else { return Data() }; return Self.pack((0..<n).map { i in l.reduce(0) { $0 + $1[i] } }) }
    /// The nearest look, and the middle of them all. Both have to fit, so one odd look can't let someone in.
    func near(_ p: Data) -> Float { let best = (prints + (late ?? [])).map { Self.alike($0, p) }.max() ?? -1; return min(best, max(Self.alike(middle, p), -1)) }
    func match(_ near: Float) -> Match { near >= limit ? .yes : near < Self.other ? .no : .unsure }
    static func limit(_ own: [Float]) -> Float { min(highest, max(lowest, (own.min() ?? 0) * 0.8)) }
    /// How alike each look is to its nearest neighbor says how strict it can be.
    static func make(_ l: [Data], _ alike: (Data, Data) -> Float = { FaceKey.alike($0, $1) }) -> FaceKey? {
        guard l.count >= 6 else { return nil }; let own = l.indices.compactMap { i in l.indices.filter { $0 != i }.map { alike(l[i], l[$0]) }.max() }; return own.allSatisfy { $0 > other } ? FaceKey(prints: l, limit: limit(own)) : nil
    }
    static let newer: Float = 0.8, most = 10
    /// Takes in a look that opened the Mac, if it says something new. It is held against the looks you added yourself and never against ones picked up later, so they can't wander off to someone else.
    func learning(_ p: Data, _ alike: (Data, Data) -> Float = { FaceKey.alike($0, $1) }) -> FaceKey? {
        guard let own = prints.map({ alike($0, p) }).max(), own >= limit, let n = (prints + (late ?? [])).map({ alike($0, p) }).max(), n < Self.newer else { return nil }
        var k = self; k.late = ((late ?? []) + [p]).suffix(Self.most); return k
    }
    /// The same person with glasses or in other light. The newest looks are kept when there are too many.
    func adding(_ l: [Data]) -> FaceKey? { Self.make(Array(prints.prefix(19)) + (prints.dropFirst(19) + l).suffix(18)) }
}

/// Decides whether the face in front of the camera is yours. It touches nothing itself, so every rule can be checked.
struct DoorRule {
    /// What keeps it from seeing well.
    enum Hint: Equatable { case closer, light }
    enum Say: Equatable { case nobody, looking, closer, light, blink, photo, stranger, open, lock }
    /// How many strangers it takes until macOS locks.
    let most: Int
    private(set) var good = 0, tries = 0
    private var odd: Double?, last: FaceSight.Look?, shown = false
    init(most: Int) { self.most = most }
    /// Two matches in a row. A stranger counts only after two seconds, so a turned head or a blurred picture is no failure.
    static let needed = 2, patience = 2.0
    mutating func see(_ f: FaceSight.Look) -> Say {
        guard let b = f.box else { good = 0; odd = nil; last = nil; shown = false; return .nobody }
        // Another face, or one that was out of sight, starts from nothing.
        if let l = last, let a = l.box, f.time - l.time > FaceSight.gone || Self.same(a, b) < 0.25 { good = 0; odd = nil; shown = false }; last = f
        if case .denied = f.proof { good = 0; odd = nil; return .photo }
        switch f.match {
        case .yes: good += 1; odd = nil; shown = false
        case .unsure: good = 0; odd = nil
        case .no: good = 0; let s = odd ?? f.time; odd = s; if f.time - s >= Self.patience { odd = nil; shown = true; tries += 1; return tries >= most ? .lock : .stranger }
        case nil: break
        }
        if f.match == .yes, good >= Self.needed { return f.proof.isConfirmed ? .open : .blink }
        if shown { return .stranger }
        return f.hint == .closer ? .closer : f.hint == .light ? .light : good >= Self.needed ? .blink : .looking
    }
    /// How much two boxes overlap, from 0 to 1.
    static func same(_ a: CGRect, _ b: CGRect) -> Double { let i = a.intersection(b); guard !i.isNull else { return 0 }; let s = i.width * i.height; return Double(s / (a.width * a.height + b.width * b.height - s)) }
}

/// Looks at one picture after another. It knows nothing of cameras, so it can be checked with any picture. Slow, so never on the main thread.
final class FaceSight {
    struct Look {
        var time: Double, box: CGRect?, print: Data?, near: Float?, match: FaceKey.Match?
        /// Whether it is a real face, as far as it can tell by now.
        var proof = LivenessDecision.pending
        var hint: DoorRule.Hint?, yaw: Float = 0, pitch: Float = 0
        init(time: Double, box: CGRect? = nil, print: Data? = nil, near: Float? = nil, match: FaceKey.Match? = nil, proof: LivenessDecision = .pending, hint: DoorRule.Hint? = nil, yaw: Float = 0, pitch: Float = 0) { self.time = time; self.box = box; self.print = print; self.near = near; self.match = match; self.proof = proof; self.hint = hint; self.yaw = yaw; self.pitch = pitch }
    }
    /// A face may be missed for a moment. Longer than this and it has to prove itself again.
    static let gone = 0.35
    private let brain: FaceEmbedder?, key: FaceKey?, live = LivenessAnalyzer(); private var last: (box: CGRect, at: Double)?, denied: Double?, chances = 2
    /// Without a key it only learns.
    init(_ k: FaceKey?, careful: Bool) { key = k; brain = try? FaceEmbedder(); live.modeProvider = { careful ? .heavy : .light } }
    var ready: Bool { brain != nil }
    func see(_ f: CameraFrame, _ now: Double) -> Look {
        guard let brain, let all = try? FaceDetector.detectFaces(in: f.image), !all.isEmpty else { if let l = last, now - l.at > Self.gone { last = nil; live.reset() }; return Look(time: now) }
        guard let face = FaceRecognition.selectDominantFace(in: all, preferNear: last?.box) else { last = nil; live.reset(); return Look(time: now, box: FaceRecognition.largestFace(in: all)?.normalizedBoundingBox, hint: .closer) }
        let box = face.normalizedBoundingBox; if let l = last, now - l.at > Self.gone || DoorRule.same(l.box, box) < 0.25 { live.reset(); denied = nil }; last = (box, now)
        var o = Look(time: now, box: box, hint: (face.quality ?? 1) < 0.12 ? .light : nil, yaw: face.yaw ?? 0, pitch: face.pitch ?? 0)
        guard let r = try? FaceRecognition.recognize(face, in: f.image, with: brain) else { return o }
        // Without the eyes, nose and mouth it can't be lined up, and says too little about who it is. From the side, everyone looks alike.
        if r.alignmentTier == .fivePoint, abs(o.yaw) < 0.8 { o.print = FaceKey.pack(r.embedding) }
        guard let key else { return o }
        if let p = o.print { let n = key.near(p); o.near = n; o.match = key.match(n); if o.match == .yes { o.hint = nil } }
        // Someone else's blink never counts for you.
        if o.match == .no { live.reset(); return o }
        // Glare on glasses can look like a screen for a moment, so it gets two more chances.
        if let d = denied { if now - d > 2.5, chances > 0 { chances -= 1; denied = nil; live.reset() } else { o.proof = live.lastSnapshot.decision; return o } }
        let crop = CameraFrames.renderCrop(from: f, imageRect: face.boundingBox)
        o.proof = live.observe(LivenessFeatureExtractor.extract(from: r, frame: f.image, faceCrop: crop, timestamp: Date(timeIntervalSinceReferenceDate: now))).decision
        if o.proof.isDenied { denied = now }; return o
    }
}

/// Watches for a face, only while it is asked to.
/// The camera is opened on one thread and each picture is looked at on another, which always takes the newest and lets the rest go. The main thread only hears what was seen.
final class DoorEye: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession(); private let gate = DispatchQueue(label: "app.cove.eye", qos: .userInitiated), work = DispatchQueue(label: "app.cove.eye.look", qos: .userInitiated), out = AVCaptureVideoDataOutput()
    // The main thread's.
    private(set) var on = false
    private var round = 0, tell: ((FaceSight.Look) -> Void)?, no: (() -> Void)?, heard: Double?, fixes = 0, ears: [NSObjectProtocol] = []
    // The queue `work`'s.
    private var sight: FaceSight?, mine = 0, count: UInt64 = 0
    private lazy var ink = CameraFrames.makeBackgroundCIContext()
    // The queue `gate`'s.
    private var stale = false
    /// Whether this copy of Onset can tell faces apart.
    static let ready = FaceEmbedder.modelURL != nil

    /// `then` is told on the main thread. With a key, each face comes already compared to it. Says no when there is no camera to use.
    func start(_ k: FaceKey? = nil, careful: Bool = false, _ then: @escaping (FaceSight.Look) -> Void, _ no: @escaping () -> Void) {
        guard !on else { return }; guard !Hush.on, Self.ready else { no(); return }; on = true; round += 1; let r = round; tell = then; self.no = no; fixes = 0; heard = nil
        // The numbers are made ready while the camera starts.
        work.async { self.mine = r; self.sight = FaceSight(k, careful: careful) }
        AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async { guard self.on, self.round == r else { return }; if ok { self.listen(); self.open(r) } else { self.fail() } } }
    }
    func stop() {
        guard on else { return }; on = false; round += 1; tell = nil; no = nil; ears.forEach { NotificationCenter.default.removeObserver($0); NSWorkspace.shared.notificationCenter.removeObserver($0) }; ears = []
        work.async { self.sight = nil }; gate.async { if self.session.isRunning { self.session.stopRunning() } }
    }
    private func fail() { let n = no; stop(); n?() }
    /// Never a phone's camera, which would have to be woken up first.
    private static var camera: AVCaptureDevice? { AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external], mediaType: .video, position: .unspecified).devices.first { $0.isConnected && !$0.isSuspended } }
    private func open(_ r: Int, fresh: Bool = false) {
        heard = nil
        gate.async {
            let s = self.session, d = Self.camera; if fresh || self.stale || s.inputs.contains(where: { ($0 as? AVCaptureDeviceInput)?.device.isConnected == false }) { if s.isRunning { s.stopRunning() }; s.inputs.forEach(s.removeInput); self.stale = false }
            if s.inputs.isEmpty, let d {
                s.beginConfiguration(); if let i = try? AVCaptureDeviceInput(device: d), s.canAddInput(i) { s.addInput(i) }; s.sessionPreset = s.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high
                if s.outputs.isEmpty { self.out.alwaysDiscardsLateVideoFrames = true; self.out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]; self.out.setSampleBufferDelegate(self, queue: self.work); if s.canAddOutput(self.out) { s.addOutput(self.out) } }
                s.commitConfiguration()
            }
            // Starting takes a second on some Macs. If it was told to stop meanwhile, that is next in this queue.
            let has = !s.inputs.isEmpty; if has, !s.isRunning { s.startRunning() }
            DispatchQueue.main.async { guard self.on, self.round == r else { return }; self.heard = CACurrentMediaTime(); if !has, self.fixes >= 3 { self.fail() } else { self.mind(r, soon: !has) } }
        }
    }
    /// A camera can look fine and send nothing, for example after sleep. Then it is opened again, three times at most.
    private func mind(_ r: Int, soon: Bool = false) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard self.on, self.round == r, let h = self.heard else { return }; if !soon, CACurrentMediaTime() - h < 3 { self.mind(r); return }
            if self.fixes >= 3 { self.fail() } else { self.fixes += 1; self.open(r, fresh: true) }
        }
    }
    private func listen() {
        guard ears.isEmpty else { return }
        ears = [NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] _ in self?.heard = -1e9 },
                NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in guard let self else { return }; self.gate.async { self.stale = true; if self.session.isRunning { self.session.stopRunning() } } },
                NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in guard let self, self.heard != nil else { return }; self.fixes = 0; self.heard = -1e9 }]
    }
    func captureOutput(_ o: AVCaptureOutput, didOutput s: CMSampleBuffer, from c: AVCaptureConnection) {
        guard let sight, let b = CMSampleBufferGetImageBuffer(s) else { return }; let r = mine, now = CACurrentMediaTime(); count += 1; let n = count
        DispatchQueue.main.async { if self.round == r { self.heard = now; self.fixes = 0 } }
        guard let l = autoreleasepool(invoking: { CameraFrames.make(CIImage(cvPixelBuffer: b), id: n, ink).map { sight.see($0, now) } }) else { return }
        DispatchQueue.main.async { if self.on, self.round == r { self.tell?(l) } }
    }
}

/// The face Onset knows.
final class FaceDoor: ObservableObject {
    static let shared = FaceDoor()
    enum Say: Equatable { case waiting, looking, nobody, closer, light, blink, photo, stranger, opening
        init(_ s: DoorRule.Say) { switch s { case .nobody: self = .nobody; case .looking: self = .looking; case .closer: self = .closer; case .light: self = .light; case .blink: self = .blink; case .photo: self = .photo; case .stranger, .lock: self = .stranger; case .open: self = .opening } }
    }
    @Published private(set) var key: FaceKey?
    static var touchReady: Bool { var e: NSError?; return LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e) }
    private var asking: [(FaceKey?) -> Void] = [], loaded = false
    /// The face Onset keeps, if there is one. The keychain is asked once, away from the main thread.
    func known(_ then: @escaping (FaceKey?) -> Void) {
        if loaded || KeyTap.quiet || Hush.on { then(key); return }; asking.append(then); guard asking.count == 1 else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let k = FaceKey.read(), d = UserDefaults.standard
            // Faces saved up to 3.0.3 were numbers from macOS that nothing reads any more.
            if !d.bool(forKey: "face2.gone"), Secrets.write(nil, "face2") { d.set(true, forKey: "face2.gone") }
            DispatchQueue.main.async { self.loaded = true; if self.key == nil { self.key = k }; let l = self.asking; self.asking = []; l.forEach { $0(self.key) } }
        }
    }
    /// The keychain can take a moment, so it is written away from the main thread.
    func save(_ k: FaceKey, _ then: @escaping (Bool) -> Void = { _ in }) {
        DispatchQueue.global(qos: .userInitiated).async { let ok = (try? JSONEncoder().encode(k)).map { Secrets.write($0, FaceKey.name) } ?? false; DispatchQueue.main.async { if ok { self.key = k; self.loaded = true }; then(ok) } }
    }
    func forget() { key = nil; loaded = true; DispatchQueue.global(qos: .userInitiated).async { if !Secrets.write(nil, FaceKey.name) { DispatchQueue.main.async { Banner.shared.show("The keychain didn't delete your face. Try again", symbol: "exclamationmark.triangle") } } } }
    /// For pictures only.
    func pose(_ k: FaceKey?) { key = k; loaded = true }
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
/// The mark while Onset looks for you. The face turns gently from side to side, two rings spin around it once it knows you, and they settle into a circle with a check. A stranger gets a shake of the head.
struct FaceMark: View {
    let say: FaceDoor.Say, size: Double
    /// White on the dark scan and the Lock Screen, the color of the words on a page.
    var ink = Color.white
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var spin = 0.0
    @State private var rings = 0.0
    @State private var tick = 0.0
    @State private var sway = false
    private var pen: StrokeStyle { StrokeStyle(lineWidth: size * 0.056, lineCap: .round, lineJoin: .round) }
    private var known: Bool { say == .opening }
    private var seeking: Bool { say == .looking && !still }
    var body: some View {
        ZStack {
            FaceLines(part: .corners, a: known ? 0.9 : say == .blink ? 0.6 : 0, b: known ? 1 : 0).stroke(style: pen).scaleEffect(seeking && sway ? 0.93 : 1).opacity(known ? 1 - rings : 1)
            Group {
                if say == .blink, !still { PhaseAnimator([0, 1, 2]) { FaceLines(part: .face, a: $0 == 1 ? 0.04 : 1).stroke(style: pen) } animation: { $0 == 1 ? .easeIn(duration: 0.09).delay(0.9) : .easeOut(duration: 0.15) } }
                else { FaceLines(part: .face, a: 1).stroke(style: pen) }
            }.rotation3DEffect(.degrees(seeking ? sway ? 24 : -24 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6).offset(x: seeking ? (sway ? 1 : -1) * size * 0.025 : 0).scaleEffect(known ? 0.6 : 1).opacity(known ? 0 : 1)
            if known, !still { ForEach(0..<2, id: \.self) { i in Circle().stroke(style: pen).padding(size * 0.09).rotation3DEffect(.degrees(spin * (i == 0 ? 1 : -1)), axis: i == 0 ? (x: 0.55, y: 1, z: 0) : (x: 1, y: -0.45, z: 0), perspective: 0.35) }.opacity(rings) }
            FaceLines(part: .check).trim(from: 0, to: tick).stroke(style: pen).opacity(tick > 0 ? 1 : 0)
        }
        .frame(width: size, height: size).foregroundStyle(known ? Theme.accent : ink)
        .animation(still ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.72), value: say)
        .keyframeAnimator(initialValue: 0.0, trigger: say == .stranger) { v, x in v.offset(x: say == .stranger && !still ? x * size * 0.09 : 0) } keyframes: { _ in KeyframeTrack { CubicKeyframe(1, duration: 0.07); CubicKeyframe(-1, duration: 0.09); CubicKeyframe(0.6, duration: 0.09); CubicKeyframe(-0.3, duration: 0.08); CubicKeyframe(0, duration: 0.08) } }
        .opacity(say == .waiting || say == .nobody ? 0.45 : 1).animation(.easeOut(duration: 0.25), value: say).accessibilityHidden(true)
        .onAppear { move() }.onChange(of: say) { move() }
    }
    /// Snapshots get the end of each movement.
    private func move() {
        if known {
            guard tick == 0 else { return }; if still || Hush.on { tick = 1; return }
            withAnimation(.easeOut(duration: 0.1)) { rings = 1 }; withAnimation(.timingCurve(0.3, 0.1, 0.2, 1, duration: 0.62)) { spin = 360 }; withAnimation(.easeOut(duration: 0.24).delay(0.44)) { tick = 1 }
        } else { tick = 0; spin = 0; rings = 0; if seeking, !sway, !Hush.on { withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) { sway = true } } else if !seeking, sway { withAnimation(.easeOut(duration: 0.2)) { sway = false } } }
    }
}
/// The mark on the Lock Screen, with a word when there is something you can do.
struct FaceScan: View {
    let say: FaceDoor.Say
    static func word(_ s: FaceDoor.Say) -> String {
        switch s { case .waiting, .looking, .nobody, .opening: return ""; case .closer: return "Come closer"; case .light: return "Too dark"; case .blink: return "Blink or turn your head"; case .photo: return "Looks like a photo"; case .stranger: return "Not you?" }
    }
    var body: some View {
        VStack(spacing: 9) { FaceMark(say: say, size: 74); let w = Self.word(say); if !w.isEmpty { Text(w).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.85)).transition(.opacity) } }
            .accessibilityElement(children: .ignore).accessibilityLabel(say == .opening ? "Face recognized" : Self.word(say).isEmpty ? "Looking for your face" : Self.word(say))
    }
}
// MARK: Adding your face

/// Takes in your face from nine sides, or shows whether it knows you.
final class FaceStudy: ObservableObject {
    enum Part: Equatable { case straight, around, more, done, trying(DoorRule.Say), failed(String) }
    @Published private(set) var part = Part.straight
    @Published private(set) var share = 0.0
    /// Which of the eight sides are done, clockwise from the top.
    @Published private(set) var sides = [Bool](repeating: false, count: 8)
    @Published private(set) var here = false
    /// What would help right now.
    @Published private(set) var hint: DoorRule.Hint?
    let eye = DoorEye(); private var plan = Plan(), rule = DoorRule(most: 99)
    /// Which looks are wanted next: a few from the front, then two from each of eight sides, measured from how you hold your head. It touches nothing itself, so it can be checked.
    /// The distances are glance's. It always comes to an end once a face is in view: whoever can't turn that far needs to turn less as time goes by.
    struct Plan {
        static let front = 3, each = 2, enough = 9, extra = 8
        /// Looks added later must be of the person already known.
        var known: FaceKey?
        private(set) var got: [[Data]] = Array(repeating: [], count: 9), over = false
        private var from: (yaw: Float, pitch: Float) = (0, 0), at = -1e9, gain = 0.0, spot = CGPoint.zero, odd = 0
        var all: [Data] { got.flatMap { $0 } }
        var step: Int { known == nil && got[0].count < Self.front ? 0 : 1 }
        var sides: [Bool] { got.dropFirst().map { $0.count >= Self.each } }
        var share: Double {
            if over { return 1 }; if known != nil { return Double(got[0].count) / Double(Self.extra) }
            var n = min(Self.front, got[0].count); for g in got.dropFirst() { n += min(Self.each, g.count) }; return Double(n) / Double(Self.front + 8 * Self.each)
        }
        init(known: FaceKey? = nil) { self.known = known }
        mutating func see(_ l: FaceSight.Look, alike: (Data, Data) -> Float = { FaceKey.alike($0, $1) }) {
            let t = l.time; guard !over, let p = l.print, l.hint == nil, t - at > 0.12 else { return }
            // Someone else stepped in. After a while it is they who want to be added, so it starts again with them.
            if let d = (known?.prints ?? all).map({ alike($0, p) }).max(), d < FaceKey.other { odd += 1; if known == nil, odd > 8 { self = Plan() }; return }; odd = 0
            let moved = hypot(CGFloat(l.yaw) - spot.x, CGFloat(l.pitch) - spot.y) > 0.06; func take(_ i: Int) { got[i].append(p); at = t; gain = t; spot = CGPoint(x: CGFloat(l.yaw), y: CGFloat(l.pitch)) }
            if known != nil { if moved || t - at > 0.6 { take(0); over = got[0].count >= Self.extra }; return }
            if step == 0 { guard abs(l.yaw) < 0.35, abs(l.pitch) < 0.3 || t - at > 3 else { return }; let n = Float(got[0].count); from = ((from.yaw * n + l.yaw) / (n + 1), (from.pitch * n + l.pitch) / (n + 1)); take(0); return }
            // macOS counts a turn to the left and a nod down as more.
            let x = -(l.yaw - from.yaw) / 0.28, dy = l.pitch - from.pitch, y = -dy / (dy < 0 ? 0.17 : 0.2), far = hypot(x, y), wait = t - gain
            if abs(l.yaw) < 0.7, far >= Float(max(0.4, 1 - max(0, wait - 3) * 0.1)) {
                let to = (0..<8).filter { got[$0 + 1].count < Self.each }.map { i -> (Int, Float) in let a = Float(i) * .pi / 4; return (i, (x * sin(a) + y * cos(a)) / far) }.max { $0.1 < $1.1 }
                if let to, to.1 >= 0.82 { take(to.0 + 1) }
            } else if wait > 9, t - at > 0.6 { got[0].append(p); at = t }
            over = sides.allSatisfy { $0 } || wait > 9 && all.count >= Self.enough
        }
    }
    func add() { begin(Plan()) }
    /// Glasses, a beard, or other light.
    func more() { guard let k = FaceDoor.shared.key else { return }; begin(Plan(known: k)) }
    private func begin(_ p: Plan) { plan = p; share = 0; sides = p.sides; hint = nil; part = p.known == nil ? .straight : .more; run { [weak self] in self?.learn($0) } }
    func test() {
        guard let k = FaceDoor.shared.key else { return }; let c = Tools.shared.face.careful; rule = DoorRule(most: 9999); hint = nil; part = .trying(.looking)
        run(k, careful: c) { [weak self] l in guard let self, self.part != .trying(.open) else { return }; let s = self.rule.see(l); self.here = l.box != nil; if self.part != .trying(s) { self.part = .trying(s) }; if s == .open { self.eye.stop() } }
    }
    private func run(_ k: FaceKey? = nil, careful: Bool = false, _ f: @escaping (FaceSight.Look) -> Void) { eye.stop(); eye.start(k, careful: careful, f) { [weak self] in self?.part = .failed(DoorEye.ready ? "Onset can't use a camera. Allow it in System Settings, or connect one." : "A part of Onset is missing. Download it again.") } }
    func stop() { eye.stop() }
    private func learn(_ l: FaceSight.Look) {
        if here != (l.box != nil) { here = l.box != nil }; if hint != l.hint { hint = l.hint }; plan.see(l)
        if plan.share != share { withAnimation(.easeOut(duration: 0.2)) { share = plan.share; sides = plan.sides } }
        if plan.over { finish(); return }; if plan.known == nil { let p: Part = plan.step == 0 ? .straight : .around; if p != part { part = p } }
    }
    private func finish() {
        eye.stop(); let p = plan, bad = Part.failed("That didn't work. Try again with more light on your face."); plan = Plan()
        guard let k = p.known.map({ $0.adding(p.all) }) ?? FaceKey.make(p.all) else { part = bad; return }; FaceDoor.shared.save(k) { self.part = $0 ? .done : bad }
    }
    /// For pictures only.
    func pose(_ p: Part, _ s: Double) { part = p; share = s; sides = (0..<8).map { Double($0) < s * 8 }; here = true }
}
/// The camera's picture. It is turned into a mirror once and then left alone, because every change stops it for a moment.
private struct EyeLayer: NSViewRepresentable {
    let session: AVCaptureSession
    final class Glass: NSView {
        let film: AVCaptureVideoPreviewLayer; private var word: NSObjectProtocol?
        init(_ s: AVCaptureSession) {
            film = AVCaptureVideoPreviewLayer(session: s); super.init(frame: .zero); film.videoGravity = .resizeAspectFill; layer = film; wantsLayer = true; mirror()
            word = NotificationCenter.default.addObserver(forName: AVCaptureSession.didStartRunningNotification, object: s, queue: .main) { [weak self] _ in self?.mirror() }
        }
        required init?(coder: NSCoder) { nil }
        deinit { word.map(NotificationCenter.default.removeObserver) }
        private func mirror() { guard let c = film.connection, c.isVideoMirroringSupported, c.automaticallyAdjustsVideoMirroring || !c.isVideoMirrored else { return }; c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = true }
    }
    func makeNSView(context: Context) -> Glass { Glass(session) }
    func updateNSView(_ v: Glass, context: Context) {}
}
struct FaceAdd: View {
    @ObservedObject var s: FaceStudy
    let what: What, close: () -> Void
    enum What { case new, more, trying }
    private var trying: Bool { what == .trying }
    private func go() { switch what { case .new: s.add(); case .more: s.more(); case .trying: s.test() } }
    private var words: (String, String) {
        let learning: Bool = { switch s.part { case .done, .failed, .trying: return false; default: return true } }()
        if learning { switch s.hint { case .closer: return ("Come a little closer", "Your face is too small in the picture."); case .light: return ("More light on your face", "Turn toward a window or a lamp."); case nil: if !s.here { return ("Come into view", "Only one person, with light on your face.") } } }
        switch s.part {
        case .straight: return ("Look at the camera", "Hold still for a moment.")
        case .around: return ("Move your head around slowly", "Like drawing a circle with your nose, until the ring is full.")
        case .more: return ("Look at the camera", "Put your glasses on, or sit in the other light, and move your head a little.")
        case .done: return ("Onset knows your face", "Numbers that describe it are in this Mac's keychain. No picture was kept.")
        case .failed(let w): return ("No face was added", w)
        case .trying(let v): switch v { case .open: return ("That's you", "This is how fast it knows you."); case .blink: return ("That's you", "Now blink, or turn your head a little, so it isn't a photo."); case .photo: return ("Looks like a photo", "There is glare or a screen around the face. Try again in other light."); case .closer: return ("Come a little closer", "Your face is too small in the picture."); case .light: return ("More light on your face", "Turn toward a window or a lamp."); case .stranger, .lock: return ("Not a match", "This isn't the face you added."); case .nobody: return ("Come into view", "Only one person, with light on your face."); case .looking: return ("Looking for you", "Look at the camera.") }
        }
    }
    var body: some View {
        let over = s.part == .done || { if case .failed = s.part { return true }; return s.part == .trying(.open) }()
        VStack(spacing: 18) {
            ZStack {
                if over { Circle().fill({ if case .failed = s.part { return AnyShapeStyle(Theme.ember) }; return AnyShapeStyle(Hue.tools.fill) }()).overlay { Image(systemName: { if case .failed = s.part { return "exclamationmark" }; return "checkmark" }()).font(.system(size: 54, weight: .semibold)).foregroundStyle(Theme.paper) } } else { Circle().fill(.black); EyeLayer(session: s.eye.session).clipShape(Circle()) }
                Circle().stroke(Color.primary.opacity(0.1), lineWidth: 5).padding(-9)
                if s.part == .around { ForEach(0..<8, id: \.self) { i in Circle().trim(from: 0.012, to: 0.113).stroke(s.sides[i] ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.primary.opacity(0.14)), style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(Double(i) * 45 - 112.5)).padding(-9) }.animation(.easeOut(duration: 0.25), value: s.sides) }
                else { Circle().trim(from: 0, to: trying ? ({ switch s.part { case .trying(.blink): return 0.75; case .trying(.open): return 1; default: return 0 } }()) : s.part == .straight ? 0 : s.share).stroke(LinearGradient(colors: [Theme.accent, Theme.ember], startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90)).padding(-9).animation(.easeOut(duration: 0.25), value: s.part) }
            }.frame(width: 200, height: 200).padding(.top, 14)
            VStack(spacing: 5) { Text(words.0).font(.system(size: 18, weight: .semibold)); Text(words.1).font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }.frame(minHeight: 62, alignment: .top)
            HStack { if over { Button("Again") { go() } }; Button(over ? "Done" : "Cancel", action: close).keyboardShortcut(over ? .defaultAction : .cancelAction) }
        }.padding(28).frame(width: 360).onAppear { if !Hush.on { go() } }.onDisappear { s.stop() }
    }
}
