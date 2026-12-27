import AppKit
import CoreText
import SwiftUI

/// Large words on the desktop: the day, the time or your own, in any letters, with whatever stands out in the wallpaper in front of them.
struct WallText: Codable, Equatable {
    enum Says: String, Codable, CaseIterable, Identifiable {
        case weekday, time, date, month, both, own, none
        var id: String { rawValue }
        var title: String { ["weekday": "Day", "time": "Time", "date": "Date", "month": "Month", "both": "Date and time", "own": "Your words", "none": "Nothing"][rawValue]! }
        var ticks: Bool { self == .time || self == .both }
    }
    enum Finish: String, Codable, CaseIterable, Identifiable {
        case solid, glass, frost, outline, fade
        var id: String { rawValue }
        var title: String { ["solid": "Solid", "glass": "Clear glass", "frost": "Frosted glass", "outline": "Outline", "fade": "Fade"][rawValue]! }
    }
    enum Clock: String, Codable, CaseIterable { case mac, twelve, day }
    var on = true, lock = true
    var big = Says.weekday, small = Says.both, bigWords = "Hello", smallWords = ""
    var font = "ring", smallFont = "sf-wide"
    /// The style on the Lock Screen: the name of one, or nothing for the same as on the desktop.
    var lockStyle = ""
    /// Onset finds the place, until you move the words yourself.
    var free = true
    /// From 0, the thinnest, to 1. Sizes are the height of the large letters on a display 1117 points tall, and the small ones as a part of that.
    var weight = 0.45, size = 84.0, smallSize = 0.2, gap = 0.5
    /// Between the letters, as a part of their height.
    var space = 0.48, smallSpace = 0.12
    /// The middle of it all, from the top left.
    var x = 0.5, y = 0.2, tilt = 0.0
    var finish = Finish.solid, color = RGB.white, opacity = 1.0, shadow = 0.35
    var caps = true, clock = Clock.mac, depth = true
    var ticks: Bool { big.ticks || small.ticks }

    /// Without AM and PM in large letters, as on every large clock.
    func say(_ s: Says, _ own: String, _ d: Date, large: Bool = false) -> String {
        let f = DateFormatter(); f.locale = .autoupdatingCurrent
        func t(_ p: String) -> String { f.setLocalizedDateFormatFromTemplate(p); return f.string(from: d) }
        var hour: String { switch clock {
            case .mac: f.dateStyle = .none; f.timeStyle = .short; if large { f.dateFormat = f.dateFormat.replacingOccurrences(of: "a", with: "").trimmingCharacters(in: .whitespaces.union(.init(charactersIn: "\u{202F}\u{00A0}"))) }; return f.string(from: d)
            case .twelve: f.dateFormat = "h:mm"; return f.string(from: d)
            case .day: f.dateFormat = "HH:mm"; return f.string(from: d)
        } }
        let w: String
        switch s { case .weekday: w = t("EEEE"); case .time: w = hour; case .date: w = t("dMMMM"); case .month: w = t("LLLL"); case .both: let a = t("dMMMM"); w = a + "   " + hour; case .own: w = String(own.prefix(60)); case .none: w = "" }
        return caps ? w.localizedUppercase : w
    }
}

/// Finished designs to pick with one click. A click keeps where the words are and what they say, unless the design is a clock.
extension WallText {
    struct Style: Identifiable { let id: String, make: (inout WallText) -> Void }
    static let styles: [Style] = [
        Style(id: "Ring") { $0.font = "ring"; $0.smallFont = "sf-wide"; $0.finish = .solid; $0.size = 84; $0.space = 0.48; $0.weight = 0.45; $0.smallSize = 0.2; $0.gap = 0.5; $0.caps = true },
        Style(id: "Ring glass") { $0.font = "ring"; $0.smallFont = "sf-wide"; $0.finish = .glass; $0.size = 150; $0.space = 0.36; $0.weight = 0.7; $0.smallSize = 0.13; $0.gap = 0.3; $0.caps = true },
        Style(id: "Cut") { $0.font = "cut"; $0.smallFont = "sf-wide"; $0.finish = .glass; $0.size = 130; $0.space = 0.22; $0.weight = 0.45; $0.smallSize = 0.2; $0.gap = 0.35; $0.caps = true },
        Style(id: "Phone") { $0.font = "sf-round"; $0.smallFont = "sf-round"; $0.finish = .frost; $0.size = 210; $0.space = 0; $0.weight = 0.75; $0.smallSize = 0.1; $0.gap = 0.16; $0.big = .time; $0.small = .date; $0.caps = false },
        Style(id: "Tall") { $0.font = "sf-slim"; $0.smallFont = "sf"; $0.finish = .fade; $0.size = 300; $0.space = 0; $0.weight = 0.75; $0.smallSize = 0.08; $0.gap = 0.1; $0.big = .time; $0.small = .date; $0.caps = false },
        Style(id: "Poster") { $0.font = "Impact"; $0.smallFont = "sf-wide"; $0.finish = .solid; $0.size = 220; $0.space = 0.03; $0.weight = 0.8; $0.smallSize = 0.1; $0.gap = 0.16; $0.caps = true },
        Style(id: "Outline") { $0.font = "sf-wide"; $0.smallFont = "sf-wide"; $0.finish = .outline; $0.size = 150; $0.space = 0.06; $0.weight = 0.9; $0.smallSize = 0.13; $0.gap = 0.3; $0.caps = true },
        Style(id: "Classic") { $0.font = "Didot"; $0.smallFont = "Didot"; $0.finish = .solid; $0.size = 150; $0.space = 0.04; $0.weight = 0.3; $0.smallSize = 0.18; $0.gap = 0.35; $0.caps = false },
        Style(id: "Signature") { $0.font = "Snell Roundhand"; $0.smallFont = "sf-serif"; $0.finish = .solid; $0.size = 150; $0.space = 0; $0.weight = 0.6; $0.smallSize = 0.14; $0.gap = 0.5; $0.caps = false },
        Style(id: "Terminal") { $0.font = "sf-mono"; $0.smallFont = "sf-mono"; $0.finish = .solid; $0.size = 90; $0.space = 0.1; $0.weight = 0.3; $0.smallSize = 0.22; $0.gap = 0.5; $0.caps = false }]
    func styled(_ id: String) -> WallText { var t = self; Self.styles.first { $0.id == id }?.make(&t); return t }
    /// Which design this is, when nothing about its letters was changed by hand.
    var style: String? { Self.styles.first { styled($0.id) == self }?.id }
    /// Where they were put by hand.
    func moved(_ x: Double, _ y: Double) -> WallText { var t = self; t.x = x; t.y = y; t.free = false; return t }
    /// What the Lock Screen shows.
    var locked: WallText { lockStyle.isEmpty ? self : styled(lockStyle) }
}

/// The letters: Onset's own cut ones, the ones that come with macOS, and every other font on this Mac.
enum Letters {
    struct Group: Identifiable { let id: String, fonts: [String] }
    static let system: [(String, String)] = [("ring", "Onset Ring"), ("cut", "Onset Cut"), ("sf-wide", "SF Wide"), ("sf", "SF"), ("sf-slim", "SF Slim"), ("sf-round", "SF Rounded"), ("sf-serif", "New York"), ("sf-mono", "SF Mono")]
    static let installed = Set(NSFontManager.shared.availableFontFamilies)
    static let groups: [Group] = {
        func g(_ n: String, _ l: [String]) -> Group { Group(id: n, fonts: l.filter { f in system.contains { $0.0 == f } || installed.contains(f) }) }
        return [g("Favorites", ["ring", "cut", "sf-wide", "sf-slim", "sf-round", "sf-serif", "Futura", "Didot", "Avenir Next", "Copperplate", "DIN Condensed", "Phosphate", "Snell Roundhand"]),
                g("Futuristic", ["ring", "cut", "sf-wide", "sf-mono", "Futura", "Avenir Next", "Avenir", "Helvetica Neue", "Menlo", "Monaco", "Andale Mono", "Phosphate"]),
                g("Clean", ["sf", "sf-round", "sf-slim", "Helvetica Neue", "Avenir Next", "Gill Sans", "Optima", "Verdana", "Trebuchet MS", "Tahoma", "Geneva", "Lucida Grande", "Seravek", "Charter"]),
                g("Elegant", ["sf-serif", "Didot", "Bodoni 72", "Bodoni 72 Smallcaps", "Baskerville", "Big Caslon", "Hoefler Text", "Cochin", "Palatino", "Garamond", "Georgia", "Times New Roman", "Copperplate", "Iowan Old Style", "Athelas"]),
                g("Bold", ["Impact", "DIN Condensed", "DIN Alternate", "Avenir Next Condensed", "Arial Black", "Rockwell", "American Typewriter", "Phosphate", "Superclarendon", "Bernard MT Condensed", "Marker Felt", "PT Sans Narrow", "Oswald"]),
                g("Handwritten", ["Snell Roundhand", "Savoye LET", "Zapfino", "Apple Chancery", "Brush Script MT", "Bradley Hand", "Noteworthy", "Chalkduster", "Chalkboard SE", "SignPainter", "Trattatello", "Party LET", "Papyrus", "Luminari", "Herculanum"])]
    }()
    static let every: [String] = system.map(\.0) + installed.filter { !$0.hasPrefix(".") }.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    static func name(_ f: String) -> String { system.first { $0.0 == f }?.1 ?? f }

    /// A font in the weight nearest to the one asked for.
    static func font(_ f: String, _ z: CGFloat, _ weight: Double) -> NSFont {
        let all: [NSFont.Weight] = [.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black], w = all[min(8, max(0, Int((weight * 8).rounded())))]
        func design(_ d: NSFontDescriptor.SystemDesign) -> NSFont { let b = NSFont.systemFont(ofSize: z, weight: w); return b.fontDescriptor.withDesign(d).flatMap { NSFont(descriptor: $0, size: z) } ?? b }
        switch f {
        case "ring", "cut", "sf-wide": return NSFont.systemFont(ofSize: z, weight: w, width: .expanded)
        case "sf": return NSFont.systemFont(ofSize: z, weight: w)
        case "sf-slim": return NSFont.systemFont(ofSize: z, weight: w, width: .compressed)
        case "sf-round": return design(.rounded)
        case "sf-serif": return design(.serif)
        case "sf-mono": return design(.monospaced)
        default:
            let want = 2 + weight * 11, l = (NSFontManager.shared.availableMembers(ofFontFamily: f) ?? []).compactMap { m -> (String, Double)? in
                guard m.count > 3, let n = m[0] as? String, let k = (m[2] as? NSNumber)?.doubleValue, let t = (m[3] as? NSNumber)?.uintValue else { return nil }
                return (n, abs(k - want) + (t & NSFontTraitMask.italicFontMask.rawValue != 0 ? 40 : 0) + (t & NSFontTraitMask.condensedFontMask.rawValue != 0 ? 20 : 0)) }
            return l.min { $0.1 < $1.1 }.flatMap { NSFont(name: $0.0, size: z) } ?? NSFont(name: f, size: z) ?? NSFont.systemFont(ofSize: z, weight: w)
        }
    }
    /// A line of text as one shape, `tall` high from the foot to the top of a capital, starting at zero.
    static func path(_ s: String, _ f: String, tall: CGFloat, weight: Double, space: Double) -> CGPath {
        f == "ring" ? RingLetters.path(s, tall: tall, weight: weight, space: space) { set($0, font("sf-wide", 100, weight), tall, 0) } : f == "cut" ? cut(s, tall, weight, space) : set(s, font(f, 100, weight), tall, space)
    }
    private static func set(_ s: String, _ f: NSFont, _ tall: CGFloat, _ space: Double) -> CGPath {
        let k = tall / max(20, f.capHeight), o = CGMutablePath(), l = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: f, .kern: space * Double(tall / k)]))
        for r in CTLineGetGlyphRuns(l) as! [CTRun] {
            let n = CTRunGetGlyphCount(r); guard n > 0 else { continue }; var g = [CGGlyph](repeating: 0, count: n), p = [CGPoint](repeating: .zero, count: n); CTRunGetGlyphs(r, CFRange(), &g); CTRunGetPositions(r, CFRange(), &p)
            let used = (CTRunGetAttributes(r) as NSDictionary)[kCTFontAttributeName] as! CTFont
            for i in 0..<n { var t = CGAffineTransform(scaleX: k, y: k).translatedBy(x: p[i].x, y: p[i].y); if let c = CTFontCreatePathForGlyph(used, g[i], &t) { o.addPath(c) } }
        }
        return o
    }

    /// Onset's own letters: wide, straight and opened with small cuts. Each is a few strokes on a grid of ten by ten, two signs for a point, and A stands for ten.
    static let strokes: [Character: String] = [
        "A": "005AA0 3262", "B": "000A 2A8AA8A68525 2585A4A28020", "C": "AA2A080220A0", "D": "000A 2A8AA8A28020", "E": "0AAA 0585 00A0", "F": "AA0A07 850500", "G": "AA2A080220A0A464", "H": "000A A0AA 2585", "I": "000A",
        "J": "AAA280200204", "K": "000A AA35A0", "L": "0A02 00A0", "M": "0007 0A54AAA0", "N": "0007 0AA0 A3AA", "O": "6A2A08022080A2A88A", "P": "000A 2A8AA8A68424", "Q": "6A2A08022080A2A88A 63A0", "R": "000A 2A8AA8A68525 63A0",
        "S": "AA2A08062585A4A28000", "T": "0AAA 5750", "U": "0A022080A2AA", "V": "0A50AA", "W": "0A205780AA", "X": "0AA0 0033 77AA", "Y": "0A55AA 5250", "Z": "0AAA00A0",
        "0": "4A2A08022080A2A88A6A", "1": "083A30", "2": "0A8AA8A685250400A0", "3": "0A8AA8A685 3585A4A28000", "4": "0A04A4 8A86 8280", "5": "AA0A0686A4A28000", "6": "AA2A08022080A2A48626", "7": "0AAA40", "8": "2585A6A88A2A08062504022080A2A485", "9": "0080A2A88A2A08062484",
        ":": "0103 0709", ".": "0002", ",": "0002", "-": "0565", "–": "0565", "/": "006A", "'": "0A07", "’": "0A07", "!": "0A04 0002"]
    private static func cut(_ s: String, _ tall: CGFloat, _ weight: Double, _ space: Double) -> CGPath {
        let o = CGMutablePath(), thick = tall * (0.07 + 0.17 * weight), wide = tall * 1.18, h = tall - thick; var x: CGFloat = 0
        for c in s.uppercased() {
            if c == " " { x += tall * 0.55; continue }
            guard let d = strokes[c] else { // a letter it doesn't have comes from the wide one of macOS
                let g = set(String(c), font("sf-wide", 100, weight), tall, 0), b = g.boundingBoxOfPath; guard !b.isNull else { continue }; o.addPath(g, transform: CGAffineTransform(translationX: x - b.minX, y: 0)); x += b.width + tall * space; continue
            }
            let l = CGMutablePath(); var far = 0
            for p in d.split(separator: " ") { let n = p.compactMap { $0.hexDigitValue }; for i in stride(from: 0, to: n.count - 1, by: 2) { far = max(far, n[i]); let q = CGPoint(x: x + thick / 2 + CGFloat(n[i]) / 10 * (wide - thick), y: thick / 2 + CGFloat(n[i + 1]) / 10 * h); if i == 0 { l.move(to: q) } else { l.addLine(to: q) } } }
            // Ends that point straight out reach the full height, as the corners do.
            let b = l.copy(strokingWithWidth: thick, lineCap: .square, lineJoin: .miter, miterLimit: 3).intersection(CGPath(rect: CGRect(x: x - tall, y: 0, width: tall * 4, height: tall), transform: nil), using: .winding)
            o.addPath(b); x += CGFloat(far) / 10 * (wide - thick) + thick + tall * space
        }
        return o
    }
}

/// Draws the words once, as one picture. Nothing about them is worked out again until they change.
enum WordsArt {
    struct Piece { let image: CGImage, frame: CGRect, hidden: Double }
    /// Both lines as one shape on a display of this size, from the bottom left.
    static func shape(_ t: WallText, _ s: CGSize, _ now: Date) -> CGPath? { shapes(t, s, now)?.all }
    /// Both lines, and each alone. Parts of a letter that lie over each other become one, or their edges would show through glass.
    private static func shapes(_ t: WallText, _ s: CGSize, _ now: Date) -> (all: CGPath, big: CGPath, small: CGPath)? {
        let k = s.height / 1117, tall = CGFloat(t.size) * k, a = t.say(t.big, t.bigWords, now, large: true), b = t.say(t.small, t.smallWords, now), o = CGMutablePath()
        func add(_ w: String, _ f: String, _ z: CGFloat, _ gap: Double, top: CGFloat) -> CGFloat { guard !w.isEmpty else { return top }; let p = Letters.path(w, f, tall: z, weight: t.weight, space: gap), r = p.boundingBoxOfPath; guard !r.isNull, r.width > 0 else { return top }; o.addPath(p, transform: CGAffineTransform(translationX: -r.midX, y: top - z)); return top - z }
        let y = add(a, t.font, tall, t.space, top: 0), first = o.copy() ?? o; let rest = CGMutablePath(); _ = add(b, t.smallFont, t.big == .none ? tall : max(7, tall * t.smallSize), t.smallSpace, top: a.isEmpty ? 0 : y - tall * t.gap)
        let second = Letters.path(b, t.smallFont, tall: t.big == .none ? tall : max(7, tall * t.smallSize), weight: t.weight, space: t.smallSpace), sb = second.boundingBoxOfPath; if !b.isEmpty, !sb.isNull { let z = t.big == .none ? tall : max(7, tall * t.smallSize), top = a.isEmpty ? 0 : y - tall * t.gap; rest.addPath(second, transform: CGAffineTransform(translationX: -sb.midX, y: top - z)) }
        let r = o.boundingBoxOfPath; guard !r.isNull, r.width > 1 else { return nil }
        // Words that don't fit are drawn smaller, never cut off.
        let turn = CGAffineTransform(rotationAngle: -t.tilt * .pi / 180); var turned = turn; let v = o.copy(using: &turned)?.boundingBoxOfPath ?? r
        let fit = min(1, s.width * 0.94 / v.width, s.height * 0.8 / v.height); var m = CGAffineTransform(translationX: s.width * t.x, y: s.height * (1 - t.y)).rotated(by: -t.tilt * .pi / 180).scaledBy(x: fit, y: fit).translatedBy(x: -r.midX, y: -r.midY)
        guard let p = o.copy(using: &m) else { return nil }; let q = p.boundingBoxOfPath, side = 12 * k
        var back = CGAffineTransform(translationX: min(0, s.width - side - q.maxX) + max(0, side - q.minX), y: min(0, s.height - 36 * k - q.maxY) + max(0, side - q.minY)); var whole = m.concatenating(back); return p.copy(using: &back).flatMap { p in first.copy(using: &whole).flatMap { f in rest.copy(using: &whole).map { (p, f.normalized(using: .winding), $0.normalized(using: .winding)) } } }
    }
    /// White words can't be read on a white wallpaper, so they turn dark there. `ground` is the wallpaper as 32 by 20 grays.
    static func legible(_ t: WallText, _ ground: [UInt8]?, _ r: CGRect, _ s: CGSize) -> WallText {
        guard let g = ground, g.count == 640, t.color.luminance > 0.8 else { return t }; var sum = 0, n = 0
        for y in 0..<20 { for x in 0..<32 where r.intersects(CGRect(x: CGFloat(x) * s.width / 32, y: s.height - CGFloat(y + 1) * s.height / 20, width: s.width / 32, height: s.height / 20)) { sum += g[y * 32 + x] > 196 ? 1 : 0; n += 1 } }
        guard n > 0, sum * 100 > n * 42 else { return t }; var o = t; o.color = RGB(0.1, 0.1, 0.11); o.shadow = 0; if o.finish == .glass || o.finish == .frost { o.finish = .solid; o.opacity = min(o.opacity, 0.82) }; return o
    }
    static func draw(_ g: WallText, _ s: CGSize, scale: CGFloat, mask: CGImage? = nil, ground: [UInt8]? = nil, now: Date = Date()) -> Piece? {
        var t = mask.map { placed(g, s, $0, now: now) } ?? g
        guard let (p, big, small) = shapes(t, s, now) else { return nil }; t = legible(t, ground, p.boundingBoxOfPath, s); let k = s.height / 1117, soft = 16 * k, f = p.boundingBoxOfPath.insetBy(dx: -soft * 2, dy: -soft * 2).intersection(CGRect(origin: .zero, size: s)).integral
        guard f.width > 2, f.height > 2, let c = CGContext(data: nil, width: Int(f.width * scale), height: Int(f.height * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        c.scaleBy(x: scale, y: scale); c.translateBy(x: -f.minX, y: -f.minY); if !big.isEmpty { ink(c, big, t, k) }
        var hidden = 0.0; if t.depth, let m = mask, !big.isEmpty { hidden = behind(c, big, m, s, f, letters: t.say(t.big, t.bigWords, now, large: true).count, time: t.big == .time, limit: t.free ? most : 0.75) }
        if !small.isEmpty { var u = t; if u.finish == .fade { u.finish = .solid }; ink(c, small, u, k, tall: t.big == .none ? 1 : t.smallSize) }
        return c.makeImage().map { Piece(image: $0, frame: f, hidden: hidden) }
    }
    private static func ramp(_ l: [(CGColor, CGFloat)]) -> CGGradient { CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: l.map(\.0) as CFArray, locations: l.map(\.1))! }
    private static func ink(_ c: CGContext, _ p: CGPath, _ t: WallText, _ k: CGFloat, tall: Double = 1) {
        let b = p.boundingBoxOfPath, col = t.color.ns.cgColor, top = CGPoint(x: b.midX, y: b.maxY), low = CGPoint(x: b.midX, y: b.minY), thin = max(0.6, CGFloat(t.size * tall) * k * 0.014)
        func part(_ a: CGFloat) -> CGColor { col.copy(alpha: a)! }; func white(_ a: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: a) }
        c.setAlpha(max(0.05, t.opacity)); c.beginTransparencyLayer(auxiliaryInfo: nil)
        // The shade stays outside the letters, so clear ones stay clear.
        if t.shadow > 0, t.finish != .outline { c.saveGState(); c.addRect(b.insetBy(dx: -400, dy: -400)); c.addPath(p); c.clip(using: .evenOdd); c.setShadow(offset: CGSize(width: 0, height: -3 * k), blur: 16 * k, color: CGColor(gray: 0, alpha: t.shadow)); c.addPath(p); c.setFillColor(CGColor(gray: 0, alpha: 1)); c.fillPath(); c.restoreGState() }
        c.addPath(p); c.setFillColor(col); c.setStrokeColor(col); c.setLineJoin(.round)
        switch t.finish {
        case .solid: c.fillPath()
        case .outline: c.setLineWidth(thin * 1.5); c.strokePath()
        case .fade: c.clip(); c.drawLinearGradient(ramp([(part(1), 0), (part(0.85), 0.35), (part(0.08), 1)]), start: top, end: low, options: [])
        case .glass, .frost:
            let full: CGFloat = tall < 0.5 ? 0.62 : t.finish == .frost ? 0.4 : 0.1 // small letters are all edge, and need more to be read
            c.saveGState(); c.clip(); c.drawLinearGradient(ramp([(part(full + 0.16), 0), (part(full), 0.45), (part(full + 0.08), 1)]), start: top, end: low, options: [])
            // Light gathers along the inside of the edge, brightest at the top left, and comes back at the bottom right.
            func rim(_ w: CGFloat, _ g: CGGradient) { c.saveGState(); c.addPath(p.copy(strokingWithWidth: w, lineCap: .butt, lineJoin: .round, miterLimit: 4)); c.clip(); c.drawLinearGradient(g, start: CGPoint(x: b.midX - b.height * 0.35, y: b.maxY), end: CGPoint(x: b.midX + b.height * 0.35, y: b.minY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]); c.restoreGState() }
            rim(thin * 9, ramp([(white(0.16), 0), (white(0.02), 0.5), (white(0.12), 1)])); rim(thin * 4.5, ramp([(white(0.24), 0), (white(0.05), 0.5), (white(0.18), 1)])); rim(thin * 2.1, ramp([(part(1), 0), (part(0.6), 0.5), (part(0.92), 1)]))
            c.restoreGState()
        }
        c.endTransparencyLayer(); c.setAlpha(1)
    }
    /// How much of the words may disappear before they get hard to read: all in all, and of any one letter.
    static let most = 0.6, mostOfOne = 0.72
    /// A word is still read when somebody stands in front of its middle, as on a poster. Its first and last letters stay clear, and most of the others can be seen. A time needs every number.
    static func reads(_ lost: [Double], time: Bool, easy: Bool = false) -> Bool {
        if time || lost.count < 4 { return !lost.contains { $0 > (easy ? 0.76 : 0.62) } }
        return lost.first! < 0.45 && lost.last! < 0.45 && lost.filter { $0 > mostOfOne }.count <= max(1, lost.count / (easy ? 2 : 3))
    }
    /// The mask of the wallpaper as this display shows it, one byte for every few points, from the top left.
    private static func veil(_ m: CGImage, _ s: CGSize, _ f: CGRect, _ q: CGFloat) -> (CGContext, Int, Int)? {
        let w = Int(f.width / q), h = Int(f.height / q); guard w > 4, h > 4, let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        g.scaleBy(x: 1 / q, y: 1 / q); g.translateBy(x: -f.minX, y: -f.minY); let z = max(s.width / CGFloat(m.width), s.height / CGFloat(m.height)), iw = CGFloat(m.width) * z, ih = CGFloat(m.height) * z
        g.interpolationQuality = .high; g.draw(m, in: CGRect(x: (s.width - iw) / 2, y: (s.height - ih) / 2, width: iw, height: ih)); return (g, w, h)
    }
    /// Leaves the large words out where something in the wallpaper stands in front of them, with a clean edge. The small ones always stay in front, so the time can be read. When that would hide too much, nothing goes behind it.
    private static func behind(_ c: CGContext, _ p: CGPath, _ m: CGImage, _ s: CGSize, _ f: CGRect, letters: Int, time: Bool, limit: Double) -> Double {
        guard let (a, w, h) = veil(m, s, f, 1), let (b, _, _) = veil(m, s, f, 1), let x = a.data?.assumingMemoryBound(to: UInt8.self), let y = b.data?.assumingMemoryBound(to: UInt8.self) else { return 0 }
        b.setFillColor(gray: 0, alpha: 1); b.fill(f); b.addPath(p); b.setFillColor(gray: 1, alpha: 1); b.fillPath()
        let r = p.boundingBoxOfPath, left = Int(r.minX - f.minX), step = max(1, Int(r.width) / max(1, letters))
        var hit = 0.0, all = 0.0, o = [UInt8](repeating: 0, count: w * h * 4), one = [Double](repeating: 0, count: w / step + 2), of = one
        for n in 0..<w * h { let v = min(1, max(0, (Double(x[n]) / 255 - 0.36) / 0.28)); o[n * 4 + 3] = UInt8(v * 255); if y[n] > 127 { all += 1; hit += v; let b = max(0, n % w - left) / step; one[b] += v; of[b] += 1 } }
        let gone = hit / max(1, all); guard gone > 0.004, gone < limit, limit > most || reads(zip(one, of).filter { $1 > all * 0.03 }.map { max(0, $0 / $1 - 0.06) }, time: time, easy: true) else { return 0 }
        guard let i = CGDataProvider(data: Data(o) as CFData).flatMap({ CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent) }) else { return 0 }
        c.saveGState(); c.setBlendMode(.destinationOut); c.interpolationQuality = .high; c.draw(i, in: f); c.restoreGState(); return gone
    }
    /// Places already found, so the search runs once for a wallpaper and a style and never each minute.
    private static var found: [String: (Double, Double, Double)] = [:]
    private static let gate = NSLock()
    /// Finds where the words go partly behind what stands out and can still be read: near where they were, a little larger if that helps. Words you moved yourself stay where you put them.
    static func placed(_ t: WallText, _ s: CGSize, _ m: CGImage, now: Date) -> WallText {
        guard t.depth, t.free, t.tilt == 0, t.big != .none else { return t }
        let count = t.say(t.big, t.bigWords, now, large: true).count, key = "\(ObjectIdentifier(m).hashValue) \(m.width) \(s) \(t.font) \(t.size) \(t.weight) \(t.space) \(t.big) \(t.big == .time ? "\(count)" : t.say(t.big, t.bigWords, now, large: true)) \(t.smallSize) \(t.gap) \(t.small) \(t.x) \(t.y)"
        gate.lock(); let old = found[key]; gate.unlock(); func with(_ v: (Double, Double, Double)) -> WallText { var n = t; n.x = v.0; n.y = v.1; n.size = v.2; return n }
        if let old { return with(old) }
        let q: CGFloat = 8, room = CGRect(origin: .zero, size: s); var best = (t.x, t.y, t.size), score = 0.9
        if let (a, w, h) = veil(m, s, room, q), let mask = a.data?.assumingMemoryBound(to: UInt8.self) {
            // First the best places only. When there is none, a little more may be hidden.
            // When nothing fits, they stand beside it: words never lie over whoever is in the picture.
            for (easy, beside) in [(false, false), (true, false), (true, true)] where score == 0.9 { for grow in beside ? [1, 0.8, 0.62, 0.48] : [1, 1.35, 1.8, 2.4, 3.1, 3.9] {
                var n = t; n.x = 0.5; n.y = 0.5; n.size = min(420, t.size * grow); guard let (all, big, small) = shapes(n, s, now) else { continue }; let r = all.boundingBoxOfPath, rb = big.boundingBoxOfPath
                func dots(_ p: CGPath) -> [(Int, Int)] { guard !p.isEmpty, let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return [] }; g.scaleBy(x: 1 / q, y: 1 / q); g.addPath(p); g.setFillColor(gray: 1, alpha: 1); g.fillPath(); let d = g.data!.assumingMemoryBound(to: UInt8.self); return (0..<w * h).compactMap { d[$0] > 90 ? ($0 % w, $0 / w) : nil } }
                // A few hundred dots of the letters say as much as all of them, in a fraction of the time.
                func some(_ l: [(Int, Int)], _ most: Int) -> [(Int, Int)] { l.count <= most ? l : (0..<most).map { l[$0 * l.count / most] } }
                let ink = some(dots(big), 420), low = some(dots(small), 80); guard ink.count > 20 else { continue }; let step = max(1, Double(rb.width / q) / Double(max(1, count))), x0 = Double(rb.minX / q), mid = Double((s.height - rb.midY) / q)
                // It stays off the edges, the menu bar and the Dock.
                let fromX = Int((s.width * 0.04 - r.minX) / q), toX = Int((s.width * 0.96 - r.maxX) / q), up = Int((s.height - r.maxY - s.height * 0.07) / q), down = Int((r.minY - s.height * 0.13) / q)
                for dy in stride(from: -up, through: max(-up, down), by: 2) { for dx in stride(from: fromX, through: max(fromX, toX), by: 4) {
                    var hit = 0.0, foot = 0.0, loose = 0.0, one = [Double](repeating: 0, count: count + 2), of = one
                    for (i, j) in ink { let x = i + dx, y = j + dy; guard x >= 0, x < w, y >= 0, y < h else { continue }; let v = mask[y * w + x], k = min(count + 1, max(0, Int((Double(i) - x0) / step))); of[k] += 1; if v > 127 { hit += 1; one[k] += 1; if Double(j) > mid { foot += 1 } }; if v > 40, v < 215 { loose += 1 } }
                    let c = Double(ink.count), gone = hit / c; guard beside ? gone < 0.02 : gone > 0.08, gone < (t.big == .time ? 0.36 : easy ? most - 0.04 : 0.47), loose / c < (easy ? 0.2 : 0.09), reads(zip(one, of).filter { $1 > c * 0.03 }.map { $0 / $1 }, time: t.big == .time, easy: easy) else { continue }
                    let over = Double(low.reduce(0) { n, p in let x = p.0 + dx, y = p.1 + dy; return n + (x >= 0 && x < w && y >= 0 && y < h && mask[y * w + x] > 90 ? 1 : 0) }) / Double(max(1, low.count)), px = 0.5 + Double(dx) * q / s.width, py = 0.5 + Double(dy) * q / s.height
                    // In the middle and in the upper half, as on a poster, and never tucked away in a corner.
                    let bad = (beside ? 0 : 0.6 * abs(gone - 0.3)) + (beside ? 0.3 : 0.8) * abs(px - t.x) + 0.7 * abs(py - t.y) + (py > 0.55 ? 0.35 : 0) + 0.35 * loose / c + (beside ? 0.5 : 0.12) * over + 0.03 * abs(log2(grow)) + 0.06 * (1 - foot / max(1, hit))
                    if bad < score { score = bad; best = (px, py, n.size) }
                } }
            } }
        }
        gate.lock(); if found.count > 60 { found = [:] }; found[key] = best; gate.unlock(); return with(best)
    }

    /// One line for the Lock Screen, in the letters and the finish of the desktop.
    static func line(_ w: String, _ t: WallText, small: Bool, tall: CGFloat, wide: CGFloat, plain: Bool, scale: CGFloat = 2) -> NSImage? {
        var o = t; o.finish = plain ? .solid : t.finish; if plain { o.color = .white; o.shadow = 0; o.opacity = 1 }; o.big = .own; o.bigWords = w; o.small = .none; o.caps = false; o.tilt = 0; o.x = 0.5; o.y = 0.5; if small { o.font = t.smallFont; o.space = t.smallSpace; if o.finish == .fade { o.finish = .solid } }
        o.size = Double(tall); let s = CGSize(width: wide, height: 1117); return draw(o, s, scale: scale).map { NSImage(cgImage: $0.image, size: $0.frame.size) }
    }
}

/// Keeps the words on every desktop: one small still picture just over the wallpaper and under the icons. It is drawn again when the minute, the day or the design changes, and only while somebody can see it.
final class WallWords {
    static let shared = WallWords()
    private var walls: [(NSScreen, NSWindow)] = [], timer: Timer?, soon: DispatchWorkItem?, started = false, last = "", eyes: Any?
    private var t: WallText { Tools.shared.text }
    var windows: [NSWindow] { walls.map(\.1) }
    func start() {
        guard !started else { return }; started = true; let n = NotificationCenter.default, w = NSWorkspace.shared.notificationCenter
        for x in [NSApplication.didChangeScreenParametersNotification, .NSCalendarDayChanged, NSLocale.currentLocaleDidChangeNotification, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange] { n.addObserver(forName: x, object: nil, queue: .main) { [weak self] _ in self?.refresh() } }
        w.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.refresh() }; w.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.picture() }
        // macOS says this when you choose another picture.
        DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.desktop"), object: nil, queue: .main) { [weak self] _ in DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.mark = ""; self?.picture() } }
        eyes = n.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak self] e in guard let self, let o = e.object as? NSWindow, self.walls.contains(where: { $0.1 === o }), o.occlusionState.contains(.visible) else { return }; self.tick() }
        refresh()
    }
    /// The moment after a change, so that a slider moves smoothly.
    func refresh() { guard started, soon == nil else { return }; let g = DispatchWorkItem { [weak self] in self?.soon = nil; self?.make() }; soon = g; DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: g) }
    private func said(_ d: Date) -> String { t.say(t.big, t.bigWords, d) + "\n" + t.say(t.small, t.smallWords, d) }
    private func tick() { if said(Date()) != last { make() } }
    private func make() {
        timer?.invalidate(); timer = nil; guard t.on else { walls.forEach { $0.1.orderOut(nil) }; walls = []; last = ""; return }
        let now = Date(); last = said(now); let old = walls; walls = []; let m = t.depth ? Self.mask() : nil
        for s in NSScreen.screens {
            guard let p = WordsArt.draw(t, s.frame.size, scale: s.backingScaleFactor, mask: m, ground: ground, now: now) else { continue }
            let r = p.frame.offsetBy(dx: s.frame.minX, dy: s.frame.minY), w = old.first { $0.0 == s }?.1 ?? Self.window(r); CATransaction.begin(); CATransaction.setDisableActions(true); w.setFrame(r, display: false); w.contentView?.layer?.contents = p.image; w.contentView?.layer?.contentsScale = s.backingScaleFactor; CATransaction.commit(); w.orderFrontRegardless(); walls.append((s, w))
        }
        for o in old where !walls.contains(where: { $0.1 === o.1 }) { o.1.orderOut(nil) }
        guard t.ticks else { return }
        let next = Calendar.current.nextDate(after: now, matching: DateComponents(second: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(60), k = Timer(fire: next, interval: 60, repeats: true) { [weak self] _ in guard let self, self.walls.contains(where: { $0.1.occlusionState.contains(.visible) }) else { return }; self.tick() }; k.tolerance = 0.4; RunLoop.main.add(k, forMode: .common); timer = k
    }
    static func window(_ r: NSRect) -> NSWindow {
        let w = NSWindow(contentRect: r, styleMask: .borderless, backing: .buffered, defer: false), v = NSView(frame: NSRect(origin: .zero, size: r.size)), l = CALayer(); l.contentsGravity = .resize; v.layer = l; v.wantsLayer = true; w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.ignoresMouseEvents = true; w.animationBehavior = .none; w.isExcludedFromWindowsMenu = true
        w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow))); w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]; w.contentView = v; return w
    }

    // MARK: What stands in front

    /// What stands out in the wallpaper in use, whether it moves or not.
    static func mask() -> CGImage? {
        let id = Tools.shared.wall.id; if LiveWall.has(id) { if !FileManager.default.fileExists(atPath: Depth.file(id).path) { Depth.ready(id) }; return Depth.saved(id) }
        if !shared.looked { shared.look() }; return shared.front
    }
    /// Your own wallpaper picture, when macOS lets Onset read it without asking you.
    static func still() -> URL? {
        guard let s = NSScreen.main, let u = NSWorkspace.shared.desktopImageURL(for: s), u.isFileURL, !asks(u) else { return nil }; return u
    }
    static func asks(_ u: URL) -> Bool { let p = u.standardizedFileURL.path, h = NSHomeDirectory(); return ["Desktop", "Documents", "Downloads", "Library/Mobile Documents", "Library/CloudStorage"].contains { p.hasPrefix(h + "/" + $0 + "/") } || p.hasPrefix("/Volumes/") }
    /// What stands out in a normal wallpaper is looked for once for each picture, in the background, and kept. After that it is only a small file, and the words stay one still picture, so depth costs nothing while you work.
    private static let shelf = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("\(Bundle.main.bundleIdentifier ?? "Onset")/Depth", isDirectory: true)
    private(set) var ground: [UInt8]?
    private var front: CGImage?, looked = false, looking = false, pictured = "", mark = ""
    private func look() {
        guard !looking, !KeyTap.quiet, let p = Wallpaper.place() else { return }; looking = true
        let was = mark
        DispatchQueue.global(qos: .utility).async {
            // Going from one desktop to another with the same wallpaper reads nothing.
            let now = Wallpaper.mark(p); if now == was { DispatchQueue.main.async { self.looking = false }; return }
            var name = "", front: CGImage?, tones: (RGB, RGB)?, ground: [UInt8]?
            autoreleasepool {
                guard let i = Wallpaper.read(p, most: 1280) else { return }; name = Wallpaper.name(i); tones = Wallpaper.tones(i); ground = Wallpaper.points(i); guard p.live == nil else { return }
                let f = Self.shelf.appendingPathComponent(name + ".png")
                if let d = try? Data(contentsOf: f) { front = d.isEmpty ? nil : NSBitmapImageRep(data: d)?.cgImage; return }
                front = Depth.find(i); try? FileManager.default.createDirectory(at: Self.shelf, withIntermediateDirectories: true); try? (front.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) } ?? Data()).write(to: f, options: .atomic)
            }
            DispatchQueue.main.async {
                self.looking = false; self.looked = true; self.mark = name.isEmpty ? "" : now; if let tones { Backdrops.shared.suit(tones) }; guard !name.isEmpty, name != self.pictured else { return }
                self.ground = ground; self.pictured = name; self.front = front; self.refresh(); Vista.shared.changed()
            }
        }
    }
    /// Another desktop or another picture. Skipped when nothing uses it.
    func picture() { guard t.on || Prefs.shared.bar.suits || MainWindow.shared.visible else { looked = false; return }; look() }
}
