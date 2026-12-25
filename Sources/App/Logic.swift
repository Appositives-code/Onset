import Foundation

// Everything here is plain calculation with no Mac frameworks, so it can be tested anywhere.

// MARK: Window layouts

/// The places a window can be sent. Units run from 0 to 1 with y pointing down.
enum Snap: String, Codable, CaseIterable, Identifiable {
    case left, right, top, bottom, centerHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, centerThird, rightThird, leftTwoThirds, centerTwoThirds, rightTwoThirds
    case topThird, middleThird, bottomThird, topTwoThirds, bottomTwoThirds
    case quarter1, quarter2, quarter3, quarter4, row1, row2, row3, row4
    case sixth1, sixth2, sixth3, sixth4, sixth5, sixth6
    case maximize, almost, center, restore, nextDisplay, previousDisplay, fullScreen
    var id: String { rawValue }
    var title: String {
        switch self {
        case .left: return "Left half"; case .right: return "Right half"; case .top: return "Top half"; case .bottom: return "Bottom half"; case .centerHalf: return "Center half"
        case .topLeft: return "Top left"; case .topRight: return "Top right"; case .bottomLeft: return "Bottom left"; case .bottomRight: return "Bottom right"
        case .leftThird: return "Left third"; case .centerThird: return "Center third"; case .rightThird: return "Right third"
        case .leftTwoThirds: return "Left two thirds"; case .centerTwoThirds: return "Center two thirds"; case .rightTwoThirds: return "Right two thirds"
        case .topThird: return "Top third"; case .middleThird: return "Middle third"; case .bottomThird: return "Bottom third"; case .topTwoThirds: return "Top two thirds"; case .bottomTwoThirds: return "Bottom two thirds"
        case .quarter1: return "First column of four"; case .quarter2: return "Second column of four"; case .quarter3: return "Third column of four"; case .quarter4: return "Fourth column of four"
        case .row1: return "First row of four"; case .row2: return "Second row of four"; case .row3: return "Third row of four"; case .row4: return "Fourth row of four"
        case .sixth1: return "Top left sixth"; case .sixth2: return "Top center sixth"; case .sixth3: return "Top right sixth"; case .sixth4: return "Bottom left sixth"; case .sixth5: return "Bottom center sixth"; case .sixth6: return "Bottom right sixth"
        case .maximize: return "Fill the screen"; case .almost: return "Almost fill"; case .center: return "Center"; case .restore: return "Put back"
        case .nextDisplay: return "Next display"; case .previousDisplay: return "Previous display"; case .fullScreen: return "Full screen"
        }
    }
    var unit: CGRect? {
        func r(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
        let t = 1.0 / 3
        switch self {
        case .left: return r(0, 0, 0.5, 1); case .right: return r(0.5, 0, 0.5, 1); case .top: return r(0, 0, 1, 0.5); case .bottom: return r(0, 0.5, 1, 0.5); case .centerHalf: return r(0.25, 0, 0.5, 1)
        case .topLeft: return r(0, 0, 0.5, 0.5); case .topRight: return r(0.5, 0, 0.5, 0.5); case .bottomLeft: return r(0, 0.5, 0.5, 0.5); case .bottomRight: return r(0.5, 0.5, 0.5, 0.5)
        case .leftThird: return r(0, 0, t, 1); case .centerThird: return r(t, 0, t, 1); case .rightThird: return r(2 * t, 0, t, 1)
        case .leftTwoThirds: return r(0, 0, 2 * t, 1); case .centerTwoThirds: return r(t / 2, 0, 2 * t, 1); case .rightTwoThirds: return r(t, 0, 2 * t, 1)
        case .topThird: return r(0, 0, 1, t); case .middleThird: return r(0, t, 1, t); case .bottomThird: return r(0, 2 * t, 1, t); case .topTwoThirds: return r(0, 0, 1, 2 * t); case .bottomTwoThirds: return r(0, t, 1, 2 * t)
        case .quarter1: return r(0, 0, 0.25, 1); case .quarter2: return r(0.25, 0, 0.25, 1); case .quarter3: return r(0.5, 0, 0.25, 1); case .quarter4: return r(0.75, 0, 0.25, 1)
        case .row1: return r(0, 0, 1, 0.25); case .row2: return r(0, 0.25, 1, 0.25); case .row3: return r(0, 0.5, 1, 0.25); case .row4: return r(0, 0.75, 1, 0.25)
        case .sixth1: return r(0, 0, t, 0.5); case .sixth2: return r(t, 0, t, 0.5); case .sixth3: return r(2 * t, 0, t, 0.5); case .sixth4: return r(0, 0.5, t, 0.5); case .sixth5: return r(t, 0.5, t, 0.5); case .sixth6: return r(2 * t, 0.5, t, 0.5)
        case .maximize: return r(0, 0, 1, 1)
        default: return nil
        }
    }
    /// Pressing the same side again steps through half, two thirds and a third.
    func next(_ again: Int) -> Snap {
        switch self {
        case .left: return [.left, .leftTwoThirds, .leftThird][again % 3]
        case .right: return [.right, .rightTwoThirds, .rightThird][again % 3]
        case .top: return [.top, .topTwoThirds, .topThird][again % 3]
        case .bottom: return [.bottom, .bottomTwoThirds, .bottomThird][again % 3]
        default: return self
        }
    }
    /// The finished frame. `gap` separates neighboring windows and `edge` keeps them off the sides of the screen.
    func frame(in s: CGRect, window w: CGRect, gap: Double = 0, edge: Double = 0, almost k: Double = 0.9) -> CGRect? {
        let a = s.insetBy(dx: edge, dy: edge)
        switch self {
        case .almost: let x = min(1, max(0.5, k)); return CGRect(x: a.midX - a.width * x / 2, y: a.midY - a.height * x / 2, width: a.width * x, height: a.height * x)
        case .center: let ww = min(w.width, a.width), h = min(w.height, a.height); return CGRect(x: a.midX - ww / 2, y: a.midY - h / 2, width: ww, height: h)
        default:
            guard let u = unit else { return nil }
            let h = gap / 2, e = 0.001
            let x0 = a.minX + a.width * u.minX + (u.minX > e ? h : 0), x1 = a.minX + a.width * u.maxX - (u.maxX < 1 - e ? h : 0)
            let y0 = a.minY + a.height * u.minY + (u.minY > e ? h : 0), y1 = a.minY + a.height * u.maxY - (u.maxY < 1 - e ? h : 0)
            return CGRect(x: x0.rounded(), y: y0.rounded(), width: (x1 - x0).rounded(), height: (y1 - y0).rounded())
        }
    }
    /// Moves a frame to another screen, keeping its place and share of the space.
    static func carry(_ w: CGRect, from a: CGRect, to b: CGRect) -> CGRect {
        guard a.width > 0, a.height > 0 else { return b }
        let ww = min(b.width, w.width / a.width * b.width), h = min(b.height, w.height / a.height * b.height)
        let x = b.minX + (w.minX - a.minX) / a.width * b.width, y = b.minY + (w.minY - a.minY) / a.height * b.height
        return CGRect(x: min(max(b.minX, x), b.maxX - ww).rounded(), y: min(max(b.minY, y), b.maxY - h).rounded(), width: ww.rounded(), height: h.rounded())
    }
}
/// The parts of the screen edge that react to a dragged window. y points down.
enum SnapZone: String, Codable, CaseIterable, Identifiable {
    case left, right, top, topLeft, topRight, bottomLeft, bottomRight, bottomA, bottomB, bottomC
    var id: String { rawValue }
    var title: String { ["left": "Left edge", "right": "Right edge", "top": "Top edge", "topLeft": "Top left corner", "topRight": "Top right corner", "bottomLeft": "Bottom left corner", "bottomRight": "Bottom right corner", "bottomA": "Bottom edge, left", "bottomB": "Bottom edge, middle", "bottomC": "Bottom edge, right"][rawValue]! }
    var usual: Snap { switch self { case .left: return .left; case .right: return .right; case .top: return .maximize; case .topLeft: return .topLeft; case .topRight: return .topRight; case .bottomLeft: return .bottomLeft; case .bottomRight: return .bottomRight; case .bottomA: return .leftThird; case .bottomB: return .centerThird; case .bottomC: return .rightThird } }
    static func at(_ p: CGPoint, in s: CGRect, reach: Double = 6, corner: Double = 90) -> SnapZone? {
        guard s.insetBy(dx: -2, dy: -2).contains(p) else { return nil }
        let l = p.x - s.minX, r = s.maxX - p.x, t = p.y - s.minY, b = s.maxY - p.y
        guard min(l, r, t, b) <= reach else { return nil }
        if l < corner && t < corner { return .topLeft }; if r < corner && t < corner { return .topRight }
        if l < corner && b < corner { return .bottomLeft }; if r < corner && b < corner { return .bottomRight }
        if l <= reach { return .left }; if r <= reach { return .right }; if t <= reach { return .top }
        let x = l / s.width; return x < 1.0 / 3 ? .bottomA : x < 2.0 / 3 ? .bottomB : .bottomC
    }
}

// MARK: Mouse and keyboard

/// Turns the steps of a mouse wheel into a glide that eases out.
struct Glide {
    private(set) var left = (x: 0.0, y: 0.0)
    private var carry = (x: 0.0, y: 0.0)
    /// Seconds until about two thirds of the distance is covered.
    var response = 0.09
    var moving: Bool { abs(left.x) > 0.4 || abs(left.y) > 0.4 }
    mutating func push(x: Double, y: Double) {
        if x * left.x < 0 { left.x = 0; carry.x = 0 }; if y * left.y < 0 { left.y = 0; carry.y = 0 } // turning round stops at once
        left.x += x; left.y += y
    }
    /// Whole points to scroll for this frame. Nothing is lost to rounding.
    mutating func step(_ dt: Double) -> (x: Int, y: Int) {
        let k = 1 - exp(-dt / max(0.01, response)), done = !moving
        let mx = done ? left.x : left.x * k, my = done ? left.y : left.y * k
        left.x -= mx; left.y -= my; carry.x += mx; carry.y += my
        let r: FloatingPointRoundingRule = done ? .toNearestOrEven : .towardZero, ox = carry.x.rounded(r), oy = carry.y.rounded(r); carry.x -= ox; carry.y -= oy
        return (Int(ox), Int(oy))
    }
    mutating func stop() { left = (0, 0); carry = (0, 0) }
}
/// Drops a press that follows the last release too closely for a finger to have done it.
struct Debounce {
    private var up: [Int: Double] = [:], dropped: Set<Int> = []
    mutating func down(_ k: Int, at t: Double, window: Double) -> Bool {
        if let u = up[k], t - u >= 0, t - u < window { dropped.insert(k); return false }
        return true
    }
    /// False when this release belongs to a dropped press.
    mutating func release(_ k: Int, at t: Double) -> Bool { up[k] = t; return dropped.remove(k) == nil }
}
/// Two presses close together count as a yes.
struct DoubleTap {
    private var last = -100.0
    mutating func tap(at t: Double, within w: Double) -> Bool { if t - last <= w { last = -100; return true }; last = t; return false }
}

// MARK: Snippets

struct Snippet: Codable, Equatable, Identifiable {
    var id = UUID(), trigger = "", text = "", name = "", folder = ""
    /// Variables in braces are filled in. {cursor} marks where typing continues.
    static func fill(_ s: String, clipboard: String, now: Date = Date(), locale: Locale = .current, zone: TimeZone = .current) -> (text: String, back: Int) {
        var out = "", rest = Substring(s), cursor: Int?
        while let a = rest.firstIndex(of: "{") {
            out += rest[..<a]
            guard let b = rest[a...].firstIndex(of: "}") else { out += rest[a...]; rest = ""; break }
            let whole = rest[a...b], p = rest[rest.index(after: a)..<b].split(separator: ":", maxSplits: 1).map(String.init), f = DateFormatter()
            f.locale = locale; f.timeZone = zone
            switch p.first ?? "" {
            case "clipboard": out += clipboard
            case "uuid": out += UUID().uuidString
            case "cursor": cursor = out.count
            case "date": if p.count > 1 { f.dateFormat = p[1] } else { f.dateStyle = .medium }; out += f.string(from: now)
            case "time": if p.count > 1 { f.dateFormat = p[1] } else { f.timeStyle = .short }; out += f.string(from: now)
            case "day": f.dateFormat = "EEEE"; out += f.string(from: now)
            default: out += whole
            }
            rest = rest[rest.index(after: b)...]
        }
        out += rest
        return (out, cursor.map { out.count - $0 } ?? 0)
    }
    /// The snippet whose trigger was just finished. The longest wins.
    static func match(_ typed: String, _ all: [Snippet]) -> Snippet? { all.filter { !$0.trigger.isEmpty && typed.hasSuffix($0.trigger) }.max { $0.trigger.count < $1.trigger.count } }
}

// MARK: Links

enum Links {
    static let tracking: Set<String> = ["fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "msclkid", "twclid", "ttclid", "yclid", "igshid", "igsh", "mc_cid", "mc_eid", "mkt_tok", "_hsenc", "_hsmi", "__hssc", "__hstc", "__hsfp", "hsctatracking", "vero_id", "vero_conv", "oly_anon_id", "oly_enc_id", "s_cid", "ref_src", "ref_url", "_openstat", "wickedid", "li_fat_id", "epik", "srsltid", "rb_clickid", "irclickid", "cmpid", "guccounter", "guce_referrer", "guce_referrer_sig", "spm", "scm", "trk", "trkinfo", "trackingid"]
    static let sites: [String: Set<String>] = [
        "youtube.com": ["si", "pp", "feature"], "youtu.be": ["si", "feature"], "spotify.com": ["si", "context", "nd"], "x.com": ["s", "t"], "twitter.com": ["s", "t"], "tiktok.com": ["_r", "_t", "is_from_webapp", "sender_device"],
        "amazon.com": ["ref", "ref_", "pf_rd_p", "pf_rd_r", "pd_rd_i", "pd_rd_r", "pd_rd_w", "pd_rd_wg", "psc", "qid", "sr", "tag", "content-id", "crid", "sprefix", "dib", "dib_tag"], "reddit.com": ["share_id", "rdt"], "linkedin.com": ["refid", "lipi"], "google.com": ["ved", "ei", "sa", "sca_esv", "gs_lcp", "sclient", "uact", "iflsig"]]
    static func matches(_ host: String, _ site: String) -> Bool { host == site || host.hasSuffix("." + site) }
    /// The same link without tracking. `extra` adds names to remove and `keep` protects names. A site can be given as "name@site.com".
    static func clean(_ s: String, extra: [String] = [], keep: [String] = []) -> String {
        guard var c = URLComponents(string: s), let sch = c.scheme?.lowercased(), sch == "http" || sch == "https", let host = c.host?.lowercased() else { return s }
        // Unwrap links that only forward to the real page.
        for (h, path, key) in [("google.com", "/url", "q"), ("google.com", "/url", "url"), ("facebook.com", "/l.php", "u"), ("instagram.com", "/", "u"), ("youtube.com", "/redirect", "q"), ("out.reddit.com", "", "url")] where matches(host, h) && (path.isEmpty || c.path == path) && (h != "instagram.com" || host.hasPrefix("l.")) {
            if let t = c.queryItems?.first(where: { $0.name == key })?.value, t.hasPrefix("http") { return clean(t, extra: extra, keep: keep) }
        }
        func listed(_ l: [String], _ n: String) -> Bool { l.contains { x in let p = x.lowercased().split(separator: "@", maxSplits: 1).map(String.init); return p.first == n && (p.count < 2 || matches(host, p[1])) } }
        let site = sites.filter { matches(host, $0.key) || $0.key == "amazon.com" && host.contains("amazon.") }.reduce(into: Set<String>()) { $0.formUnion($1.value) }
        guard let q = c.percentEncodedQueryItems else { return s }
        let left = q.filter { i in
            let n = (i.name.removingPercentEncoding ?? i.name).lowercased()
            if listed(keep, n) { return true }
            return !(n.hasPrefix("utm_") || tracking.contains(n) || site.contains(n) || listed(extra, n))
        }
        guard left.count != q.count else { return s }
        c.percentEncodedQueryItems = left.isEmpty ? nil : left
        return c.string ?? s
    }
    /// Cleans every link inside a piece of text, or returns nil when there was nothing to do.
    static func cleanText(_ s: String, extra: [String] = [], keep: [String] = []) -> String? {
        guard s.utf8.count < 100_000, s.contains("://"), let r = try? NSRegularExpression(pattern: "https?://[^\\s<>\"')\\]]+") else { return nil }
        var out = s
        for m in r.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() { if let x = Range(m.range, in: s) { let u = String(s[x]), c = clean(u, extra: extra, keep: keep); if c != u, let y = Range(m.range, in: out) { out.replaceSubrange(y, with: c) } } }
        return out == s ? nil : out
    }
}

// MARK: Calculator and units

enum Calc {
    /// Works out a sum such as "2 * (3 + 4)", "15% of 80" or "sqrt(2)^2". Returns nil when the text isn't a sum.
    static func value(_ s: String) -> Double? {
        var t = s.lowercased().replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/").replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "π", with: "pi").replacingOccurrences(of: "**", with: "^")
        t = t.replacingOccurrences(of: "% of ", with: "%*").replacingOccurrences(of: "(?<=\\d),(?=\\d{3}(\\D|$))", with: "", options: .regularExpression)
        var p = Parser(c: Array(t.filter { !$0.isWhitespace })); guard !p.c.isEmpty, let v = p.sum(), p.i == p.c.count, p.used, v.isFinite else { return nil }
        return v
    }
    static func text(_ v: Double) -> String {
        if v == v.rounded(), abs(v) < 1e15 { return String(Int64(v)) }
        var s = String(format: "%.10g", v); if s.contains("."), !s.contains("e") { while s.hasSuffix("0") { s.removeLast() }; if s.hasSuffix(".") { s.removeLast() } }
        return s
    }
    private struct Parser {
        let c: [Character]; var i = 0, used = false, depth = 0
        mutating func eat(_ x: Character) -> Bool { if i < c.count, c[i] == x { i += 1; return true }; return false }
        mutating func sum() -> Double? {
            depth += 1; defer { depth -= 1 }; guard depth < 100, var v = product() else { return nil }
            while i < c.count {
                // "80 + 15%" adds a share of the first number, as people expect.
                if eat("+") { guard let (r, pct) = term() else { return nil }; v += pct ? v * r : r; used = true }
                else if eat("-") { guard let (r, pct) = term() else { return nil }; v -= pct ? v * r : r; used = true } else { break }
            }
            return v
        }
        mutating func term() -> (Double, Bool)? { let a = i; guard let v = product() else { return nil }; return (v, c[i - 1] == "%" && !c[a..<i].contains { "*/^(".contains($0) }) }
        mutating func product() -> Double? {
            guard var v = power() else { return nil }
            while i < c.count { if eat("*") { guard let r = power() else { return nil }; v *= r; used = true } else if eat("/") { guard let r = power(), r != 0 else { return nil }; v /= r; used = true } else if c[i] == "(" { guard let r = power() else { return nil }; v *= r; used = true } else { break } }
            return v
        }
        mutating func power() -> Double? {
            if eat("-") { return power().map { -$0 } }; if eat("+") { return power() }
            guard var v = atom() else { return nil }
            while true { if eat("%") { v /= 100; used = true } else if eat("!") { guard v >= 0, v <= 170, v == v.rounded() else { return nil }; v = v < 2 ? 1 : (2...Int(v)).reduce(1.0) { $0 * Double($1) }; used = true } else { break } }
            if eat("^") { guard let r = power() else { return nil }; used = true; return pow(v, r) }
            return v
        }
        mutating func atom() -> Double? {
            if eat("(") { guard let v = sum(), eat(")") else { return nil }; return v }
            var n = ""; while i < c.count, c[i].isNumber && c[i].isASCII || c[i] == "." { n.append(c[i]); i += 1 }
            if !n.isEmpty { return Double(n) }
            while i < c.count, c[i].isLetter { n.append(c[i]); i += 1 }
            switch n {
            case "pi": used = true; return .pi
            case "e": return M_E
            case "": return nil
            default:
                let f: [String: (Double) -> Double] = ["sqrt": { $0.squareRoot() }, "sin": sin, "cos": cos, "tan": tan, "ln": { log($0) }, "log": { log10($0) }, "abs": { abs($0) }, "round": { $0.rounded() }, "floor": { floor($0) }, "ceil": { ceil($0) }]
                guard let g = f[n], eat("("), let v = sum(), eat(")") else { return nil }; used = true; return g(v)
            }
        }
    }
    private static let units: [[String: Double]] = [
        ["mm": 0.001, "cm": 0.01, "m": 1, "meter": 1, "km": 1000, "in": 0.0254, "inch": 0.0254, "ft": 0.3048, "foot": 0.3048, "feet": 0.3048, "yd": 0.9144, "yard": 0.9144, "mi": 1609.344, "mile": 1609.344, "nmi": 1852],
        ["mg": 1e-6, "g": 0.001, "gram": 0.001, "kg": 1, "t": 1000, "tonne": 1000, "oz": 0.028349523125, "ounce": 0.028349523125, "lb": 0.45359237, "pound": 0.45359237, "st": 6.35029318, "stone": 6.35029318],
        ["ml": 0.001, "l": 1, "liter": 1, "litre": 1, "tsp": 0.00492892159375, "tbsp": 0.01478676478125, "floz": 0.0295735295625, "cup": 0.2365882365, "pt": 0.473176473, "pint": 0.473176473, "qt": 0.946352946, "gal": 3.785411784, "gallon": 3.785411784],
        ["ms": 0.001, "s": 1, "sec": 1, "second": 1, "min": 60, "minute": 60, "h": 3600, "hr": 3600, "hour": 3600, "day": 86400, "week": 604800, "year": 31557600],
        ["b": 1, "byte": 1, "kb": 1e3, "mb": 1e6, "gb": 1e9, "tb": 1e12, "pb": 1e15, "kib": 1024, "mib": 1048576, "gib": 1073741824, "tib": 1099511627776, "bit": 0.125, "kbit": 125, "mbit": 125000, "gbit": 1.25e8],
        ["m/s": 1, "km/h": 1 / 3.6, "kmh": 1 / 3.6, "kph": 1 / 3.6, "mph": 0.44704, "knot": 1852.0 / 3600, "kn": 1852.0 / 3600],
        ["m2": 1, "sqm": 1, "km2": 1e6, "ha": 1e4, "acre": 4046.8564224, "ft2": 0.09290304, "sqft": 0.09290304, "mi2": 2589988.110336],
        ["j": 1, "kj": 1000, "cal": 4.184, "kcal": 4184, "wh": 3600, "kwh": 3.6e6], ["pa": 1, "kpa": 1000, "bar": 1e5, "psi": 6894.757293168, "atm": 101325], ["rad": 1, "deg": Double.pi / 180, "°": Double.pi / 180]]
    /// Converts "10 km to mi" or "72 f in c".
    static func convert(_ s: String) -> (value: Double, unit: String)? {
        let t = s.lowercased().replacingOccurrences(of: "→", with: " to ").replacingOccurrences(of: "²", with: "2")
        guard let r = try? NSRegularExpression(pattern: "^\\s*(.+?)\\s*([a-z°/]+[2]?)\\s+(?:to|in|as|into)\\s+([a-z°/]+[2]?)\\s*$"), let m = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), m.numberOfRanges == 4 else { return nil }
        let g = (1...3).compactMap { Range(m.range(at: $0), in: t).map { String(t[$0]) } }; guard g.count == 3, let n = Double(g[0].replacingOccurrences(of: ",", with: "")) ?? value(g[0]) else { return nil }
        func temp(_ u: String) -> String? { ["c": "c", "°c": "c", "celsius": "c", "f": "f", "°f": "f", "fahrenheit": "f", "k": "k", "kelvin": "k"][u] }
        if let a = temp(g[1]), let b = temp(g[2]) { let c = a == "c" ? n : a == "f" ? (n - 32) / 1.8 : n - 273.15; return (b == "c" ? c : b == "f" ? c * 1.8 + 32 : c + 273.15, b == "k" ? "K" : "°" + b.uppercased()) }
        for d in units {
            func f(_ u: String) -> Double? { d[u] ?? (u.hasSuffix("s") && u.count > 2 ? d[String(u.dropLast())] : nil) ?? (u.hasSuffix("es") ? d[String(u.dropLast(2))] : nil) }
            if let a = f(g[1]), let b = f(g[2]) { return (n * a / b, g[2]) }
        }
        return nil
    }
}

// MARK: Search

enum Fuzzy {
    /// How well a name fits what was typed. Nil means it doesn't.
    static func score(_ query: String, _ name: String) -> Int? {
        let o: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive], q = query.trimmingCharacters(in: .whitespaces).folding(options: o, locale: nil), n = name.folding(options: o, locale: nil)
        if q.isEmpty { return 0 }; if n == q { return 1000 }; if n.hasPrefix(q) { return 900 - min(100, n.count) }
        let words = n.split { !$0.isLetter && !$0.isNumber }
        if words.contains(where: { $0.hasPrefix(q) }) { return 700 - min(100, n.count) }
        if String(words.compactMap(\.first)).hasPrefix(q) { return 650 - min(100, n.count) }
        if n.contains(q) { return 500 - min(100, n.count) }
        // Every word typed appears somewhere, in any order.
        let parts = q.split(separator: " "); if parts.count > 1, parts.allSatisfy({ n.contains($0) }) { return 400 - min(100, n.count) }
        guard q.count > 2 else { return nil }
        var i = n.startIndex, gaps = 0; for c in q { guard let j = n[i...].firstIndex(of: c) else { return nil }; gaps += n.distance(from: i, to: j); i = n.index(after: j) }
        return gaps > q.count * 3 ? nil : 200 - gaps
    }
}

// MARK: Colors and names

enum ColorText: String, Codable, CaseIterable, Identifiable {
    case hex, plainHex, rgb, hsl, swiftUI, nsColor
    var id: String { rawValue }
    var title: String { ["hex": "#5AA9FF", "plainHex": "5AA9FF", "rgb": "rgb(90, 169, 255)", "hsl": "hsl(211, 100%, 68%)", "swiftUI": "SwiftUI Color", "nsColor": "NSColor"][rawValue]! }
    func text(_ r: Double, _ g: Double, _ b: Double) -> String {
        let i = [r, g, b].map { Int((min(1, max(0, $0)) * 255).rounded()) }, h = String(format: "%02X%02X%02X", i[0], i[1], i[2])
        switch self {
        case .hex: return "#" + h
        case .plainHex: return h
        case .rgb: return "rgb(\(i[0]), \(i[1]), \(i[2]))"
        case .hsl:
            let hi = max(r, g, b), lo = min(r, g, b), l = (hi + lo) / 2, d = hi - lo
            let s = d == 0 ? 0 : d / (1 - abs(2 * l - 1)), u = d == 0 ? 0 : hi == r ? ((g - b) / d).truncatingRemainder(dividingBy: 6) : hi == g ? (b - r) / d + 2 : (r - g) / d + 4
            return "hsl(\(Int((u * 60 + 360).truncatingRemainder(dividingBy: 360).rounded())), \(Int((s * 100).rounded()))%, \(Int((l * 100).rounded()))%)"
        case .swiftUI: return String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", r, g, b)
        case .nsColor: return String(format: "NSColor(srgbRed: %.3f, green: %.3f, blue: %.3f, alpha: 1)", r, g, b)
        }
    }
}
enum NamePattern {
    /// Fills {date}, {time}, {app} and {n} and removes characters a file name can't hold.
    static func fill(_ p: String, app: String, number: Int, now: Date = Date(), zone: TimeZone = .current) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = zone
        f.dateFormat = "yyyy-MM-dd"; let d = f.string(from: now); f.dateFormat = "HH.mm.ss"; let t = f.string(from: now)
        let s = p.replacingOccurrences(of: "{date}", with: d).replacingOccurrences(of: "{time}", with: t).replacingOccurrences(of: "{app}", with: app).replacingOccurrences(of: "{n}", with: String(number))
        let c = String(s.map { "/:\\\0\n".contains($0) ? "-" : $0 }.prefix(180)).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return c.isEmpty ? "Capture \(d) at \(t)" : c
    }
}

// MARK: Reading other tools' output

struct Port: Equatable, Identifiable { let pid: Int32, name: String, port: Int, address: String; var udp = false; var id: String { "\(pid):\(port):\(address):\(udp)" }
    /// Reads the field output of `lsof -F pcn`.
    static func parse(_ s: String, udp: Bool = false) -> [Port] {
        var out: [Port] = [], pid: Int32 = 0, name = ""
        for l in s.split(separator: "\n") {
            let v = String(l.dropFirst())
            switch l.first { case "p": pid = Int32(v) ?? 0; case "c": name = v
            case "n": if !v.contains("->"), let i = v.lastIndex(of: ":"), let n = Int(v[v.index(after: i)...]) { let p = Port(pid: pid, name: name, port: n, address: String(v[..<i]), udp: udp); if !out.contains(where: { $0.pid == pid && $0.port == n }) { out.append(p) } }
            default: break }
        }
        return out.sorted { ($0.port, $0.pid) < ($1.port, $1.pid) }
    }
}
struct Brew: Equatable, Identifiable { let name: String, installed: String, latest: String, cask: Bool; var id: String { (cask ? "c:" : "f:") + name }; var outdated: Bool { !latest.isEmpty && latest != installed }
    /// Reads `brew info --json=v2 --installed`.
    static func parse(_ d: Data) -> [Brew] {
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [] }
        let f = (o["formulae"] as? [[String: Any]] ?? []).compactMap { x -> Brew? in
            guard let n = x["name"] as? String else { return nil }
            let old = x["outdated"] as? Bool ?? false, i = (x["installed"] as? [[String: Any]])?.last?["version"] as? String ?? "", l = (x["versions"] as? [String: Any])?["stable"] as? String ?? ""
            return Brew(name: n, installed: i, latest: old ? l : i, cask: false)
        }
        let c = (o["casks"] as? [[String: Any]] ?? []).compactMap { x -> Brew? in
            guard let n = x["token"] as? String else { return nil }
            let i = x["installed"] as? String ?? "", old = x["outdated"] as? Bool ?? false; return Brew(name: n, installed: i, latest: old ? x["version"] as? String ?? "" : i, cask: true)
        }
        return (f + c).sorted { ($0.outdated ? 0 : 1, $0.name) < ($1.outdated ? 0 : 1, $1.name) }
    }
}
enum Version {
    static func newer(_ a: String, than b: String) -> Bool {
        func p(_ s: String) -> [Int] { s.split { !$0.isNumber }.map { Int($0) ?? 0 } }
        let x = p(a), y = p(b); for i in 0..<max(x.count, y.count) { let m = i < x.count ? x[i] : 0, n = i < y.count ? y[i] : 0; if m != n { return m > n } }
        return false
    }
    /// The newest version an app's own update feed offers, and whether it runs on this Mac.
    static func feed(_ xml: String) -> String? {
        var best: String?
        for item in xml.components(separatedBy: "<item").dropFirst() {
            guard !item.contains("sparkle:channel>") else { continue } // betas and other opt-in channels
            func first(_ p: String) -> String? { (try? NSRegularExpression(pattern: p))?.firstMatch(in: item, range: NSRange(item.startIndex..., in: item)).flatMap { Range($0.range(at: 1), in: item) }.map { String(item[$0]) } }
            if let v = first("<sparkle:shortVersionString>\\s*([^<\\s]+)") ?? first("sparkle:shortVersionString=\"([^\"]+)\""), best == nil || newer(v, than: best!) { best = v }
        }
        return best
    }
}

// MARK: Long screenshots

/// Joins pictures of a page taken while it scrolls. Each row is summed up by a few brightness values.
enum Stitch {
    /// How many rows the page moved between two pictures, or nil when they don't line up. Bars that stay put at the top and bottom are ignored.
    static func shift(_ a: [[Double]], _ b: [[Double]], top: Int = 0, bottom: Int = 0) -> Int? {
        let h = min(a.count, b.count) - bottom; guard h - top > 20 else { return nil }
        func gap(_ x: [Double], _ y: [Double]) -> Double { var m = 0.0; for i in 0..<min(x.count, y.count) { m = max(m, abs(x[i] - y[i])) }; return m }
        var best: (Int, Double)?
        for s in 0..<(h - top - 12) {
            var sum = 0.0, n = 0, i = top; let step = max(1, (h - top - s) / 160)
            while i + s < h { sum += gap(a[i + s], b[i]); n += 1; i += step; if n > 12, sum / Double(n) > 24 { break } }
            let v = sum / Double(max(1, n)); if v < (best?.1 ?? 1e9) - 0.2 { best = (s, v) }
        }
        guard let r = best, r.1 < 4 else { return nil }; return r.0
    }
    /// Rows at the top and bottom that never move, such as a toolbar.
    static func still(_ a: [[Double]], _ b: [[Double]]) -> (top: Int, bottom: Int) {
        let h = min(a.count, b.count); func same(_ i: Int) -> Bool { zip(a[i], b[i]).allSatisfy { abs($0 - $1) < 2 } }
        var t = 0; while t < h / 3, same(t) { t += 1 }; var u = 0; while u < h / 3, same(h - 1 - u) { u += 1 }; return (t >= h / 3 ? 0 : t, u >= h / 3 ? 0 : u)
    }
}

// MARK: Lyrics

struct Lyric: Equatable {
    struct Word: Equatable { let at: Double, text: String }
    let at: Double, text: String
    /// When each word starts, in files that say so.
    var words: [Word] = []
    static func parse(_ s: String) -> [Lyric] {
        guard let r = try? NSRegularExpression(pattern: "\\[(\\d+):(\\d+(?:[.:]\\d+)?)\\]"), let w = try? NSRegularExpression(pattern: "<(\\d+):(\\d+(?:[.:]\\d+)?)>") else { return [] }
        func time(_ k: NSTextCheckingResult, _ l: String) -> Double? { guard let a = Range(k.range(at: 1), in: l), let b = Range(k.range(at: 2), in: l), let mm = Double(l[a]), let ss = Double(l[b].replacingOccurrences(of: ":", with: ".")) else { return nil }; return mm * 60 + ss }
        // A file can ask for every line to come a little sooner, in thousandths of a second.
        let early = s.range(of: "\\[offset:\\s*[+-]?\\d+\\]", options: [.regularExpression, .caseInsensitive]).flatMap { Double(s[$0].dropFirst(8).dropLast().trimmingCharacters(in: CharacterSet(charactersIn: " +"))) }.map { $0 / 1000 } ?? 0
        return s.components(separatedBy: .newlines).flatMap { l -> [Lyric] in
            let m = r.matches(in: l, range: NSRange(l.startIndex..., in: l)); guard let z = m.last, let e = Range(z.range, in: l) else { return [] }
            let t = l[e.upperBound...].trimmingCharacters(in: .whitespaces), marks = w.matches(in: t, range: NSRange(t.startIndex..., in: t))
            var words: [Word] = []
            for (i, k) in marks.enumerated() { guard let a = Range(k.range, in: t), let at = time(k, t) else { continue }; let to = i + 1 < marks.count ? Range(marks[i + 1].range, in: t)!.lowerBound : t.endIndex; words.append(Word(at: at - early, text: String(t[a.upperBound..<to]))) }
            // A line that repeats has one set of word times, which fits only the first of them.
            let whole = words.isEmpty ? t : words.map(\.text).joined(); if m.count > 1 { words = [] }
            return m.compactMap { k in time(k, l).map { Lyric(at: max(0, $0 - early), text: whole.trimmingCharacters(in: .whitespaces), words: words) } }
        }.sorted { $0.at < $1.at }
    }
    static func index(_ l: [Lyric], at t: Double) -> Int? { l.lastIndex { $0.at <= t } }
    /// How many letters have been sung. Without word times the line is read at an even pace, a whole word at a time.
    func sung(_ now: Double, next: Double?) -> Int {
        if !words.isEmpty { return min(text.count, words.filter { $0.at <= now }.reduce(0) { $0 + $1.text.count }) }
        let long = min(6, max(0.6, ((next ?? at + 4) - at) * 0.92)), k = min(1, max(0, (now - at) / long)); guard k > 0 else { return 0 }
        let i = text.index(text.startIndex, offsetBy: min(text.count, Int(Double(text.count) * k))); return text.distance(from: text.startIndex, to: text[i...].firstIndex(of: " ") ?? text.endIndex)
    }
}

// MARK: Keep awake rules

struct AwakeRules: Codable, Equatable {
    var minutes = 0, onPower = false, onDisplay = false, apps: [String] = [], all = false
    /// Seconds a rule may stop being met before the Mac can sleep, so a bumped charger ends nothing.
    var grace = 0
    var active: Bool { onPower || onDisplay || !apps.isEmpty }
    func met(power: Bool, display: Bool, running: Set<String>) -> Bool {
        var r: [Bool] = []; if onPower { r.append(power) }; if onDisplay { r.append(display) }; if !apps.isEmpty { r.append(!running.isDisjoint(with: apps)) }
        return !r.isEmpty && (all ? r.allSatisfy { $0 } : r.contains(true))
    }
}

/// Focus and break rounds for the timer.
struct Rounds: Codable, Equatable {
    var focus = 25, short = 5, long = 15, every = 4, total = 8
    enum Step: Equatable { case focus(Int), short, long, done }
    /// What the n-th stretch is, starting from zero.
    func step(_ n: Int) -> Step { let r = n / 2 + 1; if n % 2 == 0 { return r > total ? .done : .focus(r) }; return r >= total ? .done : r % max(1, every) == 0 ? .long : .short }
    func minutes(_ s: Step) -> Int { switch s { case .focus: return focus; case .short: return short; case .long: return long; case .done: return 0 } }
}

// MARK: AI agents

/// One line of an agent's own log on this Mac. Only counts and states are read, never what was said.
struct AgentLine: Equatable {
    var id = "", at = Date.distantPast, input = 0, cached = 0, output = 0, folder = "", ended = false, started = false
    /// The tool it has asked for and not had an answer about yet.
    var ask = ""
    /// The share of a plan's limits already used, when the agent writes it down.
    var limit: Double?, resets: Date?
    static func date(_ s: String?) -> Date { guard let s else { return .distantPast }; let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; if let d = f.date(from: s) { return d }; f.formatOptions = .withInternetDateTime; return f.date(from: s) ?? .distantPast }
    static func claude(_ d: Data) -> AgentLine? {
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let t = o["type"] as? String, t == "assistant" || t == "user" else { return nil }
        var l = AgentLine(); l.at = date(o["timestamp"] as? String); l.folder = o["cwd"] as? String ?? ""; let m = o["message"] as? [String: Any] ?? [:]
        guard t == "assistant" else { l.started = true; return l }
        l.id = (m["id"] as? String ?? "") + (o["requestId"] as? String ?? ""); l.ended = m["stop_reason"] as? String == "end_turn"
        l.ask = (m["content"] as? [[String: Any]] ?? []).last { $0["type"] as? String == "tool_use" }?["name"] as? String ?? ""
        let u = m["usage"] as? [String: Any] ?? [:]; func n(_ k: String) -> Int { u[k] as? Int ?? 0 }
        l.cached = n("cache_read_input_tokens"); l.input = n("input_tokens") + n("cache_creation_input_tokens"); l.output = n("output_tokens"); return l
    }
    static func codex(_ d: Data) -> AgentLine? {
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let p = o["payload"] as? [String: Any] else { return nil }
        var l = AgentLine(); l.at = date(o["timestamp"] as? String); l.folder = p["cwd"] as? String ?? ""
        switch p["type"] as? String {
        case "token_count":
            if let u = (p["info"] as? [String: Any])?["last_token_usage"] as? [String: Any] { let c = u["cached_input_tokens"] as? Int ?? 0; l.cached = c; l.input = max(0, (u["input_tokens"] as? Int ?? 0) - c); l.output = u["output_tokens"] as? Int ?? 0 }
            if let r = (p["rate_limits"] as? [String: Any])?["primary"] as? [String: Any] { l.limit = r["used_percent"] as? Double; l.resets = (r["resets_at"] as? Double).map(Date.init(timeIntervalSince1970:)) }
        case "task_complete", "turn_aborted": l.ended = true
        case "task_started", "user_message", "function_call_output": l.started = true
        case "function_call": let a = p["arguments"] as? String ?? ""; if a.contains("require_escalated") || a.contains("\"with_escalated_permissions\":true") { l.ask = "approval" } else if l.folder.isEmpty { return nil }
        default: if l.folder.isEmpty { return nil }
        }
        return l
    }
    static func openCode(_ d: Data) -> AgentLine? {
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], o["role"] as? String == "assistant", let t = o["tokens"] as? [String: Any] else { return nil }
        var l = AgentLine(); l.id = o["id"] as? String ?? ""; let time = o["time"] as? [String: Any]; l.at = Date(timeIntervalSince1970: (time?["created"] as? Double ?? 0) / 1000); l.ended = time?["completed"] != nil
        l.input = t["input"] as? Int ?? 0; l.output = t["output"] as? Int ?? 0; l.cached = (t["cache"] as? [String: Any])?["read"] as? Int ?? 0; l.folder = (o["path"] as? [String: Any])?["cwd"] as? String ?? ""; return l
    }
    /// Gemini keeps a whole chat in one file.
    static func gemini(_ d: Data) -> AgentLine? {
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let l = o["messages"] as? [[String: Any]], let z = l.last else { return nil }
        var r = AgentLine(); r.id = o["sessionId"] as? String ?? ""; r.at = date(z["timestamp"] as? String ?? o["lastUpdated"] as? String); r.ended = z["type"] as? String == "gemini"
        for m in l { let t = m["tokens"] as? [String: Any] ?? [:]; func n(_ k: String) -> Int { t[k] as? Int ?? 0 }; r.cached += n("cached"); r.input += max(0, n("input") - n("cached")); r.output += n("output") + n("thoughts") }; return r
    }
    static func copilot(_ d: Data) -> AgentLine? {
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let t = o["type"] as? String else { return nil }; let p = o["data"] as? [String: Any] ?? [:]
        var l = AgentLine(); l.at = date(o["timestamp"] as? String); l.id = o["id"] as? String ?? ""
        switch t {
        case "session.start": l.folder = (p["context"] as? [String: Any])?["cwd"] as? String ?? ""; if l.folder.isEmpty { return nil }
        case "user.message", "assistant.turn_start": l.started = true
        case "assistant.message": l.output = p["outputTokens"] as? Int ?? 0
        case "assistant.turn_end": l.ended = true
        default: return nil
        }
        return l
    }
    /// Whether an unanswered request means someone has to answer. Edits happen at once when they are allowed, so a wait gives them away. A command may simply be running.
    static func waits(_ tool: String, for s: Double, running: Bool) -> Bool {
        guard s < 7200 else { return false }
        switch tool { case "AskUserQuestion", "ExitPlanMode", "approval": return s > 1; case "Edit", "Write", "MultiEdit", "NotebookEdit": return s > 7; case "Bash": return s > 9 && !running; default: return false }
    }
    static func short(_ n: Int) -> String { n >= 1_000_000 ? String(format: "%.1fM", Double(n) / 1e6) : n >= 1000 ? "\(n / 1000)K" : "\(n)" }
}
/// Only says something once per problem, and not again until it has clearly gone.
struct Alarm {
    private var since: Double?, told = false
    init() {}
    mutating func check(_ v: Double, over limit: Double, calm: Double, wait: Double, now: Double) -> Bool {
        if v < limit { since = nil; if v < limit - calm { told = false }; return false }
        if since == nil { since = now }; guard !told, now - since! >= wait else { return false }; told = true; return true
    }
}

/// Checks that need nothing but this file. They run on the Mac with everything else, and anywhere Swift runs.
enum LogicTests {
    static func run(_ check: (String, Bool, String) -> Void) {
        let s = CGRect(x: 0, y: 25, width: 1500, height: 900), w = CGRect(x: 200, y: 100, width: 600, height: 400)
        check("halves fill the screen", Snap.left.frame(in: s, window: w) == CGRect(x: 0, y: 25, width: 750, height: 900) && Snap.right.frame(in: s, window: w) == CGRect(x: 750, y: 25, width: 750, height: 900), "")
        let a = Snap.left.frame(in: s, window: w, gap: 10, edge: 8)!, b = Snap.right.frame(in: s, window: w, gap: 10, edge: 8)!
        check("gaps between and around windows", b.minX - a.maxX == 10 && a.minX == 8 && b.maxX == 1492 && a.minY == 33, "\(a) \(b)")
        for g in [[Snap.leftThird, .centerThird, .rightThird], [.quarter1, .quarter2, .quarter3, .quarter4], [.row1, .row2, .row3, .row4], [.sixth1, .sixth2, .sixth3, .sixth4, .sixth5, .sixth6], [.topLeft, .topRight, .bottomLeft, .bottomRight]] {
            check("\(g[0].title) group covers the screen", abs(g.compactMap(\.unit).reduce(0) { $0 + $1.width * $1.height } - 1) < 1e-9, "")
        }
        check("center keeps the size", Snap.center.frame(in: s, window: w) == CGRect(x: 450, y: 275, width: 600, height: 400), "")
        check("repeat steps through sizes", Snap.left.next(0) == .left && Snap.left.next(1) == .leftTwoThirds && Snap.left.next(3) == .left && Snap.center.next(2) == .center, "")
        let t = CGRect(x: 1500, y: 0, width: 750, height: 450); check("moving to another display keeps the share", Snap.carry(a, from: s, to: t).maxX <= t.maxX && Snap.carry(CGRect(x: 0, y: 25, width: 750, height: 900), from: s, to: t) == CGRect(x: 1500, y: 0, width: 375, height: 450), "")
        check("edges and corners", SnapZone.at(CGPoint(x: 1, y: 400), in: s) == .left && SnapZone.at(CGPoint(x: 3, y: 30), in: s) == .topLeft && SnapZone.at(CGPoint(x: 700, y: 26), in: s) == .top && SnapZone.at(CGPoint(x: 700, y: 924), in: s) == .bottomB && SnapZone.at(CGPoint(x: 700, y: 400), in: s) == nil, "")

        var g = Glide(), sum = 0; g.push(x: 0, y: 100); for _ in 0..<240 { sum += g.step(1 / 120).y }
        check("smooth scrolling covers the exact distance", sum == 100 && !g.moving, "\(sum)")
        g.push(x: 0, y: 200); _ = g.step(0.01); g.push(x: 0, y: -50); check("turning round stops the glide", g.left.y == -50, "\(g.left)")
        var d = Debounce(); let first = d.down(1, at: 0, window: 0.05), up1 = d.release(1, at: 0.1), again = d.down(1, at: 0.12, window: 0.05), up2 = d.release(1, at: 0.13), later = d.down(1, at: 0.4, window: 0.05), other = d.down(2, at: 0.11, window: 0.05)
        check("double presses are dropped", first && up1 && !again && !up2 && later && other, "")
        var q = DoubleTap(); let q1 = q.tap(at: 1, within: 0.5), q2 = q.tap(at: 1.3, within: 0.5), q3 = q.tap(at: 1.5, within: 0.5); check("double press confirms once", !q1 && q2 && !q3, "")

        let utc = TimeZone(identifier: "UTC")!, en = Locale(identifier: "en_US_POSIX"), day = Date(timeIntervalSince1970: 1_700_000_000)
        let f = Snippet.fill("Hi {clipboard}, {date:yyyy-MM-dd} {cursor}end {odd} {", clipboard: "Sam", now: day, locale: en, zone: utc)
        check("snippet variables", f.text == "Hi Sam, 2023-11-14 end {odd} {" && f.back == 11, "\(f)")
        let all = [Snippet(trigger: ";a", text: "1"), Snippet(trigger: "x;a", text: "2"), Snippet(trigger: "", text: "3")]
        check("longest trigger wins", Snippet.match("foox;a", all)?.text == "2" && Snippet.match("oo;a", all)?.text == "1" && Snippet.match("nope", all) == nil, "")

        check("tracking is removed", Links.clean("https://ex.com/p?utm_source=a&id=5&fbclid=z#top") == "https://ex.com/p?id=5#top" && Links.clean("https://youtu.be/abc?si=xyz&t=30") == "https://youtu.be/abc?t=30", "")
        check("other parts of a link are untouched", Links.clean("https://ex.com/p?q=a%20b%2Bc&t=1") == "https://ex.com/p?q=a%20b%2Bc&t=1" && Links.clean("mailto:a@b.c?utm_source=1") == "mailto:a@b.c?utm_source=1", "")
        check("forwarding links are opened up", Links.clean("https://www.google.com/url?q=https%3A%2F%2Fex.com%2Fa%3Futm_medium%3Dx&sa=D") == "https://ex.com/a", Links.clean("https://www.google.com/url?q=https%3A%2F%2Fex.com%2Fa%3Futm_medium%3Dx&sa=D"))
        check("own link rules", Links.clean("https://shop.ex.com/?ref=1&utm_id=2", extra: ["ref@ex.com"], keep: ["utm_id"]) == "https://shop.ex.com/?utm_id=2" && Links.clean("https://o.com/?ref=1", extra: ["ref@ex.com"]) == "https://o.com/?ref=1", "")
        check("lookalike sites keep their parts", Links.clean("https://notx.com/?s=1") == "https://notx.com/?s=1", "")
        check("links inside text", Links.cleanText("see https://a.com/?gclid=1 and https://b.com/?x=1.") == "see https://a.com/ and https://b.com/?x=1." && Links.cleanText("nothing here") == nil, Links.cleanText("see https://a.com/?gclid=1 and https://b.com/?x=1.") ?? "")

        for (e, v) in [("2+3*4", 14.0), ("(2+3)*4", 20), ("2^3^2", 512), ("-3^2", -9), ("15% of 80", 12), ("80+15%", 92), ("1,250 / 5", 250), ("sqrt(16)+1", 5), ("5!", 120), ("2(3+1)", 8), ("7×6", 42)] { let r = Calc.value(e); check("sum \(e)", r.map { abs($0 - v) < 1e-9 } ?? false, "\(r ?? .nan)") }
        check("words and plain numbers are not sums", ["hello", "42", "", "1/0", "2+", "(3", "e"].allSatisfy { Calc.value($0) == nil }, "")
        check("sums read well", Calc.text(0.1 + 0.2) == "0.3" && Calc.text(1e6) == "1000000", "")
        for (e, v) in [("10 km to mi", 6.21371192), ("72 f in c", 22.2222222), ("1 gib to mb", 1073.741824), ("3 feet to cm", 91.44), ("2 hours in min", 120), ("100 km/h to mph", 62.1371192), ("0 c to k", 273.15)] { let r = Calc.convert(e)?.value; check("units \(e)", r.map { abs($0 - v) < 1e-5 } ?? false, "\(r ?? .nan)") }
        check("different kinds don't convert", Calc.convert("3 kg to km") == nil && Calc.convert("go to work") == nil, "")

        let n = ["Visual Studio Code", "Voice Memos", "Discord", "Café"]
        func best(_ q: String) -> String? { n.compactMap { x in Fuzzy.score(q, x).map { (x, $0) } }.max { $0.1 < $1.1 }?.0 }
        check("search finds what people mean", best("vsc") == "Visual Studio Code" && best("memo") == "Voice Memos" && best("cafe") == "Café" && best("disc") == "Discord" && best("zzz") == nil, "")
        check("color formats", ColorText.hex.text(90 / 255, 169 / 255, 1) == "#5AA9FF" && ColorText.rgb.text(1, 0, 0) == "rgb(255, 0, 0)" && ColorText.hsl.text(90 / 255, 169 / 255, 1) == "hsl(211, 100%, 68%)" && ColorText.hsl.text(1, 1, 1) == "hsl(0, 0%, 100%)", ColorText.hsl.text(90 / 255, 169 / 255, 1))
        check("file names", NamePattern.fill("{app} {date} {time} {n}", app: "A/B", number: 7, now: day, zone: utc) == "A-B 2023-11-14 22.13.20 7" && NamePattern.fill(" . ", app: "", number: 1, now: day, zone: utc).hasPrefix("Capture"), "")
        check("open ports", Port.parse("p10\ncnode\nf3\nn*:3000\nf4\nn[::]:3000\np5\ncpostgres\nn127.0.0.1:5432\n") == [Port(pid: 10, name: "node", port: 3000, address: "*"), Port(pid: 5, name: "postgres", port: 5432, address: "127.0.0.1")], "")
        let j = Data(#"{"formulae":[{"name":"wget","versions":{"stable":"1.25"},"installed":[{"version":"1.24"}],"outdated":true}],"casks":[{"token":"arc","version":"2","installed":"2","outdated":false}]}"#.utf8)
        check("Homebrew packages", Brew.parse(j).map(\.name) == ["wget", "arc"] && Brew.parse(j)[0].outdated && !Brew.parse(j)[1].outdated, "")
        check("versions compare by number", Version.newer("1.10", than: "1.9") && !Version.newer("2.0", than: "2") && Version.newer("3.0.1", than: "3.0"), "")
        check("update feeds skip betas", Version.feed("<rss><item><sparkle:channel>beta</sparkle:channel><sparkle:shortVersionString>9</sparkle:shortVersionString></item><item><enclosure sparkle:shortVersionString=\"1.4\"/></item><item><sparkle:shortVersionString>1.12</sparkle:shortVersionString></item></rss>") == "1.12", "")
        func row(_ i: Int) -> [Double] { [Double((i * 37) % 251), Double((i * i) % 241), Double((i * 91) % 199)] }
        let bar = (0..<20).map { [Double($0), 0, 0] }, pa = bar + (0..<180).map(row), pb = bar + (0..<180).map { row($0 + 47) }, st = Stitch.still(pa, pb)
        check("scrolling pictures line up", st.top == 20 && Stitch.shift(pa, pb, top: st.top) == 47 && Stitch.shift(pa, pa) == 0, "\(st) \(Stitch.shift(pa, pb, top: st.top) ?? -1)")
        check("unrelated pictures don't join", Stitch.shift(pa, (0..<200).map { _ in [250, 0, 250] }) == nil, "")
        let cl = AgentLine.claude(Data(#"{"type":"assistant","timestamp":"2026-01-02T03:04:05.678Z","cwd":"/a/b","requestId":"r","message":{"id":"m","stop_reason":"end_turn","usage":{"input_tokens":2,"cache_creation_input_tokens":10,"cache_read_input_tokens":50,"output_tokens":7}}}"#.utf8))
        check("Claude usage", cl?.input == 12 && cl?.cached == 50 && cl?.output == 7 && cl?.ended == true && cl?.id == "mr" && cl!.at > .distantPast, "")
        let cx = AgentLine.codex(Data(#"{"timestamp":"2026-01-02T03:04:05Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":100,"cached_input_tokens":60,"output_tokens":5}},"rate_limits":{"primary":{"used_percent":42.5,"resets_at":1800000000}}}}"#.utf8))
        check("Codex usage", cx?.input == 40 && cx?.cached == 60 && cx?.output == 5 && cx?.limit == 42.5, "")
        check("OpenCode usage", AgentLine.openCode(Data(#"{"id":"x","role":"assistant","time":{"created":1700000000000,"completed":1},"tokens":{"input":3,"output":4,"cache":{"read":5}}}"#.utf8)).map { [$0.input, $0.output, $0.cached] } == [3, 4, 5], "")
        var al = Alarm(); let a1 = al.check(95, over: 90, calm: 5, wait: 10, now: 0), a2 = al.check(95, over: 90, calm: 5, wait: 10, now: 11), a3 = al.check(95, over: 90, calm: 5, wait: 10, now: 30); _ = al.check(88, over: 90, calm: 5, wait: 10, now: 40); let a4 = al.check(95, over: 90, calm: 5, wait: 0, now: 50); _ = al.check(80, over: 90, calm: 5, wait: 10, now: 60)
        check("alerts speak once per problem", !a1 && a2 && !a3 && !a4 && al.check(95, over: 90, calm: 5, wait: 0, now: 70), "")
        let l = Lyric.parse("[ar:X]\n[00:12.50]Two\n[00:01.00][01:00.00]One\n"); check("timed lyrics", l == [Lyric(at: 1, text: "One"), Lyric(at: 12.5, text: "Two"), Lyric(at: 60, text: "One")] && Lyric.index(l, at: 13) == 1 && Lyric.index(l, at: 0) == nil, "")
        var r = AwakeRules(); let none = r.met(power: true, display: true, running: []); r.onPower = true; r.apps = ["a"]
        let any = r.met(power: false, display: false, running: ["a"]); r.all = true; check("keep awake rules", !none && any && !r.met(power: false, display: false, running: ["a"]) && r.met(power: true, display: false, running: ["a"]), "")
        let o = Rounds(focus: 25, short: 5, long: 15, every: 2, total: 3); check("focus rounds", (0...5).map(o.step) == [.focus(1), .short, .focus(2), .long, .focus(3), .done], "")
    }
}

/// Decides which items stay when their sizes, newest first, share a budget. The newest always stays.
enum Budget {
    static func keep(_ sizes: [Int], most: Int) -> [Bool] {
        var used = 0, first = true
        return sizes.map { n in guard n > 0 else { return true }; used += n; defer { first = false }; return first || used <= most }
    }
}
