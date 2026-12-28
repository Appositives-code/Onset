import Foundation
import SwiftUI

struct Sensor: Identifiable, Equatable {
    let id: String, name: String, group: Group
    var value: Double
    enum Group: String, CaseIterable { case cpu = "Processor", gpu = "Graphics", memory = "Memory and storage", battery = "Battery", body = "Case and airflow", other = "Other sensors" }
}
struct Fan: Identifiable, Equatable { let id: Int; var rpm: Double, min: Double, max: Double, manual: Bool
    var fraction: Double { max > min ? Swift.min(1, Swift.max(0, (rpm - min) / (max - min))) : 0 } }

/// Reads the Mac's own temperature sensors through the SMC. Nothing is estimated.
final class SMC {
    static let shared = SMC()
    private let lock = NSLock()
    private var temps: [(key: String, name: String, group: Sensor.Group)] = []
    private var scanned = false

    static let names: [String: (String, Sensor.Group)] = [
        "TC0P": ("CPU, beside the chip", .cpu), "TC0E": ("CPU die, peak estimate", .cpu), "TC0F": ("CPU die", .cpu),
        "TCXC": ("CPU package", .cpu), "TCMX": ("Hottest spot in the CPU", .cpu), "TCSA": ("CPU system agent", .cpu),
        "TCGC": ("Built-in Intel graphics", .gpu), "TGDD": ("Radeon chip", .gpu), "TG0D": ("Graphics chip", .gpu), "TG0P": ("Radeon, beside the chip", .gpu), "TG1P": ("Radeon, second sensor", .gpu),
        "TGDE": ("Radeon chip, edge", .gpu), "TGDF": ("Radeon chip, filtered", .gpu), "TGVF": ("Radeon power stage, filtered", .gpu), "TGVP": ("Radeon power stage", .gpu),
        "TM0P": ("Memory", .memory), "TH0F": ("SSD, filtered", .memory), "TH0X": ("SSD, hottest", .memory),
        "TH0a": ("SSD bank A1", .memory), "TH0b": ("SSD bank A2", .memory), "TH1a": ("SSD bank B1", .memory), "TH1b": ("SSD bank B2", .memory),
        "TB0T": ("Battery", .battery), "TB1T": ("Battery cell 1", .battery), "TB2T": ("Battery cell 2", .battery),
        "TA0V": ("Surrounding air", .body), "TaLC": ("Airflow, left", .body), "TaRC": ("Airflow, right", .body),
        "Ts0P": ("Palm rest, left", .body), "Ts1P": ("Palm rest, right", .body), "Ts0S": ("Case underside 1", .body), "Ts1S": ("Case underside 2", .body), "Ts2S": ("Case underside 3", .body),
        "Th1H": ("Heat pipe, left", .body), "Th2H": ("Heat pipe, right", .body), "TW0P": ("Wi-Fi", .other), "TPCD": ("Platform controller", .other),
        "Tm0P": ("Logic board", .other), "TTLD": ("Thunderbolt, left", .other), "TTRD": ("Thunderbolt, right", .other),
    ]
    /// Which part an Apple silicon sensor belongs to. The names differ from chip to chip: Tp and Te are processor cores, Tg is graphics, and on M3 Tf holds both.
    static func apple(_ key: String) -> Sensor.Group? {
        let k = Array(key); guard k.count == 4, k[0] == "T" else { return nil }
        switch k[1] {
        case "p", "e": return .cpu
        case "g": return .gpu
        case "m": return .memory
        case "f": return k[2] == "0" || k[2] == "4" ? .cpu : k[2] == "1" || k[2] == "2" ? .gpu : nil
        default: return nil
        }
    }
    /// One number for a chip with dozens of sensors: the middle of its warmest quarter, so a single odd reading doesn't decide it.
    static func warm(_ v: [Double]) -> Double? { let s = v.sorted(by: >), n = max(1, s.count / 4); return s.isEmpty ? nil : s[n / 2] }
    /// The second way on Apple silicon, for a chip whose SMC names are new: macOS's own list. pACC and eACC are the processor's cores. Without them, tdie is the whole chip, which then stands for the processor. tcal is a fixed number and not a temperature.
    static func listed(_ all: [(name: String, value: Double)]) -> [Sensor] {
        let real = all.filter { $0.value > 5 && $0.value < 130 }
        var cpu = real.filter { $0.name.contains("ACC MTR") }; if cpu.isEmpty { cpu = real.filter { $0.name.contains("tdie") } }
        let gpu = real.filter { $0.name.hasPrefix("GPU MTR") }
        return cpu.enumerated().map { Sensor(id: "cpu\($0)", name: "CPU sensor \($0 + 1)", group: .cpu, value: $1.value) } + gpu.enumerated().map { Sensor(id: "gpu\($0)", name: "GPU sensor \($0 + 1)", group: .gpu, value: $1.value) }
    }
    /// Adds from macOS's list only what the SMC left out.
    static func filled(_ out: [Sensor], _ list: () -> [(name: String, value: Double)]) -> [Sensor] {
        let gone = [Sensor.Group.cpu, .gpu].filter { g in !out.contains { $0.group == g } }
        return gone.isEmpty ? out : (listed(list()).filter { gone.contains($0.group) } + out).sorted { $0.group.order < $1.group.order }
    }
    private func scan() {
        scanned = true
        guard onset_smc_open() == 0 else { return }
        var k = [CChar](repeating: 0, count: 5), v = 0.0, t = [CChar](repeating: 0, count: 5)
        for i in 0..<max(0, onset_smc_count()) {
            guard onset_smc_key_at(i, &k) == 0, k[0] == 84 /* T */ else { continue }
            let key = String(cString: k)
            guard onset_smc_read(key, &v, &t) == 0, t[0] == 115 && t[1] == 112 || t[0] == 102 else { continue }
            // A graphics chip that is asleep reads nothing now and wakes later, so known sensors are kept whatever they say.
            if let n = Self.names[key] { temps.append((key, n.0, n.1)); continue }
            #if arch(arm64)
            // Cores that are asleep read nothing now and wake later, so these are kept whatever they say.
            if let g = Self.apple(key) { temps.append((key, "\(["Processor": "CPU", "Graphics": "GPU"][g.rawValue] ?? "Memory") sensor \(key)", g)) }
            #else
            guard v > 5, v < 125 else { continue }
            if key.hasPrefix("TC"), key.hasSuffix("C"), let n = Int(key.dropFirst(2).dropLast()) { temps.append((key, "Core \(n)", .cpu)) }
            #endif
        }
        temps.sort { $0.group.order != $1.group.order ? $0.group.order < $1.group.order : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    /// The same two sensors Apple's powermetrics prints as "CPU die temperature" and "GPU die temperature", so both always agree. The rest are for Macs without them.
    static func processor(_ at: (String) -> Double?) -> Double? { at("TC0F") ?? at("TCXC") }
    /// A sleeping Radeon reads 35°, in powermetrics too.
    static func graphics(_ at: (String) -> Double?) -> Double? { at("TGDD") ?? at("TG0D") ?? at("TGDF") ?? at("TCGC") ?? at("TG0P") }
    /// Without `all`, only the two temperatures and the fans are read, which is all the island needs while no window is open.
    func read(all: Bool = true) -> (sensors: [Sensor], cpu: Double?, gpu: Double?, fans: [Fan], watts: Double?) {
        lock.lock(); defer { lock.unlock() }
        if !scanned { scan() }
        var out: [Sensor] = [], v = 0.0
        func now(_ k: String) -> Double? { var x = 0.0; return temps.contains { $0.key == k } && onset_smc_read(k, &x, nil) == 0 && x > 5 && x < 130 ? x : nil }
        let quick = all ? nil : Self.processor(now), quickGPU = quick == nil ? nil : Self.graphics(now)
        if quick == nil { for t in temps where (all || t.group == .cpu || t.group == .gpu) && onset_smc_read(t.key, &v, nil) == 0 && v > 5 && v < 130 { out.append(Sensor(id: t.key, name: t.name, group: t.group, value: v)) } }
        #if arch(arm64)
        out = Self.filled(out) { var l: [(name: String, value: Double)] = []; onset_warmth { l.append(($0, $1)) }; return l }
        #endif
        func at(_ k: String) -> Double? { out.first { $0.id == k }?.value }
        let cores = out.filter { $0.group == .cpu && $0.name.hasPrefix("Core ") }.map(\.value)
        let armCPU = out.filter { $0.name.hasPrefix("CPU sensor") }.map(\.value), armGPU = out.filter { $0.group == .gpu }.map(\.value)
        let cpu = quick ?? Self.processor(at) ?? cores.max() ?? Self.warm(armCPU) ?? at("TC0P")
        let gpu = quickGPU ?? Self.graphics(at) ?? Self.warm(armGPU)
        var fans: [Fan] = []
        if onset_smc_read("FNum", &v, nil) == 0 {
            for i in 0..<Int(v) {
                func f(_ s: String) -> Double? { var x = 0.0; return onset_smc_read("F\(i)\(s)", &x, nil) == 0 ? x : nil }
                if let r = f("Ac"), let lo = f("Mn"), let hi = f("Mx") { fans.append(Fan(id: i, rpm: r, min: lo, max: hi, manual: f("Md") == 1)) }
            }
        }
        var w = 0.0
        return (out, cpu, gpu, fans, onset_smc_read("PSTR", &w, nil) == 0 && w > 0 ? w : nil)
    }
}
extension Sensor.Group { var order: Int { Self.allCases.firstIndex(of: self)! } }
