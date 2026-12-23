import SwiftUI

/// The temperatures you want the CPU kept between, in Celsius.
struct KeepRange: Codable, Equatable {
    var on = false, low = 80.0, high = 85.0
    /// The helper gives the fans back at 92°, so the top stays under that.
    static let lows = 50.0...87.0, highs = 53.0...90.0, gap = 3.0
    mutating func setLow(_ v: Double) { low = min(max(v.rounded(), Self.lows.lowerBound), Self.lows.upperBound); high = max(high, low + Self.gap) }
    mutating func setHigh(_ v: Double) { high = min(max(v.rounded(), Self.highs.lowerBound), Self.highs.upperBound); low = min(low, high - Self.gap) }
}

/// Decides how fast the fans should run. It touches nothing itself, so every rule can be tested.
/// Fans run slowest at the bottom of the range and fastest at the top, so the temperature settles in between.
struct FanKeeper {
    enum Move: Equatable { case fan(Int), auto }
    private(set) var away = false, smooth: Double?
    private var over = 0, rest = 0
    /// Graphics chips run hotter than processors. From here the fans speed up for them too, and at the top macOS takes over.
    static let graphics = 85.0...97.0
    /// Called every few seconds with the temperatures of the CPU and graphics chips.
    mutating func step(_ t: Double?, gpu: Double? = nil, _ r: KeepRange) -> Move {
        guard let t else { return leave() }
        // Chips jump several degrees in an instant, so follow the trend. Rising counts for more than falling.
        let s = smooth.map { $0 + (t - $0) * (t > $0 ? 0.5 : 0.25) } ?? t; smooth = s
        let g = gpu ?? 0, gs = Self.graphics
        if away { rest += 1; if rest < 5 || g > gs.upperBound - 4 || s > r.high - (r.high - r.low) * 0.4 { return .auto }; away = false }
        over = s > r.high || g >= gs.upperBound ? over + 1 : 0
        if over >= 3 { return leave() }
        let want = max((s - r.low) / max(1, r.high - r.low), (g - gs.lowerBound) / (gs.upperBound - gs.lowerBound))
        return .fan(Int((min(1, max(0, want)) * 20).rounded()) * 5)
    }
    /// Leaves the fans to macOS until things cool down.
    @discardableResult mutating func leave() -> Move { away = true; over = 0; rest = 0; return .auto }
}

struct KeepEditor: View {
    @ObservedObject var p = Power.shared
    @ObservedObject var s = Stats.shared
    private func line(_ t: String, _ v: Double, _ r: ClosedRange<Double>, _ set: @escaping (inout KeepRange, Double) -> Void) -> some View {
        HStack { Text(t).font(.system(size: 13)).frame(width: 60, alignment: .leading); Slider(value: Binding(get: { v }, set: { n in var k = p.keep; set(&k, n); if k != p.keep { p.keep = k } }), in: r).accessibilityLabel(t); Text(Prefs.shared.temp(v, digits: 0)).monospacedDigit().frame(width: 44, alignment: .trailing) }
    }
    var body: some View {
        line("Between", p.keep.low, KeepRange.lows) { $0.setLow($1) }
        line("and", p.keep.high, KeepRange.highs) { $0.setHigh($1) }
        let hi = Prefs.shared.temp(p.keep.high, digits: 0)
        Text(p.keepAway ? "Too hot for this range, so macOS is running the fans until it cools down." : p.keepFan.map { "CPU \(s.cpuTemp.map { Prefs.shared.temp($0, digits: 0) } ?? "–"), fans at \($0)%" } ?? "Starting…").font(.system(size: 12.5, weight: .medium)).foregroundStyle(p.keepAway ? Theme.ember : .primary).monospacedDigit()
        Text("Fans speed up as the CPU warms through this range. If it stays above \(hi), macOS takes over the fans. A Mac that isn't working hard stays cooler than this, with the fans at their slowest. They also speed up if the graphics chip gets hot.").font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// `Onset --fan-check` keeps this Mac's real temperature in a range for a short while, then gives the fans back.
enum FanCheck {
    static func run() -> Bool {
        guard Power.ask("ping") != nil else { print("SKIP fan check: the helper is not installed"); return true }
        defer { print("INFO gave the fans back: \(Power.ask("fan auto") ?? "no answer")") }
        guard let now = SMC.shared.read().cpu else { print("FAIL no temperature"); return false }
        var k = FanKeeper(), ok = true
        func go(_ name: String, _ r: KeepRange, _ n: Int) -> (FanKeeper.Move, [Double]) {
            var m = FanKeeper.Move.auto
            for _ in 0..<n { let h = SMC.shared.read(), t = h.cpu; m = k.step(t, gpu: h.gpu, r); let a = Power.ask(m == .auto ? "fan auto" : { if case .fan(let p) = m { return "fan \(p)" }; return "" }()); print("INFO \(name): CPU \(Int(t ?? 0))° graphics \(Int(h.gpu ?? 0))° \(m) \(a ?? "no answer") \(SMC.shared.read().fans.map { Int($0.rpm) })"); if a != "ok", a != "err hot" { ok = false }; Thread.sleep(forTimeInterval: 3) }
            return (m, SMC.shared.read().fans.map(\.rpm))
        }
        let before = SMC.shared.read().fans.map(\.rpm); var warm = KeepRange(on: true); warm.setHigh(now + 4); warm.setLow(now - 12)
        let a = go("in range", warm, 7); if case .fan(let p) = a.0 { print("PASS fans follow the temperature: \(p)%, \(before.map { Int($0) }) to \(a.1.map { Int($0) }) rpm") } else { print("INFO it got too hot for the range") }
        var cold = KeepRange(on: true); cold.setLow(50); cold.setHigh(53); k = FanKeeper()
        let b = go("too hot", cold, 5); let auto = Power.ask("ping") == "ok auto"
        if now > 60 { print(b.0 == .auto && k.away && auto ? "PASS" : "FAIL", "macOS gets the fans back when it is too hot"); ok = ok && b.0 == .auto && auto }
        return ok
    }
}
