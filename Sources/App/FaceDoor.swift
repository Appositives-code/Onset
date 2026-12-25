import AppKit
import AVFoundation
import IOKit.pwr_mgt
import LocalAuthentication
import LocalAuthenticationEmbeddedUI
import SwiftUI
import Vision

/// Where the features of one face are, in pixels from the bottom left.
struct FaceMarks: Equatable {
    var eyes: [[CGPoint]], mouth: [CGPoint], nose: CGPoint
    init(eyes: [[CGPoint]], mouth: [CGPoint], nose: CGPoint) { self.eyes = eyes; self.mouth = mouth; self.nose = nose }
    init?(_ f: VNFaceObservation, _ z: CGSize) {
        guard let m = f.landmarks, let l = m.leftEye, let r = m.rightEye, let o = m.outerLips, let n = m.noseCrest, l.pointCount > 3, r.pointCount > 3, o.pointCount > 3, let tip = n.pointsInImage(imageSize: z).last else { return nil }
        self.init(eyes: [l.pointsInImage(imageSize: z), r.pointsInImage(imageSize: z)], mouth: o.pointsInImage(imageSize: z), nose: tip)
    }
    private static func ends(_ p: [CGPoint]) -> [CGPoint] { guard let a = p.min(by: { $0.x < $1.x }), let b = p.max(by: { $0.x < $1.x }) else { return [] }; return [a, b] }
    private static func middle(_ p: [CGPoint]) -> CGPoint { let n = CGFloat(max(1, p.count)); return CGPoint(x: p.reduce(0) { $0 + $1.x } / n, y: p.reduce(0) { $0 + $1.y } / n) }
    /// The distance between the eyes. Everything else is measured against it.
    var gap: Double { let a = Self.middle(eyes[0]), b = Self.middle(eyes[1]); return max(1, Double(hypot(a.x - b.x, a.y - b.y))) }
    /// A spot that stays put when the eyes close.
    var hold: CGPoint { Self.middle(Self.ends(mouth) + [nose]) }
    /// How open the eyes are: their height against their width.
    var open: Double { eyes.map { p in let e = Self.ends(p); guard e.count == 2, let c = p.map(\.y).min(), let d = p.map(\.y).max(), e[1].x > e[0].x else { return 0 }; return Double((d - c) / (e[1].x - e[0].x)) }.reduce(0, +) / Double(max(1, eyes.count)) }
    /// How far the tip of the nose is from where it would be if this were a flat picture, tilted any way you like. The corners of the eyes and the mouth say how a flat picture would lie.
    func relief(from s: FaceMarks) -> Double? {
        let a = s.eyes.flatMap(Self.ends) + Self.ends(s.mouth), b = eyes.flatMap(Self.ends) + Self.ends(mouth); guard a.count == 6, b.count == 6 else { return nil }
        let ma = Self.middle(a), mb = Self.middle(b); var xx = 0.0, xy = 0.0, yy = 0.0, ux = 0.0, uy = 0.0
        for (p, q) in zip(a, b) { let x = Double(p.x - ma.x), y = Double(p.y - ma.y), u = Double(q.x - mb.x); xx += x * x; xy += x * y; yy += y * y; ux += u * x; uy += u * y }
        let d = xx * yy - xy * xy; guard abs(d) > 1e-6 * xx * yy, d != 0 else { return nil }; let k = (ux * yy - uy * xy) / d, l = (uy * xx - ux * xy) / d
        return (Double(nose.x - mb.x) - k * Double(s.nose.x - ma.x) - l * Double(s.nose.y - ma.y)) / gap
    }
}

/// Decides whether the face in front of the camera opens the curtain. It touches nothing itself, so every rule can be checked.
struct DoorRule {
    struct Frame {
        var time: Double, box: CGRect?, far: Float?
        /// How much light and dark there is inside each eye. A lid has almost none.
        var lit: [Double] = [], bright: Double?, yaw: Double?, marks: FaceMarks?, hint: Hint?
        init(time: Double, box: CGRect? = nil, far: Float? = nil, lit: [Double] = [], bright: Double? = nil, yaw: Double? = nil, marks: FaceMarks? = nil, hint: Hint? = nil) { self.time = time; self.box = box; self.far = far; self.lit = lit; self.bright = bright; self.yaw = yaw; self.marks = marks; self.hint = hint }
    }
    /// What keeps it from seeing well.
    enum Hint: Equatable { case crowd, closer, light }
    enum Say: Equatable { case nobody, looking, crowd, closer, light, blink, turn(left: Bool), stranger, open, lock }
    /// How near a face has to be, whether it has to blink, whether it has to turn as well, and how many strangers it takes until macOS locks.
    let limit: Float, move: Bool, strict: Bool, left: Bool, most: Int
    private(set) var good = 0, tries = 0
    /// Matches since the blink, so the eyes that closed and the face that was compared are surely the same.
    private(set) var after = 0
    private(set) var blinked = false, turned = false
    private var bad = 0, vague = 0, last: Frame?, wide: [Double] = [], open = 0.0, shut: Double?, calm: [Still] = [], straight: (m: FaceMarks, yaw: Double)?, deep = 0
    init(limit: Float, move: Bool, strict: Bool = false, left: Bool = .random(), most: Int) { self.limit = limit; self.move = move; self.strict = strict; self.left = left; self.most = most }
    /// Four matches in a row. One miss starts the count over.
    static let needed = 4, sure = 2
    /// Between a match and this it can't tell, so it neither opens nor counts a stranger.
    static let other: Float = 0.032
    private mutating func fresh() { good = 0; bad = 0; vague = 0; unproven() }
    private mutating func unproven() { wide = []; open = 0; shut = nil; calm = []; blinked = false; after = 0; turned = false; straight = nil; deep = 0 }
    mutating func see(_ f: Frame) -> Say {
        if f.hint == .crowd { fresh(); last = nil; return .crowd }
        guard let b = f.box else { fresh(); last = nil; return .nobody }
        // Another face, or one that was out of sight, starts from nothing. So a photo can't borrow someone's blink.
        if let l = last, let a = l.box, f.time - l.time > 0.8 || Self.same(a, b) < 0.25 { fresh() }; last = f
        blink(f); turn(f)
        // Closed eyes make a face harder to compare, so that moment doesn't count either way.
        if let d = f.far, d >= 0, shut == nil { if d <= limit { good += 1; bad = 0; vague = 0; if blinked { after += 1 } } else { good = 0; after = 0; if d > max(limit, Self.other) { bad += 1; vague = 0; unproven() } else { vague += 1 } } }
        if bad >= 8 { bad = 0; tries += 1; return tries >= most ? .lock : .stranger }
        guard good >= Self.needed else { return bad > 3 ? .stranger : good == 0 ? f.hint == .closer ? .closer : f.hint == .light || vague > 3 ? .light : .looking : .looking }
        if !move { return .open }
        if !blinked { return .blink }; if strict, !turned { return .turn(left: left) }
        return after >= Self.sure ? .open : .looking
    }
    /// The light and dark inside both eyes goes away and comes back within a moment. The face has to hold still before, and be where it was after. A photo that is swung about changes slowly, and its size changes with it. A light that flickers changes the whole face.
    private mutating func blink(_ f: Frame) {
        guard let m = f.marks, !f.lit.isEmpty else { return }
        if wide.count != f.lit.count { wide = f.lit; calm = [] }; wide = zip(wide, f.lit).map { max($0 * 0.985, $1) }; open = max(open * 0.99, m.open)
        let each = zip(f.lit, wide).map { $0 / max(0.05, $1) }, k = each.reduce(0, +) / Double(each.count), up = m.open / max(0.01, open), now = Still(time: f.time, gap: m.gap, spot: m.hold, bright: f.bright ?? 100)
        if let s = shut {
            if f.time - s > 0.6 { shut = nil; calm = [] }
            else if k > 0.7, up > 0.93 { if let c = calm.last, c.near(now) { blinked = true }; shut = nil; calm = [] }
        } else if k < 0.5, each.allSatisfy({ $0 < 0.65 }), up < 0.93, (wide.min() ?? 0) > 0.35 {
            let c = calm.filter { f.time - $0.time < 0.6 }; if c.count >= 3, let l = c.last, f.time - l.time < 0.25, abs(now.bright / max(1, l.bright) - 1) < 0.12, c.allSatisfy({ $0.near(l) }) { shut = f.time; calm = c } else { calm = [] }
        } else if k > 0.75, up > 0.93 { calm.append(now); if calm.count > 8 { calm.removeFirst() } }
    }
    private struct Still { var time: Double, gap: Double, spot: CGPoint, bright: Double; func near(_ o: Still) -> Bool { abs(gap / o.gap - 1) < 0.035 && abs(bright / max(1, o.bright) - 1) < 0.12 && Double(hypot(spot.x - o.spot.x, spot.y - o.spot.y)) / o.gap < 0.07 } }
    /// Photos, tilted or bent, reach 0.063. A head that turns a little passes 0.086.
    static let nose = 0.08
    /// A nose that comes forward as the head turns. A photo stays flat however it is held. A turn is never enough by itself.
    private mutating func turn(_ f: Frame) {
        guard let m = f.marks, let y = f.yaw else { return }
        guard let s = straight else { if abs(y) < 0.15 { straight = (m, y) }; return }
        guard let r = m.relief(from: s.m) else { return }
        let by = y - s.yaw, real = abs(r) > Self.nose && abs(r) < 0.4 && abs(by) > 0.05 && (r > 0) == (by > 0) && (r > 0) == left
        deep = real ? deep + 1 : 0; if deep >= 4 { turned = true }
    }
    /// How much two boxes overlap, from 0 to 1.
    static func same(_ a: CGRect, _ b: CGRect) -> Double { let i = a.intersection(b); guard !i.isNull else { return 0 }; let s = i.width * i.height; return Double(s / (a.width * a.height + b.width * b.height - s)) }
    /// The second nearest of the faces kept, so one odd one can't let someone in.
    static func far(_ d: [Float]) -> Float? { let l = d.filter { $0 >= 0 }.sorted(); return l.count > 1 ? l[1] : l.first }
    /// Different people measure 0.034 and more. The limit follows how much your own face varies, and always stays well below that.
    static let highest: Float = 0.022
    static func limit(_ own: [Float]) -> Float { min(highest, max(0.015, (own.max() ?? 0) * 1.5)) }
}

/// Your face as numbers. No picture is kept, and the numbers stay in this Mac's keychain.
struct FaceKey: Codable, Equatable {
    var prints: [Data], limit: Float
    static func read() -> FaceKey? { Secrets.read("face").flatMap { try? JSONDecoder().decode(FaceKey.self, from: $0) }.map { FaceKey(prints: $0.prints, limit: min($0.limit, DoorRule.highest)) } }
    func far(_ p: Data) -> Float? { DoorRule.far(prints.map { onset_face_far($0, p) }) }
    /// How far each one is from its nearest neighbor.
    static func make(_ l: [Data]) -> FaceKey? {
        let own = l.indices.compactMap { i in l.indices.filter { $0 != i }.map { onset_face_far(l[i], l[$0]) }.filter { $0 >= 0 }.min() }; return own.count == l.count && l.count >= 6 ? FaceKey(prints: l, limit: DoorRule.limit(own)) : nil
    }
    /// The same person with glasses or in other light. The newest looks are kept when there are too many.
    func adding(_ l: [Data]) -> FaceKey? { Self.make(Array(prints.prefix(18)) + (prints.dropFirst(18) + l).suffix(18)) }
}

/// The light in a camera picture, one pixel at a time and counted from the bottom left.
struct Luma {
    let w: Int, h: Int; private let at: UnsafePointer<UInt8>, row: Int, step: Int, buffer: CVPixelBuffer
    init?(_ b: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(b, .readOnly); let flat = CVPixelBufferIsPlanar(b), kind = CVPixelBufferGetPixelFormatType(b)
        guard flat || kind == kCVPixelFormatType_32BGRA, let p = flat ? CVPixelBufferGetBaseAddressOfPlane(b, 0) : CVPixelBufferGetBaseAddress(b) else { CVPixelBufferUnlockBaseAddress(b, .readOnly); return nil }
        buffer = b; at = UnsafePointer(p.assumingMemoryBound(to: UInt8.self)); row = flat ? CVPixelBufferGetBytesPerRowOfPlane(b, 0) : CVPixelBufferGetBytesPerRow(b); step = flat ? 1 : 4; w = CVPixelBufferGetWidth(b); h = CVPixelBufferGetHeight(b)
    }
    func done() { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    /// From 0 to 255, or nothing outside the picture. In color pictures green stands for the light.
    func light(_ x: Int, _ y: Int) -> Double? { guard x >= 0, y >= 0, x < w, y < h else { return nil }; return Double(at[(h - 1 - y) * row + x * step + (step == 4 ? 1 : 0)]) }
    /// How far apart light and dark are inside an eye, against its middle tone.
    func inside(_ e: [CGPoint]) -> Double {
        guard let a = e.map(\.x).min(), let b = e.map(\.x).max(), b - a > 6 else { return 0 }; let cy = e.map(\.y).reduce(0, +) / CGFloat(e.count), z = b - a; var l: [Double] = []
        for y in Int(cy - z * 0.16)...Int(cy + z * 0.16) { for x in Int(a + z * 0.12)...Int(b - z * 0.12) { if let v = light(x, y) { l.append(v) } } }
        guard l.count > 8 else { return 0 }; l.sort(); return (l[l.count * 9 / 10] - l[l.count / 10]) / max(20, l[l.count / 2])
    }
    func mean(_ r: CGRect) -> Double { var t = 0.0, n = 0.0; for y in stride(from: Int(r.minY), to: Int(r.maxY), by: 6) { for x in stride(from: Int(r.minX), to: Int(r.maxX), by: 6) { if let v = light(x, y) { t += v; n += 1 } } }; return n == 0 ? 0 : t / n }
}
/// Remembers where the open eyes were. When the lids come down, macOS moves its marks to the lashes, so the eyes are measured where they were a moment ago.
struct EyeSpot {
    private var was: FaceMarks?, open = 0.0, at = 0.0
    mutating func eyes(_ m: FaceMarks, _ now: Double) -> [[CGPoint]] {
        open = max(open * 0.99, m.open)
        guard let w = was, now - at < 0.9, m.open < open * 0.95 else { was = m; at = now; return m.eyes }
        let d = CGPoint(x: m.hold.x - w.hold.x, y: m.hold.y - w.hold.y); return w.eyes.map { $0.map { CGPoint(x: $0.x + d.x, y: $0.y + d.y) } }
    }
}

/// Watches for a face, only while it is asked to.
/// The eyes are followed in every picture. Finding faces and telling them apart take much longer, so each has a thread of its own and a blink is never missed for them.
final class DoorEye: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    struct Look { var frame: DoorRule.Frame, print: Data?, yaw = 0.0, pitch = 0.0, count = 0 }
    /// The face being followed. `track` changes as soon as it might be another one, and what was still being worked out for the last one is dropped.
    struct Mind {
        private(set) var track = 0, face: VNFaceObservation?
        private var many = 0, spot = EyeSpot(), was: FaceMarks?, open = 0.0
        /// The slow part has looked at a whole picture.
        mutating func found(_ l: [VNFaceObservation]) {
            let l = l.filter { $0.confidence > 0.6 }.sorted { $0.boundingBox.width > $1.boundingBox.width }
            // Someone far behind doesn't count. Two faces of about one size do, because it couldn't say whose blink it saw.
            many = l.filter { $0.boundingBox.width > (l.first?.boundingBox.width ?? 1) * 0.6 }.count
            guard let n = l.first else { if face != nil { lose() }; return }
            guard let f = face, DoorRule.same(f.boundingBox, n.boundingBox) > 0.3 else { lose(); face = n; return }
            // It is a moment old by now, so the place is kept and only the way it faces is taken over.
            face = VNFaceObservation(requestRevision: VNDetectFaceRectanglesRequestRevision3, boundingBox: DoorRule.same(f.boundingBox, n.boundingBox) > 0.6 ? f.boundingBox : n.boundingBox, roll: n.roll, yaw: n.yaw, pitch: n.pitch)
        }
        private mutating func lose() { face = nil; track += 1; spot = EyeSpot(); was = nil; open = 0 }
        /// The features of the face in this picture, and the face itself when it is worth comparing.
        mutating func see(_ b: CVPixelBuffer, _ now: Double) -> (Look, VNFaceObservation?) {
            guard let f = face else { return (Look(frame: .init(time: now), print: nil), nil) }
            let size = CGSize(width: CVPixelBufferGetWidth(b), height: CVPixelBufferGetHeight(b)), box = f.boundingBox, yaw = f.yaw?.doubleValue ?? 0, pitch = f.pitch?.doubleValue ?? 0
            if many > 1 { return (Look(frame: .init(time: now, box: box, hint: .crowd), print: nil, count: many), nil) }
            var o = DoorRule.Frame(time: now, box: box, yaw: yaw); func say() -> Look { Look(frame: o, print: nil, yaw: yaw, pitch: pitch, count: 1) }
            if box.width * size.width < 84 { o.hint = .closer; return (say(), nil) }
            let q = VNDetectFaceLandmarksRequest(); q.inputFaceObservations = [f]; try? VNImageRequestHandler(cvPixelBuffer: b).perform([q])
            guard let l = q.results?.first, let m = FaceMarks(l, size) else { return (say(), nil) }
            if let light = Luma(b) { o.lit = spot.eyes(m, now).map(light.inside); let mean = light.mean(VNImageRectForNormalizedRect(box, Int(size.width), Int(size.height))); o.bright = mean; if mean < 38 { o.hint = .light }; light.done() }
            o.marks = m; open = max(open * 0.99, m.open); let awake = m.open > open * 0.9
            // The box goes along with the face until the next whole look.
            if let w = was {
                let k = m.gap / w.gap, by = CGPoint(x: (m.hold.x - w.hold.x) / size.width, y: (m.hold.y - w.hold.y) / size.height)
                // A face doesn't jump. If it did, this is a different one.
                if abs(k - 1) > 0.3 || hypot(by.x, by.y) > box.width * 0.5 { lose(); return (say(), nil) }
                let z = CGSize(width: box.width * k, height: box.height * k); face = VNFaceObservation(requestRevision: VNDetectFaceRectanglesRequestRevision3, boundingBox: CGRect(x: box.midX + by.x - z.width / 2, y: box.midY + by.y - z.height / 2, width: z.width, height: z.height), roll: f.roll, yaw: f.yaw, pitch: f.pitch)
            }
            was = m
            // A face turned far away, or one with its eyes shut, says too little about who it is.
            return (say(), abs(yaw) < 0.6 && awake ? l : nil)
        }
        static func faces(_ b: CVPixelBuffer) -> [VNFaceObservation] { let r = VNDetectFaceRectanglesRequest(); r.revision = VNDetectFaceRectanglesRequestRevision3; try? VNImageRequestHandler(cvPixelBuffer: b).perform([r]); return r.results ?? [] }
        /// Who it is, as numbers. Nothing when the picture of the face is too poor to say.
        static func who(_ b: CVPixelBuffer, _ l: VNFaceObservation) -> Data? {
            let c = VNDetectFaceCaptureQualityRequest(); c.inputFaceObservations = [l]; try? VNImageRequestHandler(cvPixelBuffer: b).perform([c]); return (c.results?.first?.faceCaptureQuality ?? 0) > 0.18 ? onset_face_print(nil, b, l) : nil
        }
    }
    let session = AVCaptureSession(); private let q = DispatchQueue(label: "app.cove.eye", qos: .userInitiated), finder = DispatchQueue(label: "app.cove.eye.find", qos: .userInitiated), judge = DispatchQueue(label: "app.cove.eye.who", qos: .userInitiated), out = AVCaptureVideoDataOutput()
    // All of this belongs to the queue `q`.
    private var next = 0.0, mind = Mind(), tell: ((Look) -> Void)?, key: FaceKey?, round = 0, finding = false, judging = false, looked = -1e9, judged = -1e9, answer: (print: Data?, far: Float?, track: Int)?
    private(set) var on = false
    /// `then` is told on the main thread, up to twenty times a second. With a key, each face comes already compared to it. Says no when there is no camera to use.
    func start(_ k: FaceKey? = nil, _ then: @escaping (Look) -> Void, _ no: @escaping () -> Void) {
        guard !on else { return }; guard !Hush.on, onset_can_know_faces() else { no(); return }; on = true
        AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async {
            guard self.on else { return }
            // Never a phone's camera, which would have to be woken up first.
            guard ok, let d = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external], mediaType: .video, position: .unspecified).devices.first else { self.on = false; no(); return }
            self.q.async { self.tell = then; self.key = k; self.next = 0; self.round += 1; self.mind = Mind(); self.answer = nil; self.looked = -1e9; self.judged = -1e9; self.open(d) }
        } }
    }
    private func open(_ d: AVCaptureDevice) {
        // More pixels on the face cost no more time, and show the eyes far better.
        if session.inputs.isEmpty { session.beginConfiguration(); session.sessionPreset = session.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high; if let i = try? AVCaptureDeviceInput(device: d), session.canAddInput(i) { session.addInput(i) }; out.alwaysDiscardsLateVideoFrames = true; out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]; out.setSampleBufferDelegate(self, queue: q); if session.canAddOutput(out) { session.addOutput(out) }; session.commitConfiguration() }
        if !session.isRunning { session.startRunning() }
    }
    func stop() { guard on else { return }; on = false; q.async { self.tell = nil; self.key = nil; self.answer = nil; self.round += 1; if self.session.isRunning { self.session.stopRunning() } } }
    func captureOutput(_ o: AVCaptureOutput, didOutput s: CMSampleBuffer, from c: AVCaptureConnection) {
        let now = CACurrentMediaTime(); guard now >= next, let tell, let b = CMSampleBufferGetImageBuffer(s) else { return }; next = now + 0.04
        feed(b, now, tell)
    }
    /// One picture. The two slow parts each get the newest one as soon as they are free.
    private func feed(_ b: CVPixelBuffer, _ now: Double, _ tell: @escaping (Look) -> Void) {
        let r = round
        if !finding, now - looked > (mind.face == nil ? 0.1 : 0.45) { finding = true; looked = now; finder.async { let l = autoreleasepool { Mind.faces(b) }; self.q.async { self.finding = false; if self.round == r { self.mind.found(l) } } } }
        var (l, f) = mind.see(b, now)
        if let a = answer { answer = nil; if a.track == mind.track, l.count == 1 { l.print = a.print; l.frame.far = a.far; if a.print == nil, l.frame.hint == nil { l.frame.hint = .light } } }
        if let f, !judging, now - judged > 0.11 { judging = true; judged = now; let t = mind.track, k = key; judge.async { let p = autoreleasepool { Mind.who(b, f) }, d = p.flatMap { p in k?.far(p) }; self.q.async { self.judging = false; if self.round == r { self.answer = (p, d, t) } } } }
        DispatchQueue.main.async { tell(l) }
    }
}

/// A curtain of Onset's own over every display. It opens for your face, for Touch ID, or once macOS itself has let you in.
/// It never asks for a password: that button opens the real Lock Screen, and only macOS sees what is typed there.
final class FaceDoor: ObservableObject {
    static let shared = FaceDoor()
    enum Say: Equatable { case waiting, looking, nobody, crowd, closer, light, blink, turn(left: Bool), stranger, locking, opening }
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
        known { _ in }
        let d = DistributedNotificationCenter.default(), w = NSWorkspace.shared.notificationCenter, n = NotificationCenter.default
        func on(_ c: NotificationCenter, _ s: Notification.Name, _ f: @escaping () -> Void) { watch.append((c, c.addObserver(forName: s, object: nil, queue: .main) { _ in f() })) }
        on(d, .init("com.apple.screenIsLocked")) { [weak self] in self?.locks = true; self?.eye.stop(); self?.touch?.invalidate(); self?.touch = nil }
        on(d, .init("com.apple.screenIsUnlocked")) { [weak self] in guard let self, self.locks else { return }; self.locks = false; self.open(quick: true) }
        on(w, NSWorkspace.willSleepNotification) { [weak self] in if self?.closed == true { self?.lock() } }
        on(n, NSApplication.didChangeScreenParametersNotification) { [weak self] in if self?.closed == true { self?.cover() } }
        refresh()
    }
    /// If the curtain is closed while Onset is told to stop, macOS locks first.
    func stop() { started = false; idle?.invalidate(); idle = nil; watch.forEach { $0.0.removeObserver($0.1) }; watch = []; if closed { onset_lock_screen(); open(quick: true) } }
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
        closed = true; say = .waiting; dawn = 0; asked = false; cameraGone = false; since = CACurrentMediaTime(); seen = since; rule = DoorRule(limit: key?.limit ?? 0, move: set.move, strict: set.strict == true, most: set.tries)
        cover(); NSApp.activate(ignoringOtherApps: true); NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableForceQuit, .disableSessionTermination, .disableHideApplication, .disableAppleMenu]
        beat = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in self?.tick() }
    }
    /// For the checks on spare Macs: closes and opens the curtain for real, without the camera, the keyboard lock or the guard. Says what went wrong, if anything did.
    func rehearse() -> String? {
        let pump = Snapshots.pump, before = NSApp.presentationOptions; draw(); pump(1.2); let shield = Int(CGShieldingWindowLevel())
        guard panels.count == NSScreen.screens.count, zip(panels, NSScreen.screens).allSatisfy({ $0.isVisible && $0.level.rawValue == shield && $0.frame == $1.frame }) else { open(quick: true); return "the curtain doesn't cover every display" }
        guard NSApp.presentationOptions.contains([.hideDock, .disableProcessSwitching]) else { open(quick: true); return "the Dock and app switching stay on" }
        act(.blink); pump(0.6); guard dawn == 0.75, say == .blink else { open(quick: true); return "the sun doesn't rise" }
        let start = CACurrentMediaTime(); act(.open); var took = 0.0; repeat { pump(0.05); took = CACurrentMediaTime() - start } while took < 4 && (closed || !panels.isEmpty || NSApp.presentationOptions != before)
        return took > 2.5 ? "the curtain doesn't open again in time: \(String(format: "%.2f", took)) s, closed \(closed), sheets \(panels.count), options \(NSApp.presentationOptions.rawValue) and \(before.rawValue) before" : nil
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
        eye.start(k, { [weak self] l in guard let self, self.closed, self.say != .locking, self.say != .opening else { return }; self.act(self.rule.see(l.frame)) }, { [weak self] in self?.cameraGone = true; self?.say = .waiting })
    }
    private func act(_ s: DoorRule.Say) {
        let n: Say; switch s { case .nobody: n = .nobody; case .looking: n = .looking; case .crowd: n = .crowd; case .closer: n = .closer; case .light: n = .light; case .blink: n = .blink; case .turn(let l): n = .turn(left: l); case .stranger: n = .stranger; case .open: open(); return; case .lock: lock(); return }
        if n != say { withAnimation(.easeOut(duration: 0.25)) { say = n } }; let d = switch n { case .blink: 0.75; case .turn: 0.85; default: min(0.7, Double(rule.good) * 0.17) }; if d != dawn { withAnimation(.easeOut(duration: 0.4)) { dawn = d } }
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
        var over = false
        let end = { [self] in guard !over else { return }; over = true; closed = false /* first, because giving back the menu bar below reports a display change, and that covers the screen again while closed */; panels.forEach { $0.orderOut(nil); $0.contentView = nil }; panels = []; NSApp.presentationOptions = []; say = .waiting; dawn = 0; asked = false; sentry?.dismiss(); sentry = nil; Input.shared.locked = false; NSApp.hide(nil); NSApp.unhideWithoutActivation() }
        if quick || Island.calm { end(); return }
        // The curtain never waits for the fade to say it is over: it comes down by itself if that word is late.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1, execute: end)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { NSAnimationContext.runAnimationGroup({ c in c.duration = 0.35; self.panels.forEach { $0.animator().alphaValue = 0 } }, completionHandler: end) }
    }

    // MARK: Your face

    private var asking: [(FaceKey?) -> Void] = [], loaded = false
    /// The face Onset keeps, if there is one. The keychain is asked once, away from the main thread.
    func known(_ then: @escaping (FaceKey?) -> Void) {
        if loaded || KeyTap.quiet || Hush.on { then(key); return }; asking.append(then); guard asking.count == 1 else { return }
        DispatchQueue.global(qos: .userInitiated).async { let k = FaceKey.read(); DispatchQueue.main.async { self.loaded = true; if self.key == nil { self.key = k }; let l = self.asking; self.asking = []; l.forEach { $0(self.key) } } }
    }

    @discardableResult func save(_ k: FaceKey) -> Bool { guard let d = try? JSONEncoder().encode(k), Secrets.write(d, "face") else { return false }; key = k; loaded = true; return true }
    func forget() { Secrets.write(nil, "face"); key = nil; loaded = true }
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
/// The mark while Onset looks for you. The face turns gently from side to side, two rings spin around it once it knows you, and they settle into a circle with a check. A stranger gets a shake of the head.
struct FaceMark: View {
    let say: FaceDoor.Say, size: Double
    /// White on the dark scan and the curtain, the color of the words on a page.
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
        .opacity(say == .waiting || say == .nobody ? 0.45 : say == .locking ? 0 : 1).animation(.easeOut(duration: 0.25), value: say).accessibilityHidden(true)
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
/// Night over Onset's horizon. The sun comes up as it recognizes you.
struct Curtain: View {
    let lead: Bool
    @ObservedObject var d = FaceDoor.shared
    private var words: String {
        switch d.say {
        case .waiting: return "Move the pointer when you're back"
        case .looking: return "Looking for you"
        case .nobody: return "Come into view of the camera"
        case .crowd: return "Only one person, please"
        case .closer: return "Come a little closer"
        case .light: return "Your face needs more light"
        case .blink: return "Hold still and blink"
        case .turn(let left): return "Now turn your head a little to your \(left ? "left" : "right")"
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
    enum Part: Equatable { case straight, left, right, nod, more, done, trying(DoorRule.Say), failed(String) }
    @Published private(set) var part = Part.straight
    @Published private(set) var share = 0.0
    @Published private(set) var here = false
    /// What would help right now.
    @Published private(set) var hint: DoorRule.Hint?
    let eye = DoorEye(); private var plan = Plan(), rule = DoorRule(limit: 0, move: true, most: 99)
    /// Which looks are wanted next. It touches nothing itself, so it can be checked.
    struct Plan {
        static let each = [5, 4, 4, 3]
        /// Looks added later must be of the person already known.
        var known: FaceKey?
        private(set) var got: [Data] = [], step = 0, over = false
        private var at = 0.0, since: Double?, straight: FaceMarks?, pitch = 0.0, first = 0.0, box: CGRect?, seen = 0.0
        private var steps: [Int] { known == nil ? Self.each : [8] }
        var share: Double { over ? 1 : Double(steps[..<step].reduce(0, +) + count) / Double(steps.reduce(0, +)) }
        private var count = 0
        init(known: FaceKey? = nil) { self.known = known }
        mutating func see(_ l: DoorEye.Look, far: (Data, Data) -> Float = { onset_face_far($0, $1) }) {
            let t = l.frame.time; guard !over, l.count == 1, let b = l.frame.box else { return }
            // Out of sight for a while, or somewhere else at once: it might be someone else, so the looks before that don't vouch for this one.
            let same = box.map { t - seen < 0.8 && DoorRule.same($0, b) > 0.25 } ?? true; box = b; seen = t; if since == nil { since = t }
            // Looking up and down is a bonus. It never holds anyone up.
            if step == 3, t - (since ?? t) > 6 { over = true; return }
            guard let p = l.print, t - at > 0.2 else { return }; let y = l.frame.marks.flatMap { m in straight.flatMap { m.relief(from: $0) } } ?? 0, n = l.pitch - pitch, side = abs(y) > 0.05 && abs(y) < 0.2
            switch step {
            case 0: guard abs(l.yaw) < 0.25 else { return }
            case 1: guard side else { return }; if count == 0 { first = y }; guard (y < 0) == (first < 0) else { return }
            case 2: guard side, (y < 0) != (first < 0) else { return }
            default: guard abs(n) > 0.07, abs(y) < 0.05 else { return }
            }
            if let k = known { guard let d = DoorRule.far(k.prints.map { far($0, p) }), d < 0.045 else { return } }
            else if got.count > 2, let d = DoorRule.far(got.map { far($0, p) }), d > (same ? 0.045 : 0.03) { return }
            at = t; got.append(p); count += 1
            if step == 0 { straight = l.frame.marks; pitch += (l.pitch - pitch) / Double(count) }
            if count >= steps[step] { count = 0; since = t; if step + 1 < steps.count { step += 1 } else { over = true } }
        }
    }
    func add() { begin(Plan()) }
    /// Glasses, a beard, or other light.
    func more() { guard let k = FaceDoor.shared.key else { return }; begin(Plan(known: k)) }
    private func begin(_ p: Plan) { plan = p; share = 0; hint = nil; part = p.known == nil ? .straight : .more; run { [weak self] in self?.learn($0) } }
    func test() {
        guard let k = FaceDoor.shared.key else { return }; let d = Tools.shared.energy.door; rule = DoorRule(limit: k.limit, move: d.move, strict: d.strict == true, most: 9999); hint = nil; part = .trying(.looking)
        run(k) { [weak self] l in guard let self, self.part != .trying(.open) else { return }; let s = self.rule.see(l.frame); self.here = l.count > 0; if self.part != .trying(s) { self.part = .trying(s) }; if s == .open { self.eye.stop() } }
    }
    private func run(_ k: FaceKey? = nil, _ f: @escaping (DoorEye.Look) -> Void) { eye.stop(); eye.start(k, f) { [weak self] in self?.part = .failed(onset_can_know_faces() ? "Onset can't use a camera. Allow it in System Settings, or connect one." : "This version of macOS no longer lets apps compare faces. Touch ID still works.") } }
    func stop() { eye.stop() }
    private func learn(_ l: DoorEye.Look) {
        if here != (l.count == 1) { here = l.count == 1 }; if hint != l.frame.hint { hint = l.frame.hint }; plan.see(l)
        if plan.share != share { withAnimation(.easeOut(duration: 0.2)) { share = plan.share } }
        if plan.over { finish(); return }; if plan.known == nil { let p: Part = [.straight, .left, .right, .nod][plan.step]; if p != part { part = p } }
    }
    private func finish() { eye.stop(); let k = plan.known.map { $0.adding(plan.got) } ?? FaceKey.make(plan.got); part = k.map { FaceDoor.shared.save($0) } == true ? .done : .failed("That didn't work. Try again with more light on your face."); plan = Plan() }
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
    let what: What, close: () -> Void
    enum What { case new, more, trying }
    private var trying: Bool { what == .trying }
    private func go() { switch what { case .new: s.add(); case .more: s.more(); case .trying: s.test() } }
    private var words: (String, String) {
        let learning: Bool = { switch s.part { case .done, .failed, .trying: return false; default: return true } }()
        if learning { switch s.hint { case .crowd: return ("Only one person", "Someone else is in the picture."); case .closer: return ("Come a little closer", "Your face is too small in the picture."); case .light: return ("More light on your face", "Turn toward a window or a lamp."); case nil: if !s.here { return ("Come into view", "Only one person, with light on your face.") } } }
        switch s.part {
        case .straight: return ("Look at the camera", "Hold still for a moment.")
        case .nod: return ("Look up a little, then down", "This is the last part.")
        case .more: return ("Look at the camera", "Put your glasses on, or sit in the other light, and move your head a little.")
        case .left: return ("Slowly turn your head a little", "To either side, and stay there for a moment.")
        case .right: return ("Now to the other side", "Just as far, and stay there for a moment.")
        case .done: return ("Onset knows your face", "Numbers that describe it are in this Mac's keychain. No picture was kept.")
        case .failed(let w): return ("No face was added", w)
        case .trying(let v): switch v { case .open: return ("That's you", "The curtain would open now."); case .blink: return ("That's you", "Hold still and blink, so it isn't a photo."); case .turn(let left): return ("Almost", "Now turn your head a little to your \(left ? "left" : "right")."); case .crowd: return ("Only one person", "Someone else is in the picture."); case .closer: return ("Come a little closer", "Your face is too small in the picture."); case .light: return ("More light on your face", "Turn toward a window or a lamp."); case .stranger, .lock: return ("Not a match", "This face would keep the curtain closed."); case .nobody: return ("Come into view", "Only one person, with light on your face."); case .looking: return ("Looking for you", "Look at the camera.") }
        }
    }
    var body: some View {
        let over = s.part == .done || { if case .failed = s.part { return true }; return s.part == .trying(.open) }()
        VStack(spacing: 18) {
            ZStack {
                if over { Circle().fill({ if case .failed = s.part { return AnyShapeStyle(Theme.ember) }; return AnyShapeStyle(Hue.tools.fill) }()).overlay { Image(systemName: { if case .failed = s.part { return "exclamationmark" }; return "checkmark" }()).font(.system(size: 54, weight: .semibold)).foregroundStyle(.white) } } else { Circle().fill(.black); EyeLayer(session: s.eye.session).clipShape(Circle()) }
                Circle().stroke(Color.primary.opacity(0.1), lineWidth: 5).padding(-9)
                Circle().trim(from: 0, to: trying ? ({ switch s.part { case .trying(.blink): return 0.75; case .trying(.turn): return 0.85; case .trying(.open): return 1; default: return 0 } }()) : s.share).stroke(LinearGradient(colors: [Theme.accent, Theme.ember], startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90)).padding(-9).animation(.easeOut(duration: 0.25), value: s.part)
            }.frame(width: 200, height: 200).padding(.top, 14)
            VStack(spacing: 5) { Text(words.0).font(.system(size: 18, weight: .semibold)); Text(words.1).font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }.frame(minHeight: 62, alignment: .top)
            HStack { if over { Button("Again") { go() } }; Button(over ? "Done" : "Cancel", action: close).keyboardShortcut(over ? .defaultAction : .cancelAction) }
        }.padding(28).frame(width: 360).onAppear { if !Hush.on { go() } }.onDisappear { s.stop() }
    }
}
struct DoorOptions: View {
    /// Whether the face itself is set up here as well.
    var alone = true
    @ObservedObject var t = Tools.shared
    @ObservedObject var d = FaceDoor.shared
    @StateObject private var study = FaceStudy()
    @State private var sheet: FaceAdd.What?
    private func small(_ s: String) -> some View { Text(s).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    private func pick(_ n: String, _ v: Binding<Int>, _ l: [Int], _ say: @escaping (Int) -> String) -> some View { HStack { Text(n).font(.system(size: 12.5)); Spacer(); Picker(n, selection: v) { ForEach(l, id: \.self) { Text(say($0)).tag($0) } }.labelsHidden().frame(width: 150, alignment: .trailing).controlSize(.small) } }
    var body: some View {
        if alone { HStack { label("Your face", !onset_can_know_faces() ? "Not on this version of macOS. Touch ID still works" : d.key == nil ? "Not added yet" : "Added. Kept as numbers in this Mac's keychain"); Spacer()
            if d.key != nil { Button("Try it") { sheet = .trying }; Button("Add another look…") { sheet = .more }.help("For glasses, a beard, or other light"); Button("Delete") { FacePass.shared.own("Delete your face") { d.forget() } } }; if onset_can_know_faces() { Button(d.key == nil ? "Add your face…" : "Add again…") { sheet = .new } } }.controlSize(.small)
            .sheet(isPresented: Binding(get: { sheet != nil }, set: { if !$0 { sheet = nil } })) { FaceAdd(s: study, what: sheet ?? .new) { sheet = nil } } }
        Toggle(isOn: $t.energy.door.face) { label("Open for your face", "The camera looks only when someone moves the pointer or presses a key") }
        Toggle(isOn: $t.energy.door.move) { label("Wait for a blink", "So a photo of you doesn't open it") }
        if t.energy.door.move { Toggle(isOn: Binding(get: { t.energy.door.strict == true }, set: { t.energy.door.strict = $0 })) { label("Extra careful", "Also asks for a turn of your head, to a side picked at random each time") } }
        pick("Close it by itself", $t.energy.door.idle, [0, 1, 2, 5, 10, 15, 30]) { $0 == 0 ? "Never" : "After \($0) min" }
        pick("Then lock the Mac", $t.energy.door.real, [0, 1, 5, 15, 30, 60]) { $0 == 0 ? "Never" : "After \($0) min more" }
        pick("Faces it doesn't know", $t.energy.door.tries, [3, 5, 10]) { "Lock after \($0)" }
        HStack { Button("Close the curtain now") { d.close() }.controlSize(.small).disabled(!d.usable); Spacer() }
        small("Good for a short break. It isn't the Mac's own lock, and one camera can be fooled by a good video or mask, so don't count on it against someone who wants in. macOS lets no app open its Lock Screen without your password, so Onset leaves that one alone. The password button takes you there. If Onset stops while the curtain is closed, the Mac locks.")
    }
}
