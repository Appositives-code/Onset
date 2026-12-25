import AppKit
import AVFoundation
import LocalAuthentication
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

/// Decides whether the face in front of the camera is yours. It touches nothing itself, so every rule can be checked.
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
    /// Two matches in a row, about a fifth of a second. One miss starts the count over.
    static let needed = 2, sure = 1
    /// Between a match and this it can't tell, so it neither opens nor counts a stranger.
    static let other: Float = 0.095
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
    /// Measured on 42 portraits of 18 people: two pictures of one person are 0.02 to 0.08 apart, two people 0.10 and more.
    static let highest: Float = 0.08, lowest: Float = 0.065
    static func limit(_ own: [Float]) -> Float { min(highest, max(lowest, (own.max() ?? 0) * 1.5)) }
}

/// Your face as numbers. No picture is kept, and the numbers stay in this Mac's keychain.
struct FaceKey: Codable, Equatable {
    var prints: [Data], limit: Float
    /// Looks picked up later, each time it knew you although you looked a little different: a beard, glasses, evening light.
    var late: [Data]?
    static func read() -> FaceKey? { Secrets.read("face2").flatMap { try? JSONDecoder().decode(FaceKey.self, from: $0) }.map { FaceKey(prints: $0.prints, limit: min($0.limit, DoorRule.highest), late: $0.late) } }
    func far(_ p: Data) -> Float? { DoorRule.far((prints + (late ?? [])).map { onset_face_far($0, p) }) }
    static let newer: Float = 0.045, most = 10
    /// Takes in a look that opened the Mac, if it says something new. It is held against the looks you added yourself and never against ones picked up later, so they can't wander off to someone else.
    func learning(_ p: Data, _ far: (Data, Data) -> Float = { onset_face_far($0, $1) }) -> FaceKey? {
        guard let d = DoorRule.far(prints.map { far($0, p) }), d <= limit, let n = DoorRule.far((prints + (late ?? [])).map { far($0, p) }), n > Self.newer else { return nil }
        var k = self; k.late = ((late ?? []) + [p]).suffix(Self.most); return k
    }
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
        /// Whether two faces are one too many. Without a blink to wait for, the nearest one counts.
        var picky = true
        private var many = 0, spot = EyeSpot(), was: FaceMarks?, open = 0.0
        /// The slow part has looked at a whole picture.
        mutating func found(_ l: [VNFaceObservation]) {
            let l = l.filter { $0.confidence > 0.45 }.sorted { $0.boundingBox.width > $1.boundingBox.width }
            // Someone far behind doesn't count. Two faces of about one size do, because it couldn't say whose blink it saw.
            many = l.filter { $0.boundingBox.width > (l.first?.boundingBox.width ?? 1) * 0.75 }.count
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
            if many > 1, picky { return (Look(frame: .init(time: now, box: box, hint: .crowd), print: nil, count: many), nil) }
            var o = DoorRule.Frame(time: now, box: box, yaw: yaw); func say() -> Look { Look(frame: o, print: nil, yaw: yaw, pitch: pitch, count: 1) }
            if box.width * size.width < 84 { o.hint = .closer; return (say(), nil) }
            let q = VNDetectFaceLandmarksRequest(); q.inputFaceObservations = [f]; try? VNImageRequestHandler(cvPixelBuffer: b).perform([q])
            guard let l = q.results?.first, let m = FaceMarks(l, size) else { return (say(), nil) }
            if let light = Luma(b) { o.lit = spot.eyes(m, now).map(light.inside); let mean = light.mean(VNImageRectForNormalizedRect(box, Int(size.width), Int(size.height))); o.bright = mean; if mean < 38 { o.hint = .light }; light.done() }
            o.marks = m; open = max(open * 0.99, m.open); let awake = m.open > open * 0.6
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
            let c = VNDetectFaceCaptureQualityRequest(); c.inputFaceObservations = [l]; try? VNImageRequestHandler(cvPixelBuffer: b).perform([c]); return (c.results?.first?.faceCaptureQuality ?? 0) > 0.08 ? onset_face_print(nil, b, l) : nil
        }
    }
    let session = AVCaptureSession(); private let q = DispatchQueue(label: "app.cove.eye", qos: .userInitiated), finder = DispatchQueue(label: "app.cove.eye.find", qos: .userInitiated), judge = DispatchQueue(label: "app.cove.eye.who", qos: .userInitiated), out = AVCaptureVideoDataOutput()
    // All of this belongs to the queue `q`.
    private var next = 0.0, mind = Mind(), tell: ((Look) -> Void)?, key: FaceKey?, round = 0, finding = false, judging = false, looked = -1e9, judged = -1e9, answer: (print: Data?, far: Float?, track: Int)?
    private(set) var on = false
    /// `then` is told on the main thread, up to twenty times a second. With a key, each face comes already compared to it. Says no when there is no camera to use.
    func start(_ k: FaceKey? = nil, picky: Bool = true, _ then: @escaping (Look) -> Void, _ no: @escaping () -> Void) {
        guard !on else { return }; guard !Hush.on, onset_can_know_faces() else { no(); return }; on = true
        AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async {
            guard self.on else { return }
            // Never a phone's camera, which would have to be woken up first.
            guard ok, let d = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external], mediaType: .video, position: .unspecified).devices.first else { self.on = false; no(); return }
            self.judge.async(execute: Self.warm)
            self.q.async { self.tell = then; self.key = k; self.next = 0; self.round += 1; self.mind = Mind(); self.mind.picky = picky; self.answer = nil; self.looked = -1e9; self.judged = -1e9; self.open(d) }
        } }
    }
    /// The first comparison takes macOS half a second longer than the rest, so an empty one is made while the camera starts.
    private static var ready = false
    private static func warm() {
        guard !ready else { return }; ready = true; var b: CVPixelBuffer?
        guard CVPixelBufferCreate(nil, 320, 240, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary, &b) == kCVReturnSuccess, let b else { return }
        _ = onset_face_print(nil, b, VNFaceObservation(requestRevision: VNDetectFaceRectanglesRequestRevision3, boundingBox: CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.5), roll: 0, yaw: 0, pitch: 0))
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
        if !finding, now - looked > (mind.face == nil ? 0.05 : 0.35) { finding = true; looked = now; finder.async { let l = autoreleasepool { Mind.faces(b) }; self.q.async { self.finding = false; if self.round == r { self.mind.found(l) } } } }
        var (l, f) = mind.see(b, now)
        if let a = answer { answer = nil; if a.track == mind.track, l.count == 1 { l.print = a.print; l.frame.far = a.far; if a.print == nil, l.frame.hint == nil { l.frame.hint = .light } } }
        if let f, !judging, now - judged > 0.05 { judging = true; judged = now; let t = mind.track, k = key; judge.async { let p = autoreleasepool { Mind.who(b, f) }, d = p.flatMap { p in k?.far(p) }; self.q.async { self.judging = false; if self.round == r { self.answer = (p, d, t) } } } }
        DispatchQueue.main.async { tell(l) }
    }
}

/// The face Onset knows.
final class FaceDoor: ObservableObject {
    static let shared = FaceDoor()
    enum Say: Equatable { case waiting, looking, nobody, crowd, closer, light, blink, turn(left: Bool), stranger, opening
        init(_ s: DoorRule.Say) { switch s { case .nobody: self = .nobody; case .looking: self = .looking; case .crowd: self = .crowd; case .closer: self = .closer; case .light: self = .light; case .blink: self = .blink; case .turn(let l): self = .turn(left: l); case .stranger, .lock: self = .stranger; case .open: self = .opening } }
    }
    @Published private(set) var key: FaceKey?
    static var touchReady: Bool { var e: NSError?; return LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e) }
    private var asking: [(FaceKey?) -> Void] = [], loaded = false
    /// The face Onset keeps, if there is one. The keychain is asked once, away from the main thread.
    func known(_ then: @escaping (FaceKey?) -> Void) {
        if loaded || KeyTap.quiet || Hush.on { then(key); return }; asking.append(then); guard asking.count == 1 else { return }
        DispatchQueue.global(qos: .userInitiated).async { let k = FaceKey.read(); DispatchQueue.main.async { self.loaded = true; if self.key == nil { self.key = k }; let l = self.asking; self.asking = []; l.forEach { $0(self.key) } } }
    }
    @discardableResult func save(_ k: FaceKey) -> Bool { guard let d = try? JSONEncoder().encode(k), Secrets.write(d, "face2") else { return false }; key = k; loaded = true; return true }
    func forget() { Secrets.write(nil, "face2"); key = nil; loaded = true }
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
        switch s { case .waiting, .looking, .nobody, .opening: return ""; case .crowd: return "Only you, please"; case .closer: return "Come closer"; case .light: return "Too dark"; case .blink: return "Blink"; case .turn(let l): return l ? "Turn left" : "Turn right"; case .stranger: return "Not you?" }
    }
    var body: some View {
        VStack(spacing: 9) { FaceMark(say: say, size: 74); let w = Self.word(say); if !w.isEmpty { Text(w).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.85)).transition(.opacity) } }
            .accessibilityElement(children: .ignore).accessibilityLabel(say == .opening ? "Face recognized" : Self.word(say).isEmpty ? "Looking for your face" : Self.word(say))
    }
}
// MARK: Adding your face

/// Takes in your face from a few sides, or shows whether it knows you.
final class FaceStudy: ObservableObject {
    enum Part: Equatable { case straight, around, more, done, trying(DoorRule.Say), failed(String) }
    @Published private(set) var part = Part.straight
    @Published private(set) var share = 0.0
    @Published private(set) var here = false
    /// What would help right now.
    @Published private(set) var hint: DoorRule.Hint?
    let eye = DoorEye(); private var plan = Plan(), rule = DoorRule(limit: 0, move: true, most: 99)
    /// Which looks are wanted next: a few from the front, then some while the head moves. It touches nothing itself, so it can be checked.
    /// It always comes to an end once a face is in view. A head that doesn't move only makes it a little slower.
    struct Plan {
        static let front = 4, around = 10
        /// Looks added later must be of the person already known.
        var known: FaceKey?
        private(set) var got: [Data] = [], over = false
        private var at = -1e9, spot = CGPoint.zero, odd = 0
        var step: Int { known == nil && got.count < Self.front ? 0 : 1 }
        private var all: Int { known == nil ? Self.front + Self.around : 8 }
        var share: Double { over ? 1 : Double(got.count) / Double(all) }
        init(known: FaceKey? = nil) { self.known = known }
        mutating func see(_ l: DoorEye.Look, far: (Data, Data) -> Float = { onset_face_far($0, $1) }) {
            let t = l.frame.time; guard !over, l.count == 1, let p = l.print, t - at > 0.14 else { return }
            let now = CGPoint(x: l.yaw, y: l.pitch), moved = hypot(now.x - spot.x, now.y - spot.y) > 0.06
            guard step == 0 || moved || t - at > 0.6 else { return }
            // Someone else stepped in. After a while it is they who want to be added, so it starts again with them.
            if let d = DoorRule.far((known?.prints ?? got).map { far($0, p) }), d > DoorRule.other { odd += 1; if known == nil, odd > 8 { got = []; odd = 0 }; return }
            at = t; spot = now; odd = 0; got.append(p); over = got.count >= all
        }
    }
    func add() { begin(Plan()) }
    /// Glasses, a beard, or other light.
    func more() { guard let k = FaceDoor.shared.key else { return }; begin(Plan(known: k)) }
    private func begin(_ p: Plan) { plan = p; share = 0; hint = nil; part = p.known == nil ? .straight : .more; run { [weak self] in self?.learn($0) } }
    func test() {
        guard let k = FaceDoor.shared.key else { return }; let c = Tools.shared.face.care; rule = DoorRule(limit: k.limit, move: c > 0, strict: c > 1, most: 9999); hint = nil; part = .trying(.looking)
        run(k, picky: c > 0) { [weak self] l in guard let self, self.part != .trying(.open) else { return }; let s = self.rule.see(l.frame); self.here = l.count > 0; if self.part != .trying(s) { self.part = .trying(s) }; if s == .open { self.eye.stop() } }
    }
    private func run(_ k: FaceKey? = nil, picky: Bool = true, _ f: @escaping (DoorEye.Look) -> Void) { eye.stop(); eye.start(k, picky: picky, f) { [weak self] in self?.part = .failed(onset_can_know_faces() ? "Onset can't use a camera. Allow it in System Settings, or connect one." : "This version of macOS no longer lets apps compare faces. Touch ID still works.") } }
    func stop() { eye.stop() }
    private func learn(_ l: DoorEye.Look) {
        if here != (l.count == 1) { here = l.count == 1 }; if hint != l.frame.hint { hint = l.frame.hint }; plan.see(l)
        if plan.share != share { withAnimation(.easeOut(duration: 0.2)) { share = plan.share } }
        if plan.over { finish(); return }; if plan.known == nil { let p: Part = plan.step == 0 ? .straight : .around; if p != part { part = p } }
    }
    private func finish() { eye.stop(); let k = plan.known.map { $0.adding(plan.got) } ?? FaceKey.make(plan.got); part = k.map { FaceDoor.shared.save($0) } == true ? .done : .failed("That didn't work. Try again with more light on your face."); plan = Plan() }
    /// For pictures only.
    func pose(_ p: Part, _ s: Double) { part = p; share = s; here = true }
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
        if learning { switch s.hint { case .crowd: return ("Only one person", "Someone else is in the picture."); case .closer: return ("Come a little closer", "Your face is too small in the picture."); case .light: return ("More light on your face", "Turn toward a window or a lamp."); case nil: if !s.here { return ("Come into view", "Only one person, with light on your face.") } } }
        switch s.part {
        case .straight: return ("Look at the camera", "Hold still for a moment.")
        case .around: return ("Move your head around slowly", "A little to each side, then up and down.")
        case .more: return ("Look at the camera", "Put your glasses on, or sit in the other light, and move your head a little.")
        case .done: return ("Onset knows your face", "Numbers that describe it are in this Mac's keychain. No picture was kept.")
        case .failed(let w): return ("No face was added", w)
        case .trying(let v): switch v { case .open: return ("That's you", "This is how fast it knows you."); case .blink: return ("That's you", "Hold still and blink, so it isn't a photo."); case .turn(let left): return ("Almost", "Now turn your head a little to your \(left ? "left" : "right")."); case .crowd: return ("Only one person", "Someone else is in the picture."); case .closer: return ("Come a little closer", "Your face is too small in the picture."); case .light: return ("More light on your face", "Turn toward a window or a lamp."); case .stranger, .lock: return ("Not a match", "This isn't the face you added."); case .nobody: return ("Come into view", "Only one person, with light on your face."); case .looking: return ("Looking for you", "Look at the camera.") }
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
