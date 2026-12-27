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
