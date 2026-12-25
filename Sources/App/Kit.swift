import AppKit
import SwiftUI

/// The pieces every page of the window is made from.

/// Each area of the window has a color, like the sky at a different hour. Deep enough for white symbols.
enum Hue: CaseIterable {
    case home, mac, island, tools, onset
    private var ends: (Int, Int) {
        switch self {
        case .home: return (0x4c8df5, 0xe57a52)
        case .mac: return (0x3f8ff2, 0x1f66cf)
        case .island: return (0xf08a4b, 0xd4476f)
        case .tools: return (0x8f74f2, 0x5a55d6)
        case .onset: return (0x76808f, 0x525a67)
        }
    }
    var fill: LinearGradient { LinearGradient(colors: [RGB(hex: ends.0).color, RGB(hex: ends.1).color], startPoint: .topLeading, endPoint: .bottomTrailing) }
    /// For symbols and lines on the page itself.
    var ink: Color { let c = RGB(hex: self == .home ? 0x4c8df5 : self == .island ? 0xe8703f : ends.0); return Theme.pair(c.mixed(with: .white, 0.18).ns, c.deep.ns) }
    var glow: Color { RGB(hex: ends.0).color }
    var late: Color { RGB(hex: ends.1).color }
}
private struct HueKey: EnvironmentKey { static let defaultValue = Hue.mac }
private struct PageKey: EnvironmentKey { static let defaultValue: Page? = nil }
extension EnvironmentValues {
    var hue: Hue { get { self[HueKey.self] } set { self[HueKey.self] = newValue } }
    var page: Page? { get { self[PageKey.self] } set { self[PageKey.self] = newValue } }
}

/// A symbol in its area's color on a small piece of glass.
struct Glyph: View {
    @Environment(\.hue) private var hue
    @Environment(\.colorScheme) private var scheme
    let symbol: String; var size: CGFloat = 26, on = true
    var body: some View {
        let s = RoundedRectangle(cornerRadius: size * 0.29, style: .continuous), dark = scheme == .dark
        Image(systemName: symbol).font(.system(size: size * 0.46, weight: .semibold)).foregroundStyle(on ? AnyShapeStyle(hue.ink) : AnyShapeStyle(.secondary)).frame(width: size, height: size)
            .background { s.fill(.white.opacity(dark ? 0.10 : 0.7)).overlay { s.strokeBorder(.white.opacity(dark ? 0.18 : 0.95), lineWidth: 0.8) } }.accessibilityHidden(true)
    }
}
/// The top of a page: what it is, in a few words, with anything that acts on the whole page at the end.
struct Head<E: View>: View {
    @Environment(\.page) private var page
    let t: String, d: String; let end: E
    init(t: String, d: String, @ViewBuilder end: () -> E) { self.t = t; self.d = d; self.end = end() }
    var body: some View {
        HStack(spacing: 14) {
            if let p = page { Glyph(symbol: p.symbol, size: 44) }
            VStack(alignment: .leading, spacing: 2) { Text(t).font(.system(size: 26, weight: .bold)).accessibilityAddTraits(.isHeader); Text(d).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 12); end
        }
    }
}
extension Head where E == EmptyView { init(t: String, d: String) { self.init(t: t, d: d) { EmptyView() } } }

struct Scroll<C: View>: View {
    @ViewBuilder let c: () -> C
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 16, content: c).padding(.horizontal, 30).padding(.top, 38).padding(.bottom, 30).frame(maxWidth: 860, alignment: .leading).frame(maxWidth: .infinity) } }
}
/// A card: a clear pane with a bright rim, lit from above. It lies on glass already, so it isn't another layer of it.
struct CardBack: ViewModifier {
    var corner: CGFloat = 16, on = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.hue) private var hue
    func body(content: Content) -> some View {
        let s = RoundedRectangle(cornerRadius: corner, style: .continuous), dark = scheme == .dark
        content.background { s.fill(.white.opacity(dark ? 0.075 : 0.55)) }
            .overlay { s.strokeBorder(on ? AnyShapeStyle(hue.ink) : AnyShapeStyle(LinearGradient(colors: [.white.opacity(dark ? 0.24 : 1), .white.opacity(dark ? 0.06 : 0.45)], startPoint: .top, endPoint: .bottom)), lineWidth: on ? 2 : 0.8).allowsHitTesting(false) }
    }
}
extension View { func card(_ corner: CGFloat = 16, on: Bool = false) -> some View { modifier(CardBack(corner: corner, on: on)) } }
struct Panel<C: View>: View {
    var pad: CGFloat = 16
    @ViewBuilder let c: () -> C
    var body: some View { VStack(alignment: .leading, spacing: 11, content: c).padding(pad).frame(maxWidth: .infinity, alignment: .leading).card() }
}
struct Trailing: ToggleStyle {
    @Environment(\.hue) private var hue
    func makeBody(configuration c: Configuration) -> some View { HStack(spacing: 14) { c.label.font(.system(size: 13)); Spacer(minLength: 0); Toggle("", isOn: c.$isOn).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(hue.ink) }.frame(minHeight: 24) }
}
func label(_ t: String, _ d: String) -> some View { VStack(alignment: .leading, spacing: 2) { Text(t).font(.system(size: 13)); Text(d).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) } }
/// The name of a group of cards.
struct Group2: View { let t: String; init(_ t: String) { self.t = t }; var body: some View { Text(t).font(.system(size: 15, weight: .semibold)).padding(.top, 6).accessibilityAddTraits(.isHeader) } }

/// A reading as an open ring with its number in the middle.
struct Dial: View {
    @Environment(\.hue) private var hue
    let value: Double?, text: String, name: String; var note = "", size: CGFloat = 92, tint: Color? = nil
    private static let gap = 0.17
    var body: some View {
        let v = min(1, max(0, value ?? 0)), w = size * 0.095, all = 1 - Self.gap, c = tint ?? hue.ink
        VStack(spacing: 7) {
            ZStack {
                Circle().trim(from: 0, to: all).stroke(Color.primary.opacity(0.09), style: StrokeStyle(lineWidth: w, lineCap: .round))
                Circle().trim(from: 0, to: max(0.002, all * v)).stroke(AngularGradient(colors: [c.opacity(0.55), c], center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * all)), style: StrokeStyle(lineWidth: w, lineCap: .round)).opacity(value == nil ? 0 : 1)
            }.rotationEffect(.degrees(90 + 180 * Self.gap)).padding(w / 2)
                .overlay { Text(text).font(.system(size: size * 0.225, weight: .semibold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1).padding(.horizontal, w * 1.6) }.frame(width: size, height: size)
            VStack(spacing: 1) { Text(name).font(.system(size: 12.5, weight: .medium)); if !note.isEmpty { Text(note).font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8) } }
        }.frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(note.isEmpty ? text : "\(text), \(note)")
    }
}
/// One upright bar for each thread of the processor.
struct Bars: View {
    @Environment(\.hue) private var hue
    let values: [Double]; var height: CGFloat = 46
    var body: some View {
        HStack(alignment: .bottom, spacing: 5) { ForEach(Array(values.enumerated()), id: \.offset) { i, v in
            ZStack(alignment: .bottom) { Capsule().fill(Color.primary.opacity(0.07)); Capsule().fill(hue.fill).frame(height: max(5, height * CGFloat(min(1, max(0, v))))) }.frame(height: height).frame(maxWidth: 18).help("Thread \(i + 1): \(Int((v * 100).rounded()))%")
        } }.frame(maxWidth: .infinity).accessibilityElement().accessibilityLabel("Processor threads").accessibilityValue("\(values.count) threads, busiest at \(Int(((values.max() ?? 0) * 100).rounded())) percent")
    }
}
/// A name and what it is, on one line.
struct Fact: View { let n: String, v: String; init(_ n: String, _ v: String) { self.n = n; self.v = v }; var body: some View { HStack { Text(n); Spacer(minLength: 8); Text(v).foregroundStyle(.secondary).monospacedDigit() }.font(.system(size: 12.5)).frame(minHeight: 18).accessibilityElement(children: .combine) } }

/// A page whose feature is off shows what it would do, and one button.
struct Invite: View {
    @ObservedObject private var t = Tools.shared
    @Environment(\.hue) private var hue
    let f: Feat, title: String, lines: [(String, String)]
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: f.symbol).font(.system(size: 34, weight: .medium)).foregroundStyle(hue.ink).frame(width: 78, height: 78).background { GlassPill(corner: 23) }
            Text(title).font(.system(size: 19, weight: .bold)).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 9) { ForEach(lines, id: \.1) { s, l in HStack(spacing: 10) { Image(systemName: s).foregroundStyle(hue.ink).frame(width: 20); Text(l).font(.system(size: 13)) } } }
            Button { withAnimation(.spring(response: 0.4, dampingFraction: 1)) { t.set(f, true) } } label: { Text("Turn on \(f.title)").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 20).frame(height: 34).background(hue.fill, in: Capsule()) }.buttonStyle(Press())
        }.padding(.vertical, 34).padding(.horizontal, 24).frame(maxWidth: .infinity).card(20)
    }
}
/// A button that gives a little under the pointer.
struct Press: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.965 : 1).opacity(c.isPressed ? 0.85 : 1).animation(.spring(response: 0.25, dampingFraction: 0.9), value: c.isPressed).contentShape(Rectangle()) } }
/// A row of choices in one capsule. The chosen one is a pill that slides.
struct Choices<V: Hashable>: View {
    @Namespace private var space
    let all: [(V, String, String?)]; @Binding var v: V
    init(_ v: Binding<V>, _ all: [(V, String, String?)]) { _v = v; self.all = all }
    var body: some View {
        HStack(spacing: 2) { ForEach(all, id: \.0) { x, n, s in
            let on = v == x
            Button { withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) { v = x } } label: {
                HStack(spacing: 6) { if let s { Image(systemName: s) }; Text(n).lineLimit(1) }.font(.system(size: 12.5, weight: on ? .semibold : .medium)).foregroundStyle(.primary.opacity(on ? 1 : 0.7))
                    .padding(.horizontal, 13).frame(maxWidth: .infinity).frame(height: 28).background { if on { GlassPill(corner: 14).matchedGeometryEffect(id: "pill", in: space) } }.contentShape(Capsule())
            }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
        } }.padding(3).background(Color.primary.opacity(0.07), in: Capsule())
    }
}

// MARK: The sky

/// Onset's own picture: a horizon whose light follows the time of day.
struct Sky: View {
    var hour: Double = { let c = Calendar.current.dateComponents([.hour, .minute], from: Date()); return Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60 }()
    /// Top, middle and horizon for a few hours, blended between them.
    private static let looks: [(Double, Int, Int, Int)] = [(0, 0x070b1e, 0x111a3c, 0x26305c), (4.5, 0x0a1130, 0x27305f, 0x6a4d78), (6.5, 0x24408c, 0x8a78b8, 0xffa66b), (9, 0x2f74d0, 0x7db4ee, 0xffe3c2), (13, 0x2a78dc, 0x6cb2f3, 0xcfe8fb), (17, 0x3268c4, 0x92a8dc, 0xffd29a), (19, 0x2b3777, 0xa5628f, 0xff8f58), (20.7, 0x141c46, 0x3d3569, 0x8a5373), (24, 0x070b1e, 0x111a3c, 0x26305c)]
    static func colors(_ h: Double) -> [RGB] {
        let i = max(0, (looks.firstIndex { $0.0 > h } ?? looks.count - 1) - 1), a = looks[i], b = looks[min(i + 1, looks.count - 1)], k = b.0 > a.0 ? (h - a.0) / (b.0 - a.0) : 0
        return [(a.1, b.1), (a.2, b.2), (a.3, b.3)].map { RGB(hex: $0.0).mixed(with: RGB(hex: $0.1), k) }
    }
    static func greeting(_ h: Double) -> String { h < 5 ? "Good night" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening" }
    @State private var up = false
    var body: some View {
        let c = Self.colors(hour).map(\.color), night = hour < 5.5 || hour > 20.2, along = night ? ((hour > 12 ? hour : hour + 24) - 20) / 10 : (hour - 5.5) / 14.7, high = sin(.pi * min(1, max(0, along)))
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, at = CGPoint(x: w * (0.08 + 0.84 * along), y: h * (0.86 - 0.56 * high) + (up ? 0 : h * 0.35))
            ZStack {
                LinearGradient(stops: [.init(color: c[0], location: 0), .init(color: c[1], location: 0.55), .init(color: c[2], location: 1)], startPoint: .top, endPoint: .bottom)
                if night { ForEach(0..<26, id: \.self) { i in let x = Double((i * 73 + 19) % 101) / 101, y = Double((i * 37 + 11) % 61) / 61; Circle().fill(.white.opacity(0.25 + Double(i % 4) * 0.16)).frame(width: i % 5 == 0 ? 2.2 : 1.4).position(x: w * x, y: h * 0.72 * y) } }
                Circle().fill(RadialGradient(colors: [(night ? Color(red: 0.86, green: 0.9, blue: 1) : c[2]).opacity(0.75), .clear], center: .center, startRadius: 4, endRadius: h * 0.75)).frame(width: h * 1.5, height: h * 1.5).position(at)
                Circle().fill(night ? Color(red: 0.93, green: 0.95, blue: 1) : Color(red: 1, green: 0.96, blue: 0.86)).frame(width: night ? 24 : 34).position(at)
                Hill(y: 0.80, tall: 0.07, waves: 1.3, shift: 0.4).fill(Self.colors(hour)[1].mixed(with: Self.colors(hour)[0], 0.55).color.opacity(0.75))
                Hill(y: 0.90, tall: 0.055, waves: 1.9, shift: 2.1).fill(Self.colors(hour)[0].mixed(with: .black, 0.32).color.opacity(0.92))
            }
        }.clipped().accessibilityHidden(true).onAppear { if Island.calm { up = true } else { withAnimation(.easeOut(duration: 1.1)) { up = true } } }
    }
}
private struct Hill: Shape {
    let y: Double, tall: Double, waves: Double, shift: Double
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            for i in 0...60 { let t = Double(i) / 60; p.addLine(to: CGPoint(x: r.minX + r.width * t, y: r.minY + r.height * (y - tall * (sin(t * .pi * 2 * waves + shift) + 0.4 * sin(t * .pi * 2 * waves * 2.3 + shift * 3))))) }
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.closeSubpath()
        }
    }
}
