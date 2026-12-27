import AppKit
import SwiftUI

/// The words on the Lock Screen. Every line is drawn once, as a picture, and macOS moves the pictures. Between two lines Onset does nothing at all,
/// so the words stay smooth however busy the Mac is.
struct SungColumn: NSViewRepresentable {
    let size: CGFloat, height: CGFloat; var middle = false, after = 8
    @ObservedObject var l = Lyrics.shared
    @ObservedObject var m = Media.shared
    /// The lines on show: the one before, the one being sung, and as many after it as could fit.
    static func span(_ now: Int?, _ count: Int, after: Int = 8) -> Range<Int> { let i = now ?? 0; return max(0, i - 1)..<max(0, min(count, i + after + 1)) }
    /// How bright a line is, by how far it is from the one being sung.
    static func light(_ far: Int, middle: Bool) -> Double { far == 0 ? 1 : far < 0 ? (middle ? 0.5 : 0.28) : max(0.24, (middle ? 0.78 : 0.55) - Double(far - 1) * (middle ? 0.1 : 0.05)) }
    func makeNSView(context: Context) -> SungPane { SungPane() }
    func updateNSView(_ v: SungPane, context: Context) { v.set(l.lines, l.now, size: size, middle: middle, after: after, playing: m.playing) }
}

final class SungPane: NSView {
    /// One line of a song, which can take up several rows.
    private final class Line {
        struct Row { let text: CTLine, wide: CGFloat, from: Int, to: Int }
        let lyric: Lyric; var rows: [Row] = [], y: CGFloat = 0, tall: CGFloat = 0
        /// Its pictures, only while it is near the one being sung. The bright ones lie over the dim ones and are uncovered word by word.
        var layer: CALayer?, dim: [CALayer] = [], lit: [CALayer] = [], light = 0.0
        init(_ l: Lyric) { lyric = l }
    }
    private var lines: [Line] = [], of: [Lyric] = [], now: Int?, size: CGFloat = 0, middle = false, after = 8, playing = false, laid: CGSize = .zero, watch: Any?
    private var step: CGFloat { size * 1.2 }
    private var gap: CGFloat { size * (middle ? 0.36 : 0.52) }
    /// Room around each picture for its shadow.
    private let edge: CGFloat = 16
    override var isFlipped: Bool { true }
    override init(frame f: NSRect) { super.init(frame: f); wantsLayer = true; layer?.masksToBounds = false; setAccessibilityElement(true); setAccessibilityRole(.staticText); watch = Media.shared.moved.sink { [weak self] in self?.fill() } }
    required init?(coder: NSCoder) { nil }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func layout() { super.layout(); if laid != bounds.size, bounds.width > 20 { laid = bounds.size; build() } }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); if laid != .zero { build() } }

    func set(_ l: [Lyric], _ n: Int?, size s: CGFloat, middle c: Bool, after a: Int, playing p: Bool) {
        let fresh = l != of || s != size || c != middle || a != after; let sings = p != playing; of = l; size = s; middle = c; after = a; playing = p
        if fresh { now = n; if laid != .zero { build() } } else if n != now { now = n; move() } else if sings { fill() }
        setAccessibilityValue(n.flatMap { l.indices.contains($0) ? l[$0].text : nil } ?? "")
    }
    /// A click on a line goes there.
    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil); guard let i = shown.first(where: { p.y >= top($0) && p.y < top($0) + lines[$0].tall }) else { return }; Media.shared.seek(max(0, lines[i].lyric.at - Lyrics.shared.shift))
    }

    // MARK: Where things go

    private func build() {
        layer?.sublayers?.forEach { $0.removeFromSuperlayer() }; let f = NSFont.systemFont(ofSize: size, weight: .bold), wide = bounds.width; var y: CGFloat = 0
        lines = of.map { x in
            let n = Line(x), s = x.text.isEmpty ? "♪" : x.text, a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: NSColor.white, .init(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)]), t = CTTypesetterCreateWithAttributedString(a); var i = 0
            while i < a.length { let k = max(1, CTTypesetterSuggestLineBreak(t, i, Double(wide))), r = CTTypesetterCreateLine(t, CFRange(location: i, length: k)); n.rows.append(.init(text: r, wide: min(wide, CGFloat(CTLineGetTypographicBounds(r, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(r))), from: i, to: i + k)); i += k }
            n.y = y; n.tall = CGFloat(n.rows.count) * step; y += n.tall + gap; return n
        }
        CATransaction.begin(); CATransaction.setDisableActions(true); for i in shown { place(i, still: true) }; CATransaction.commit(); fill()
    }
    private var shown: Range<Int> { SungColumn.span(now, lines.count, after: after) }
    /// The line being sung always stands at the same height, with room for one before it.
    private func top(_ i: Int) -> CGFloat { lines[i].y - lines[min(now ?? 0, lines.count - 1)].y + size * (middle ? 0.2 : 0.4) + (now == nil || lines.count < 2 ? 0 : step + gap) }
    private func light(_ i: Int) -> Double {
        guard shown.contains(i) else { return 0 }; let y = top(i), low = y + lines[i].tall; if y < -step * 0.6 { return 0 }
        // The last ones fade toward the bottom, and what doesn't fit isn't there.
        let k = middle ? (low > bounds.height + size * 0.3 ? 0 : 1) : min(1, max(0, Double((bounds.height - low) / (bounds.height * 0.2)) + 0.15)); return SungColumn.light(i - (now ?? -1), middle: middle) * (low > bounds.height + size * 0.3 ? 0 : k)
    }
    private func picture(_ r: Line.Row) -> CGImage? {
        let q = window?.backingScaleFactor ?? 2, w = r.wide + edge * 2, h = step + edge * 2; guard let c = CGContext(data: nil, width: Int(ceil(w * q)), height: Int(ceil(h * q)), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.scaleBy(x: q, y: q); c.setShadow(offset: CGSize(width: 0, height: -q), blur: (middle ? 6 : 9) * q, color: CGColor(gray: 0, alpha: middle ? 0.6 : 0.34)); c.textPosition = CGPoint(x: edge, y: edge + size * 0.27); CTLineDraw(r.text, c); return c.makeImage()
    }
    private func draw(_ i: Int) -> CALayer {
        let n = lines[i]; if let l = n.layer { return l }
        let l = CALayer(); l.allowsGroupOpacity = false; l.anchorPoint = CGPoint(x: middle ? 0.5 : 0, y: 0.5); l.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: n.tall); n.dim = []; n.lit = []
        for (j, r) in n.rows.enumerated() {
            let g = picture(r), f = CGRect(x: (middle ? (bounds.width - r.wide) / 2 : 0) - edge, y: CGFloat(j) * step - edge, width: r.wide + edge * 2, height: step + edge * 2)
            for bright in n.lyric.words.isEmpty ? [false] : [false, true] { let p = CALayer(); p.contentsScale = window?.backingScaleFactor ?? 2; p.contents = g; p.frame = f; l.addSublayer(p); if bright { p.isHidden = true; n.lit.append(p) } else { n.dim.append(p) } }
        }
        l.opacity = 0; n.light = 0; layer?.addSublayer(l); n.layer = l; return l
    }

    // MARK: Moving

    private static func spring(_ key: String, _ from: Any?, _ to: Any?, _ wait: Double) -> CAAnimation {
        let a = CASpringAnimation(keyPath: key); a.mass = 1; a.stiffness = 110; a.damping = 18.4; a.fromValue = from; a.toValue = to; a.duration = a.settlingDuration; a.beginTime = CACurrentMediaTime() + wait; a.fillMode = .backwards; return a
    }
    private func place(_ i: Int, still: Bool, wait: Double = 0) {
        let n = lines[i], new = n.layer == nil, l = draw(i), at = CGPoint(x: middle ? bounds.width / 2 : 0, y: top(i) + n.tall / 2), k: CGFloat = i == now ? 1 : 0.95, o = light(i), big = CATransform3DMakeScale(k, k, 1), was = l.presentation() ?? l
        if still || Island.calm { l.position = at; l.transform = big; l.opacity = Float(o); n.light = o; return }
        // A line that comes in starts one step lower and rises with the others.
        let from = new ? CGPoint(x: at.x, y: at.y + step) : was.position; l.add(Self.spring("position", NSValue(point: from), NSValue(point: at), wait), forKey: "at"); l.position = at
        l.add(Self.spring("transform", NSValue(caTransform3D: new ? big : was.transform), NSValue(caTransform3D: big), wait), forKey: "size"); l.transform = big
        let f = CABasicAnimation(keyPath: "opacity"); f.fromValue = was.opacity; f.toValue = Float(o); f.duration = o == 0 ? 0.18 : 0.26; f.timingFunction = CAMediaTimingFunction(name: .easeOut); l.add(f, forKey: "light"); l.opacity = Float(o); n.light = o
    }
    private func move() {
        guard !lines.isEmpty, laid != .zero else { return }; let r = shown, i0 = now ?? 0; CATransaction.begin(); CATransaction.setDisableActions(true)
        for i in lines.indices where r.contains(i) || lines[i].layer != nil {
            if !r.contains(i), lines[i].light == 0 { lines[i].layer?.removeFromSuperlayer(); lines[i].layer = nil; continue }
            // Each line leaves a moment after the one above it.
            place(i, still: false, wait: min(0.2, Double(max(0, i - i0)) * 0.03))
        }
        CATransaction.commit(); fill()
    }
    /// Uncovers the line being sung, word by word, exactly when the file says. A file that only knows when a line starts lights the whole line: a guess would be out of time.
    private func fill() {
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        for (i, n) in lines.enumerated() where n.layer != nil && !n.lyric.words.isEmpty {
            let on = i == now; for d in n.dim { d.opacity = on ? 0.45 : 1 }
            let t = Media.shared.position + Lyrics.shared.shift
            for (j, p) in n.lit.enumerated() {
                p.mask?.removeAllAnimations(); p.isHidden = !on; guard on else { p.mask = nil; continue }
                let steps = Self.steps(n.lyric, n.rows[j].from, n.rows[j].to) { CGFloat(CTLineGetOffsetForStringIndex(n.rows[j].text, $0, nil)) }, soft = size * 0.7, w = p.bounds.width
                let g = (p.mask as? CAGradientLayer) ?? { let g = CAGradientLayer(); g.colors = [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)]; g.startPoint = CGPoint(x: 0, y: 0.5); g.endPoint = CGPoint(x: 1, y: 0.5); g.anchorPoint = CGPoint(x: 1, y: 0); p.mask = g; return g }()
                g.bounds = CGRect(x: 0, y: 0, width: w + soft * 2, height: p.bounds.height); g.locations = [0, NSNumber(value: Double((w + soft) / (w + soft * 2))), 1]
                let x = { (v: CGFloat) in self.edge + (v <= 0 ? -self.edge : v + soft * 0.5) }, here = Self.reach(steps, t); g.position = CGPoint(x: x(here), y: 0)
                guard playing, let first = steps.first, let last = steps.last, last.0 > t, last.0 > first.0 else { continue }
                let a = CAKeyframeAnimation(keyPath: "position.x"), long = last.0 - first.0; a.values = steps.map { x($0.1) }; a.keyTimes = steps.map { NSNumber(value: ($0.0 - first.0) / long) }; a.duration = long; a.beginTime = CACurrentMediaTime() + first.0 - t; a.fillMode = .both; a.isRemovedOnCompletion = false; g.add(a, forKey: "sung")
            }
        }
    }
    /// When the light reaches which place in a row: at the start and the end of each word in it.
    static func steps(_ l: Lyric, _ from: Int, _ to: Int, _ place: (Int) -> CGFloat) -> [(Double, CGFloat)] {
        var o: [(Double, CGFloat)] = [], i = 0
        for (k, w) in l.words.enumerated() {
            let a = i, n = (w.text as NSString).length, b = a + n; i = b; guard n > 0, b > from, a < to else { continue }
            // A word lasts until the next one, but a long pause after it isn't sung.
            let end = min(k + 1 < l.words.count ? l.words[k + 1].at : w.at + 0.5, w.at + 0.25 + Double(n) * 0.16)
            for (t, x) in [(w.at, place(max(a, from))), (max(w.at + 0.05, end), place(min(b, to)))] { o.append((max(t, (o.last?.0 ?? -1) + 0.001), max(x, o.last?.1 ?? 0))) }
        }
        return o
    }
    static func reach(_ s: [(Double, CGFloat)], _ t: Double) -> CGFloat {
        guard let a = s.first, let z = s.last, t > a.0 else { return 0 }; guard t < z.0, let i = s.firstIndex(where: { $0.0 > t }), i > 0 else { return z.1 }; let p = s[i - 1], q = s[i]; return p.1 + (q.1 - p.1) * CGFloat((t - p.0) / max(0.001, q.0 - p.0))
    }
}
