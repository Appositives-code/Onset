import AppKit

/// What falls, floats or drifts over the desktop. Every piece is drawn here. Flakes and drops travel in small groups on one picture, because macOS works out every moving layer again for every picture it shows, and what it costs follows their number. The rest are layers of their own. They move around and around, so the sky is full from the first moment. macOS's particle layer lost most of them: no rain at all, and snow only near the top.
enum Fall: String, Codable, CaseIterable, Identifiable {
    case none, snow, rain, storm, leaves, petals, fireflies, bubbles, confetti
    var id: String { rawValue }
    var title: String { ["none": "Nothing", "snow": "Snow", "rain": "Rain", "storm": "Storm", "leaves": "Autumn", "petals": "Blossom", "fireflies": "Fireflies", "bubbles": "Bubbles", "confetti": "Confetti"][rawValue]! }
    var symbol: String { ["none": "circle.slash", "snow": "snowflake", "rain": "cloud.rain", "storm": "cloud.bolt.rain", "leaves": "leaf", "petals": "camera.macro", "fireflies": "sparkles", "bubbles": "bubbles.and.sparkles", "confetti": "party.popper"][rawValue]! }

    private static func draw(_ w: CGFloat, _ h: CGFloat, _ f: (CGContext, CGRect) -> Void) -> CGImage? {
        guard let c = CGContext(data: nil, width: Int(w * 2), height: Int(h * 2), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.scaleBy(x: 2, y: 2); f(c, CGRect(x: 0, y: 0, width: w, height: h)); return c.makeImage()
    }
    private static func glow(_ z: CGFloat, _ core: CGFloat) -> CGImage? {
        draw(z, z) { c, r in
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [CGColor(red: 1, green: 1, blue: 1, alpha: 1), CGColor(red: 1, green: 1, blue: 1, alpha: 0.85), CGColor(red: 1, green: 1, blue: 1, alpha: 0)] as CFArray, locations: [0, core, 1])!
            let m = CGPoint(x: r.midX, y: r.midY); c.drawRadialGradient(g, startCenter: m, startRadius: 0, endCenter: m, endRadius: z / 2, options: [])
        }
    }
    static let flake = glow(16, 0.35), spark = glow(28, 0.12)
    static let drop = draw(3, 34) { c, r in
        c.addPath(CGPath(roundedRect: r.insetBy(dx: 0.8, dy: 0), cornerWidth: 0.7, cornerHeight: 0.7, transform: nil)); c.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [CGColor(red: 1, green: 1, blue: 1, alpha: 0.9), CGColor(red: 1, green: 1, blue: 1, alpha: 0)] as CFArray, locations: [0, 1])!
        c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: r.height), options: [])
    }
    static let leaf = draw(26, 26) { c, r in
        c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); c.move(to: CGPoint(x: 3, y: 3)); c.addCurve(to: CGPoint(x: 23, y: 23), control1: CGPoint(x: 2, y: 17), control2: CGPoint(x: 12, y: 24)); c.addCurve(to: CGPoint(x: 3, y: 3), control1: CGPoint(x: 24, y: 12), control2: CGPoint(x: 17, y: 2)); c.fillPath()
        c.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.22)); c.setLineWidth(1); c.move(to: CGPoint(x: 1, y: 1)); c.addLine(to: CGPoint(x: 19, y: 19)); c.strokePath()
    }
    static let petal = draw(18, 18) { c, r in
        c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); c.move(to: CGPoint(x: 9, y: 1)); c.addCurve(to: CGPoint(x: 11, y: 17), control1: CGPoint(x: 19, y: 6), control2: CGPoint(x: 17, y: 16)); c.addLine(to: CGPoint(x: 9, y: 14.5)); c.addLine(to: CGPoint(x: 7, y: 17)); c.addCurve(to: CGPoint(x: 9, y: 1), control1: CGPoint(x: 1, y: 16), control2: CGPoint(x: -1, y: 6)); c.fillPath()
    }
    static let bubble = draw(40, 40) { c, r in
        c.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.7)); c.setLineWidth(1.4); c.strokeEllipse(in: r.insetBy(dx: 1.5, dy: 1.5)); c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.1)); c.fillEllipse(in: r.insetBy(dx: 2, dy: 2))
        c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.75)); c.fillEllipse(in: CGRect(x: 11, y: 25, width: 7, height: 5))
    }
    static let paper = draw(8, 13) { c, r in c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); c.fill(r) }

    private struct Dice: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s } }
    /// One kind of piece: how many on a display 1500 wide, how fast in points a second, how large, and its colors.
    private struct Kind { var image: CGImage?, many: Double, speed: ClosedRange<Double>, size: ClosedRange<Double>, alpha: ClosedRange<Double>, colors = [0xffffff], sway = 0.0, spin = 0.0, flip = false
        /// How many pieces share a picture, and how large that is.
        var pack = 1, field = CGSize.zero }
    private var kinds: [Kind] {
        switch self {
        case .none: return []
        case .snow: return [Kind(image: Self.flake, many: 130, speed: 26...44, size: 0.2...0.36, alpha: 0.4...0.7, sway: 14, pack: 11, field: CGSize(width: 300, height: 260)), Kind(image: Self.flake, many: 70, speed: 48...70, size: 0.4...0.6, alpha: 0.65...0.9, sway: 20, pack: 7, field: CGSize(width: 300, height: 260)), Kind(image: Self.flake, many: 18, speed: 78...104, size: 0.8...1.15, alpha: 0.8...1, sway: 28, pack: 3, field: CGSize(width: 260, height: 220))]
        case .rain: return [Kind(image: Self.drop, many: 90, speed: 800...980, size: 0.5...0.7, alpha: 0.2...0.34, colors: [0xe4e4e4], pack: 9, field: CGSize(width: 260, height: 420)), Kind(image: Self.drop, many: 55, speed: 1150...1400, size: 0.85...1.1, alpha: 0.32...0.5, colors: [0xe4e4e4], pack: 6, field: CGSize(width: 260, height: 460))]
        case .storm: return [Kind(image: Self.drop, many: 140, speed: 1000...1200, size: 0.6...0.8, alpha: 0.24...0.38, colors: [0xe4e4e4], pack: 11, field: CGSize(width: 260, height: 420)), Kind(image: Self.drop, many: 90, speed: 1400...1700, size: 1...1.3, alpha: 0.36...0.55, colors: [0xe4e4e4], pack: 8, field: CGSize(width: 260, height: 460))]
        case .leaves: return [Kind(image: Self.leaf, many: 26, speed: 48...80, size: 0.55...0.95, alpha: 0.9...1, colors: [0x838383, 0x5a5a5a, 0xababab, 0x656565], sway: 46, spin: 1, flip: true)]
        case .petals: return [Kind(image: Self.petal, many: 44, speed: 38...66, size: 0.5...0.85, alpha: 0.85...1, colors: [0xdddddd, 0xc8c8c8, 0xeeeeee], sway: 38, spin: 0.8, flip: true)]
        case .fireflies: return [Kind(image: Self.spark, many: 38, speed: 10...22, size: 0.3...0.6, alpha: 0.7...1, colors: [0xf5f5f5, 0xe0e0e0])]
        case .bubbles: return [Kind(image: Self.bubble, many: 24, speed: 36...54, size: 0.35...0.6, alpha: 0.6...0.8, sway: 16), Kind(image: Self.bubble, many: 10, speed: 56...74, size: 0.75...1.15, alpha: 0.7...0.9, sway: 24)]
        case .confetti: return [Kind(image: Self.paper, many: 52, speed: 100...165, size: 0.7...1.1, alpha: 1...1, colors: [0x818181, 0xc5c5c5, 0xacacac, 0x9e9e9e, 0x9c9c9c], sway: 24, spin: 2.4, flip: true)]
        }
    }
    /// Displays that can do 120 pictures a second don't have to for some snow.
    private static let pace = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
    /// Pieces are white, and take their color once.
    private static func tint(_ i: CGImage?, _ h: Int) -> CGImage? {
        guard h != 0xffffff, let i, let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return i }
        let r = CGRect(x: 0, y: 0, width: i.width, height: i.height); c.draw(i, in: r); c.setBlendMode(.multiply); c.clip(to: r, mask: i); c.setFillColor(CGColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)); c.fill(r); return c.makeImage()
    }
    /// The moving layer for a display of this size. Nothing gives nothing. `amount` goes from 0 to 1, `wind` from -1, left, to 1, right.
    func layer(_ s: CGSize, amount: Double, wind: Double) -> CALayer? {
        guard self != .none, s.width > 0, s.height > 0 else { return nil }
        var dice = Dice(s: 0x9E3779B97F4A7C15); func any(_ r: ClosedRange<Double>) -> Double { Double.random(in: r, using: &dice) }
        let box = CALayer(), w = Double(s.width), h = Double(s.height), wet = self == .rain || self == .storm, up = self == .bubbles, now = CACurrentMediaTime()
        box.frame = CGRect(origin: .zero, size: s); box.masksToBounds = true
        // Gravity barely lets the wind turn a drop, and carries a flake far.
        let lean = wind * (wet ? 0.32 : up ? 0.3 : 0.6), drift = lean * h
        func add(_ l: CALayer, _ a: CAAnimation, _ time: Double, _ key: String) { a.preferredFrameRateRange = Self.pace; a.duration = time; a.repeatCount = .infinity; a.isRemovedOnCompletion = false; a.beginTime = now - any(0...time) - time; l.add(a, forKey: key) }
        func sway(_ l: CALayer, _ v: Double) { let b = CABasicAnimation(keyPath: "position.x"); b.fromValue = -v; b.toValue = v; b.preferredFrameRateRange = Self.pace; b.isAdditive = true; b.autoreverses = true; b.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut); let t = any(1.8...3.6); b.duration = t; b.repeatCount = .infinity; b.isRemovedOnCompletion = false; b.beginTime = now - any(0...2 * t) - t; l.add(b, forKey: "sway") }
        for k in kinds {
            let pictures = k.colors.map { Self.tint(k.image, $0) }, n = min(260, max(1, Int((k.many * w / 1500 * (0.3 + amount * 1.4)).rounded())))
            if k.pack > 1 {
                let f = k.field, sheets = (0..<4).compactMap { _ in Self.draw(f.width, f.height) { c, r in
                    c.interpolationQuality = .high
                    // One in every row and in a column of its own, so a group never looks like a clump.
                    let rows = Array(0..<k.pack), cols = rows.shuffled(using: &dice)
                    for j in rows { guard let p = pictures[j % pictures.count] else { continue }; let z = any(k.size), pw = Double(p.width) / 2 * z, ph = Double(p.height) / 2 * z, fw = Double(f.width) - pw, fh = Double(f.height) - ph
                        c.setAlpha(any(k.alpha)); c.draw(p, in: CGRect(x: (Double(cols[j]) + any(0.1...0.9)) / Double(k.pack) * fw, y: (Double(j) + any(0.1...0.9)) / Double(k.pack) * fh, width: pw, height: ph)) }
                } }, m = Int((Double(n) / Double(k.pack)).rounded(.up)); guard !sheets.isEmpty else { continue }
                let half = Double(f.height) / 2 + 30, side = Double(f.width) / 2, least: Double = min(0, -drift) - side, most: Double = max(w, w - drift) + side
                for i in 0..<m {
                    let l = CALayer(), x = least + (Double(i) + any(0...1)) / Double(m) * (most - least), a = CABasicAnimation(keyPath: "position"); l.contents = sheets[i % sheets.count]; l.contentsScale = 2; l.bounds = CGRect(origin: .zero, size: f)
                    a.fromValue = NSValue(point: CGPoint(x: x, y: h + half)); a.toValue = NSValue(point: CGPoint(x: x + drift, y: -half)); l.position = CGPoint(x: x, y: h + half); add(l, a, (h + 2 * half) / any(k.speed), "go")
                    if wet { l.setAffineTransform(CGAffineTransform(rotationAngle: atan(lean))) }
                    if k.sway > 0 { sway(l, k.sway * any(0.5...1)) }
                    box.addSublayer(l)
                }
                continue
            }
            for i in 0..<n {
                let l = CALayer(), z = any(k.size); guard let p = pictures[i % pictures.count] else { continue }
                l.contents = p; l.contentsScale = 2; l.bounds = CGRect(x: 0, y: 0, width: Double(p.width) / 2 * z, height: Double(p.height) / 2 * z); l.opacity = Float(any(k.alpha)); let m = 40.0
                if self == .fireflies {
                    // Each one wanders in a loop of its own, and breathes.
                    let c = CGPoint(x: any(0...w), y: any(0.02 * h...0.78 * h)), path = CGMutablePath(); var pts: [CGPoint] = [], mid: [CGPoint] = []
                    for _ in 0..<5 { let dx: Double = any(-90...90) + wind * 30, dy: Double = any(-70...70); pts.append(CGPoint(x: Double(c.x) + dx, y: Double(c.y) + dy)) }
                    for j in 0..<5 { let p = pts[j], q = pts[(j + 1) % 5]; mid.append(CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)) }
                    path.move(to: mid[4]); for j in 0..<5 { path.addQuadCurve(to: mid[j], control: pts[j]) }
                    let a = CAKeyframeAnimation(keyPath: "position"); a.path = path; a.calculationMode = .paced; l.position = c; add(l, a, 460 / any(k.speed), "go")
                    let o = CAKeyframeAnimation(keyPath: "opacity"); o.values = [0, l.opacity, l.opacity * 0.5, l.opacity, 0]; o.keyTimes = [0, 0.3, 0.5, 0.7, 1]; add(l, o, any(3...6.5), "glow"); box.addSublayer(l); continue
                }
                let least: Double = min(0, -drift) - m, most: Double = max(w, w - drift) + m, x = any(least...most), a = CABasicAnimation(keyPath: "position"), top = CGPoint(x: x, y: h + m), low = CGPoint(x: x + drift, y: -m)
                a.fromValue = NSValue(point: up ? CGPoint(x: x, y: -m) : top); a.toValue = NSValue(point: up ? CGPoint(x: x + drift, y: h + m) : low); l.position = top; add(l, a, (h + 2 * m) / any(k.speed), "go")
                if wet { l.setAffineTransform(CGAffineTransform(rotationAngle: atan(lean))) }
                if k.sway > 0 { sway(l, k.sway * any(0.5...1)) }
                if k.spin > 0 { let r = CABasicAnimation(keyPath: "transform.rotation.z"), f = any(0...6.28); r.fromValue = f; r.toValue = f + (i % 2 == 0 ? 1 : -1) * 2 * Double.pi; add(l, r, 2 * .pi / (k.spin * any(0.5...1.2)), "spin") }
                if k.flip { let r = CABasicAnimation(keyPath: "transform.scale.x"); r.fromValue = 1; r.toValue = 0.25; r.preferredFrameRateRange = Self.pace; r.autoreverses = true; r.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut); r.duration = any(0.9...2) / max(1, k.spin); r.repeatCount = .infinity; r.isRemovedOnCompletion = false; r.beginTime = now - any(0...2) - 2; l.add(r, forKey: "flip") }
                box.addSublayer(l)
            }
        }
        if self == .storm, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let f = CALayer(); f.frame = box.bounds; f.backgroundColor = CGColor(red: 0.91, green: 0.91, blue: 0.91, alpha: 1); f.opacity = 0; box.addSublayer(f)
            // Two soft flashes now and then, never bright or fast enough to be unpleasant.
            let a = CAKeyframeAnimation(keyPath: "opacity"); a.values = [0, 0, 0.20, 0.03, 0.13, 0, 0, 0.16, 0, 0]; a.keyTimes = [0, 0.30, 0.306, 0.325, 0.334, 0.375, 0.78, 0.788, 0.83, 1]; a.duration = 19; a.repeatCount = .infinity; a.isRemovedOnCompletion = false; f.add(a, forKey: "flash")
        }
        return box
    }
}
