import Foundation

/// Five tone bands for one app's sound. Set from the main thread, run on the audio thread.
final class Equalizer {
    struct Band { let name: String, hertz: Double, kind: Kind }
    enum Kind { case low, bell, high }
    static let bands = [Band(name: "Deep", hertz: 70, kind: .low), Band(name: "Warm", hertz: 250, kind: .bell), Band(name: "Voice", hertz: 1000, kind: .bell), Band(name: "Clear", hertz: 3500, kind: .bell), Band(name: "Bright", hertz: 9000, kind: .high)]
    static let range = -12.0...12.0
    static let flat = [Double](repeating: 0, count: 5)
    static let presets: [(String, [Double])] = [("Flat", flat), ("More bass", [6, 3, 0, 0, 0]), ("Speech", [-5, -1, 3, 4, 0]), ("Late night", [-4, 0, 2, 1, -2]), ("Sparkle", [1, 0, 0, 2, 5])]

    private static let n = 5
    /// Two full sets of numbers. A new set is written to the idle one, then swapped in, so the audio thread never reads half of a change.
    private let sets: UnsafeMutablePointer<Float>
    private let memory: UnsafeMutablePointer<Float>
    private var live = 0, on = false
    private var gains = Equalizer.flat, rate = 0.0

    init() {
        sets = .allocate(capacity: 2 * Self.n * 5); sets.initialize(repeating: 0, count: 2 * Self.n * 5)
        memory = .allocate(capacity: 2 * Self.n * 2); memory.initialize(repeating: 0, count: 2 * Self.n * 2)
    }
    deinit { sets.deallocate(); memory.deallocate() }

    func set(_ g: [Double], rate r: Double) {
        guard g.count == Self.n, r > 0, g != gains || r != rate else { return }
        gains = g; rate = r
        let next = 1 - live
        for (i, b) in Self.bands.enumerated() {
            let c = Self.numbers(b, min(Self.range.upperBound, max(Self.range.lowerBound, g[i])), r)
            for k in 0..<5 { sets[(next * Self.n + i) * 5 + k] = Float(c[k]) }
        }
        live = next; on = g.contains { abs($0) > 0.05 }
    }
    /// One sample of one side, 0 for left and 1 for right.
    @inline(__always) func run(_ x: Float, _ side: Int) -> Float {
        guard on else { return x }
        var v = x; let base = live * Self.n
        for i in 0..<Self.n {
            let c = sets + (base + i) * 5, z = memory + (side * Self.n + i) * 2
            let y = c[0] * v + z[0]
            z[0] = c[1] * v - c[3] * y + z[1]; z[1] = c[2] * v - c[4] * y; v = y
        }
        return v
    }
    /// The standard audio cookbook filters, returned as b0, b1, b2, a1, a2.
    static func numbers(_ b: Band, _ db: Double, _ rate: Double) -> [Double] {
        let a = pow(10, db / 40), w = 2 * Double.pi * min(b.hertz, rate * 0.45) / rate, c = cos(w), s = sin(w)
        var v: (Double, Double, Double, Double, Double, Double)
        switch b.kind {
        case .bell: let q = s / 1.8; v = (1 + q * a, -2 * c, 1 - q * a, 1 + q / a, -2 * c, 1 - q / a)
        case .low: let q = s / 2 * 2.0.squareRoot(), r = 2 * a.squareRoot() * q; v = (a * ((a + 1) - (a - 1) * c + r), 2 * a * ((a - 1) - (a + 1) * c), a * ((a + 1) - (a - 1) * c - r), (a + 1) + (a - 1) * c + r, -2 * ((a - 1) + (a + 1) * c), (a + 1) + (a - 1) * c - r)
        case .high: let q = s / 2 * 2.0.squareRoot(), r = 2 * a.squareRoot() * q; v = (a * ((a + 1) + (a - 1) * c + r), -2 * a * ((a - 1) + (a + 1) * c), a * ((a + 1) + (a - 1) * c - r), (a + 1) - (a - 1) * c + r, 2 * ((a - 1) - (a + 1) * c), (a + 1) - (a - 1) * c - r)
        }
        return [v.0 / v.3, v.1 / v.3, v.2 / v.3, v.4 / v.3, v.5 / v.3]
    }
    /// How much a tone is raised or lowered, in decibels, for the drawn curve and the checks.
    static func response(_ gains: [Double], at hertz: Double, rate: Double = 48000) -> Double {
        let w = 2 * Double.pi * hertz / rate; var total = 0.0
        for (i, b) in bands.enumerated() where i < gains.count {
            let k = numbers(b, gains[i], rate)
            let top = pow(k[0] + k[1] * cos(w) + k[2] * cos(2 * w), 2) + pow(k[1] * sin(w) + k[2] * sin(2 * w), 2)
            let under = pow(1 + k[3] * cos(w) + k[4] * cos(2 * w), 2) + pow(k[3] * sin(w) + k[4] * sin(2 * w), 2)
            total += 10 * log10(top / under)
        }
        return total
    }
}

import SwiftUI

/// The shape of the sound, with five points to drag. Pulling one up or down bends the curve around it.
struct ToneEditor: View {
    @Binding var tone: [Double]
    @State private var held: Int?
    private static let high: CGFloat = 84, top = 14.0
    /// Where the points sit. The two at the ends are drawn further out, where their full effect shows.
    private static let spots: [Double] = [44, 250, 1000, 3500, 11000]
    private static func x(_ hz: Double, _ w: CGFloat) -> CGFloat { w * CGFloat(log(hz / 22) / log(20000 / 22.0)) }
    private static func y(_ db: Double) -> CGFloat { high / 2 - CGFloat(max(-top, min(top, db)) / top) * (high / 2 - 8) }
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 3) {
                GeometryReader { g in
                    let w = g.size.width
                    ZStack(alignment: .topLeading) {
                        Rectangle().fill(.primary.opacity(0.14)).frame(height: 1).offset(y: Self.high / 2)
                        curve(w, filled: true).fill(Theme.accent.opacity(0.22))
                        curve(w, filled: false).stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        ForEach(0..<Self.spots.count, id: \.self) { point($0, w) }
                    }.coordinateSpace(name: "tone")
                }.frame(height: Self.high)
                GeometryReader { g in ForEach(0..<Self.spots.count, id: \.self) { i in Text(Equalizer.bands[i].name).font(.system(size: 10, weight: held == i ? .semibold : .regular)).foregroundStyle(held == i ? .primary : .secondary).fixedSize().position(x: Self.x(Self.spots[i], g.size.width), y: 7) } }.frame(height: 14).accessibilityHidden(true)
            }
            Menu("Presets") { ForEach(Equalizer.presets, id: \.0) { n, g in Button(n) { withAnimation(Theme.spring) { tone = g } } } }.menuStyle(.borderlessButton).fixedSize().font(.system(size: 11))
        }.padding(12).background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    private func curve(_ w: CGFloat, filled: Bool) -> Path {
        Path { p in
            for i in 0...80 {
                let hz = 22 * pow(20000 / 22.0, Double(i) / 80), q = CGPoint(x: w * CGFloat(i) / 80, y: Self.y(Equalizer.response(tone, at: hz)))
                if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
            }
            if filled { p.addLine(to: CGPoint(x: w, y: Self.high / 2)); p.addLine(to: CGPoint(x: 0, y: Self.high / 2)); p.closeSubpath() }
        }
    }
    private func point(_ i: Int, _ w: CGFloat) -> some View {
        let on = held == i, z: CGFloat = on ? 17 : 13
        return Circle().fill(on ? Theme.accent : Color(white: 0.35)).overlay(Circle().strokeBorder(on ? Color(white: 0.35) : Theme.accent, lineWidth: 2.5)).frame(width: z, height: z).frame(width: 30, height: 30).contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("tone")).onChanged { d in held = i; set(i, Double((Self.high / 2 - d.location.y) / (Self.high / 2 - 8)) * Self.top) }.onEnded { _ in held = nil })
            .animation(.easeOut(duration: 0.12), value: on).position(x: Self.x(Self.spots[i], w), y: Self.y(tone[i]))
            .accessibilityElement().accessibilityLabel(Equalizer.bands[i].name).accessibilityValue("\(Int(tone[i].rounded())) decibels").accessibilityAdjustableAction { set(i, tone[i] + ($0 == .increment ? 1 : -1)) }
    }
    /// Settles in the middle when close to it, so flat is easy to find again.
    private func set(_ i: Int, _ v: Double) { let r = Equalizer.range; var t = tone; t[i] = abs(v) < 0.8 ? 0 : min(r.upperBound, max(r.lowerBound, (v * 2).rounded() / 2)); if t != tone { if t[i] == 0 { Haptic.tap() }; tone = t } }
}
