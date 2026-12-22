import Foundation

/// What is being worn. Anything that isn't AirPods is shown as headphones.
enum EarKind: String, Codable, CaseIterable, Identifiable {
    case airPods, headphones
    var id: String { rawValue }
    var title: String { self == .airPods ? "AirPods" : "Headphones" }
    var symbol: String { self == .airPods ? "airpods" : "headphones" }

    /// Apple's product numbers, for AirPods that were given another name. AirPods Max go over the ears, so they count as headphones.
    private static let pods: Set<Int> = [0x2002, 0x200F, 0x2013, 0x2019, 0x201B, 0x200E, 0x2014, 0x2024, 0x2027], max: Set<Int> = [0x200A, 0x201F]
    /// Bluetooth: Apple's product number, then the name, then what the device says it is.
    /// `minor` is the Bluetooth audio type: 1 headset, 2 hands-free, 5 speaker, 6 headphones, 7 portable, 8 car.
    static func bluetooth(name: String, vendor: Int? = nil, product: Int? = nil, major: Int, minor: Int) -> EarKind? {
        let n = name.lowercased()
        if vendor == 0x4C, let p = product { if pods.contains(p) { return .airPods }; if max.contains(p) { return .headphones } }
        if n.contains("airpods") { return n.contains("max") ? .headphones : .airPods }
        if ["speaker", "soundbar", "homepod", "boombox", "receiver", "soundlink"].contains(where: n.contains) || n.split(separator: " ").contains("car") { return nil }
        if ["headphone", "headset", "earphone", "buds", "beats", "wh-", "wf-", "quietcomfort", "arctis", "momentum"].contains(where: n.contains) { return .headphones }
        return major == 4 && [1, 2, 6].contains(minor) ? .headphones : nil
    }
    /// Anything on a cable: the headphone socket, or a USB set that says what it is.
    static func wired(name: String, jack: Bool) -> EarKind? {
        let n = name.lowercased(); return jack || ["earpods", "headset", "headphone", "earphone"].contains(where: n.contains) ? .headphones : nil
    }
}
/// How full each part is, when it says so.
struct EarPower: Equatable {
    var left: Int?, right: Int?, box: Int?, main: Int?
    var lowest: Int? { main ?? [left, right].compactMap { $0 }.min() }
    /// Reads one device from the system's Bluetooth report.
    init(_ d: [String: Any] = [:]) {
        func p(_ k: String) -> Int? { (d["device_batteryLevel" + k] as? String).flatMap { Int($0.filter(\.isNumber)) }.map { min(100, $0) } }
        left = p("Left"); right = p("Right"); box = p("Case"); main = p("Main")
    }
}

/// One connected Bluetooth device that reports how full it is.
struct Gadget: Equatable, Identifiable {
    let id: String, name: String, symbol: String, ear: Bool, power: EarPower
    var percent: Int { power.lowest ?? 0 }
    /// Reads every connected device from the system's Bluetooth report. Devices without a battery reading are left out.
    static func read(_ list: [[String: Any]], symbol: (String) -> String) -> [Gadget] {
        list.flatMap { $0 }.compactMap { name, v -> Gadget? in
            guard let d = v as? [String: Any] else { return nil }; let p = EarPower(d); guard p.lowest != nil else { return nil }
            let kind = (d["device_minorType"] as? String ?? "").lowercased(), s = symbol(name)
            return Gadget(id: d["device_address"] as? String ?? name, name: name, symbol: s, ear: kind.contains("head") || EarKind.bluetooth(name: name, major: 0, minor: 0) != nil, power: p)
        }.sorted { ($0.ear ? 0 : 1, $0.name, $0.id) < ($1.ear ? 0 : 1, $1.name, $1.id) }
    }
}
/// Warns once at 20% and once more at 10%, and starts again after charging.
struct LowWatch {
    private var warned: [String: Int] = [:]
    mutating func check(_ list: [Gadget]) -> [Gadget] {
        warned = warned.filter { w in list.contains { $0.id == w.key } }
        return list.filter { g in
            if g.percent > 25 { warned[g.id] = nil }
            guard let lim = [10, 20].first(where: { g.percent <= $0 }), lim < warned[g.id] ?? 100 else { return false }
            warned[g.id] = lim; return true
        }
    }
}

typealias V3 = SIMD3<Float>
private func dot(_ a: V3, _ b: V3) -> Float { (a * b).sum() }
private func len(_ a: V3) -> Float { dot(a, a).squareRoot() }
private func unit(_ a: V3) -> V3 { let l = len(a); return l > 1e-9 ? a / l : V3(0, 1, 0) }
private func cross(_ a: V3, _ b: V3) -> V3 { V3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }

/// Triangles ready to draw.
struct Mesh { var points: [V3] = [], normals: [V3] = [], faces: [UInt32] = [] }
struct EarPart { enum Finish: String { case shell, dark, metal, cushion }; let finish: Finish, mesh: Mesh }

/// Shapes described by their distance from the surface, so that parts can melt into each other like molded plastic.
private struct Form {
    let d: (V3) -> Float, low: V3, high: V3
    static func ball(_ c: V3, _ r: V3) -> Form { Form(d: { p in let q = (p - c) / r, k = len(q); return k < 1e-5 ? -min(r.x, r.y, r.z) : k * (k - 1) / len(q / r) }, low: c - r, high: c + r) }
    /// A rounded rod, thicker at one end if wanted.
    static func rod(_ a: V3, _ b: V3, _ ra: Float, _ rb: Float) -> Form {
        let ab = b - a, l2 = max(dot(ab, ab), 1e-6), m = max(ra, rb)
        return Form(d: { p in let t = max(0, min(1, dot(p - a, ab) / l2)); return len(p - a - ab * t) - (ra + (rb - ra) * t) }, low: V3(min(a.x, b.x), min(a.y, b.y), min(a.z, b.z)) - V3(repeating: m), high: V3(max(a.x, b.x), max(a.y, b.y), max(a.z, b.z)) + V3(repeating: m))
    }
    /// A flat disc facing `axis`, with soft edges. `tall` stretches it upward into an oval.
    static func disc(_ c: V3, axis: V3, radius: Float, half: Float, edge: Float, tall: Float = 1) -> Form {
        let n = unit(axis), r = radius * tall + half
        return Form(d: { p in var q = p - c; q.y /= tall; let y = dot(q, n), x = len(q - n * y), u = x - radius + edge, v = abs(y) - half + edge; let a = max(u, 0), b = max(v, 0); return (a * a + b * b).squareRoot() + min(max(u, v), 0) - edge }, low: c - V3(repeating: r), high: c + V3(repeating: r))
    }
    func melt(_ o: Form, _ k: Float) -> Form { let a = d, b = o.d; return Form(d: { p in let x = a(p), y = b(p), h = max(k - abs(x - y), 0) / k; return min(x, y) - h * h * k / 4 }, low: V3(min(low.x, o.low.x), min(low.y, o.low.y), min(low.z, o.low.z)), high: V3(max(high.x, o.high.x), max(high.y, o.high.y), max(high.z, o.high.z))) }
    /// Keeps only what lies in both.
    func within(_ o: Form) -> Form { let a = d, b = o.d; return Form(d: { max(a($0), b($0)) }, low: V3(max(low.x, o.low.x), max(low.y, o.low.y), max(low.z, o.low.z)), high: V3(min(high.x, o.high.x), min(high.y, o.high.y), min(high.z, o.high.z))) }
    func without(_ o: Form) -> Form { let a = d, b = o.d; return Form(d: { max(a($0), -b($0)) }, low: low, high: high) }
    /// The outside of a form, moved out a little, for paint that sits on its surface.
    func grown(_ g: Float) -> Form { let a = d; return Form(d: { a($0) - g }, low: low - V3(repeating: g), high: high + V3(repeating: g)) }

    /// Turns the shape into triangles: one point in each small cube the surface passes through.
    func mesh(_ detail: Int) -> Mesh {
        let size = high - low, step = max(size.x, size.y, size.z) / Float(detail), o = low - V3(repeating: step * 2)
        let n = [size.x, size.y, size.z].map { Int(($0 / step).rounded(.up)) + 5 }, nx = n[0], ny = n[1], nz = n[2]
        func at(_ x: Int, _ y: Int, _ z: Int) -> Int { x + nx * (y + ny * z) }
        var v = [Float](repeating: 0, count: nx * ny * nz), slot = [Int32](repeating: -1, count: nx * ny * nz), m = Mesh()
        for z in 0..<nz { for y in 0..<ny { for x in 0..<nx { v[at(x, y, z)] = d(o + V3(Float(x), Float(y), Float(z)) * step) } } }
        let corners = (0..<8).map { ($0 & 1, $0 >> 1 & 1, $0 >> 2 & 1) }, edges = [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7)]
        for z in 0..<nz - 1 { for y in 0..<ny - 1 { for x in 0..<nx - 1 {
            let c = corners.map { v[at(x + $0.0, y + $0.1, z + $0.2)] }; guard c.contains(where: { $0 < 0 }), c.contains(where: { $0 >= 0 }) else { continue }
            var s = V3(0, 0, 0), k: Float = 0
            for (a, b) in edges where (c[a] < 0) != (c[b] < 0) { let t = c[a] / (c[a] - c[b]), p = V3(Float(corners[a].0), Float(corners[a].1), Float(corners[a].2)), q = V3(Float(corners[b].0), Float(corners[b].1), Float(corners[b].2)); s += p + (q - p) * t; k += 1 }
            let p = o + (V3(Float(x), Float(y), Float(z)) + s / k) * step, h = step * 0.4
            let g = V3(d(p + V3(h, 0, 0)) - d(p - V3(h, 0, 0)), d(p + V3(0, h, 0)) - d(p - V3(0, h, 0)), d(p + V3(0, 0, h)) - d(p - V3(0, 0, h)))
            slot[at(x, y, z)] = Int32(m.points.count); let u = unit(g); m.points.append(p - u * d(p)); m.normals.append(u)
        } } }
        func quad(_ a: Int, _ b: Int, _ c: Int, _ e: Int, _ flip: Bool) {
            let q = [slot[a], slot[b], slot[c], slot[e]]; guard !q.contains(-1) else { return }; let i = q.map { UInt32($0) }
            m.faces += flip ? [i[0], i[2], i[1], i[0], i[3], i[2]] : [i[0], i[1], i[2], i[0], i[2], i[3]]
        }
        for z in 1..<nz - 1 { for y in 1..<ny - 1 { for x in 1..<nx - 1 {
            let a = v[at(x, y, z)] < 0
            if a != (v[at(x + 1, y, z)] < 0) { quad(at(x, y - 1, z - 1), at(x, y, z - 1), at(x, y, z), at(x, y - 1, z), !a) }
            if a != (v[at(x, y + 1, z)] < 0) { quad(at(x - 1, y, z - 1), at(x - 1, y, z), at(x, y, z), at(x, y, z - 1), !a) }
            if a != (v[at(x, y, z + 1)] < 0) { quad(at(x - 1, y - 1, z), at(x, y - 1, z), at(x, y, z), at(x - 1, y, z), !a) }
        } } }
        return m
    }
}
extension Mesh {
    /// A round tube along a line of points. `flat` squeezes it, for a headband.
    static func tube(_ l: [V3], _ r: Float, sides: Int = 12, flat: Float = 1, up: V3 = V3(0, 0, 1)) -> Mesh {
        var m = Mesh(); guard l.count > 1 else { return m }
        for (i, p) in l.enumerated() {
            let t = unit(l[min(i + 1, l.count - 1)] - l[max(i - 1, 0)]); var a = up - t * dot(up, t); a = len(a) < 1e-3 ? unit(cross(t, V3(1, 0, 0))) : unit(a); let b = cross(t, a)
            for s in 0..<sides { let w = Float(s) / Float(sides) * 2 * .pi, x = cos(w), y = sin(w); m.points.append(p + a * x * r * flat + b * y * r); m.normals.append(unit(a * x / flat + b * y)) }
        }
        for i in 0..<l.count - 1 { for s in 0..<sides { let a = UInt32(i * sides + s), b = UInt32(i * sides + (s + 1) % sides), c = a + UInt32(sides), e = b + UInt32(sides); m.faces += [a, b, c, b, e, c] } }
        for (i, sign) in [(0, Float(-1)), (l.count - 1, Float(1))] {
            let t = unit(l[min(i + 1, l.count - 1)] - l[max(i - 1, 0)]) * sign, base = UInt32(m.points.count); m.points.append(l[i]); m.normals.append(t)
            for s in 0..<sides { m.points.append(m.points[i * sides + s]); m.normals.append(t) }
            for s in 0..<sides { let a = base + 1 + UInt32(s), b = base + 1 + UInt32((s + 1) % sides); m.faces += sign > 0 ? [base, a, b] : [base, b, a] }
        }
        return m
    }
}
/// Onset's own two small models. They are plain on purpose, because they are seen at the size of an icon.
enum EarModel {
    static func build(_ k: EarKind) -> [EarPart] { k == .airPods ? [Float(-1), 1].flatMap(bud) : headphones() }
    /// One earbud with a stem. `s` is the side. The two lean apart a little, so they never read as one shape.
    private static func bud(_ s: Float) -> [EarPart] {
        let x = 0.56 * s, tip = V3(x - 0.17 * s, 0.50, 0.24), out = unit(V3(-0.55 * s, -0.08, 0.72))
        let top = V3(x + 0.13 * s, 0.50, -0.10), end = V3(x + 0.20 * s, -0.80, -0.02), foot = unit(end - top)
        let shell = Form.ball(V3(x, 0.52, 0), V3(0.35, 0.36, 0.33)).melt(.ball(tip, V3(0.21, 0.20, 0.23)), 0.22).melt(.rod(top, end, 0.150, 0.128), 0.26)
        let mouth = Form.ball(tip + out * 0.21, V3(0.135, 0.105, 0.135))
        return [EarPart(finish: .shell, mesh: shell.mesh(56)), EarPart(finish: .dark, mesh: shell.grown(0.007).within(mouth).mesh(26)),
                EarPart(finish: .metal, mesh: Form.disc(end + foot * 0.105, axis: foot, radius: 0.088, half: 0.030, edge: 0.024).mesh(20))]
    }
    /// A band with a soft inside, two thin arms, two oval cups and two hollow cushions.
    private static func headphones() -> [EarPart] {
        func arc(_ w: Float, _ h: Float, _ a: Float) -> [V3] { (0...40).map { i in let t = a + (Float.pi - 2 * a) * Float(i) / 40; return V3(-cos(t) * w, -0.12 + sin(t) * h, 0) } }
        var parts = [EarPart(finish: .shell, mesh: .tube(arc(0.80, 1.08, 0.16), 0.052, sides: 18, flat: 2.3)), EarPart(finish: .cushion, mesh: .tube(arc(0.735, 1.005, 0.62), 0.048, sides: 16, flat: 2.0))]
        for s in [Float(-1), 1] {
            let c = V3(0.80 * s, -0.42, 0), side = V3(1, 0, 0)
            parts.append(EarPart(finish: .metal, mesh: .tube([V3(0.79 * s, 0.10, 0), V3(0.815 * s, -0.02, 0), V3(0.82 * s, -0.16, 0)], 0.034, sides: 14)))
            parts.append(EarPart(finish: .shell, mesh: Form.disc(c, axis: side, radius: 0.37, half: 0.115, edge: 0.105, tall: 1.18).mesh(46)))
            parts.append(EarPart(finish: .cushion, mesh: Form.disc(c - V3(0.17 * s, 0, 0), axis: side, radius: 0.35, half: 0.095, edge: 0.09, tall: 1.18).without(.disc(c - V3(0.26 * s, 0, 0), axis: side, radius: 0.20, half: 0.10, edge: 0.05, tall: 1.25)).mesh(46)))
        }
        return parts
    }
}
