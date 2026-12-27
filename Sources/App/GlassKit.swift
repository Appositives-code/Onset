import AppKit
import ImageIO
import SwiftUI

/// The pieces of the window's look: a photo behind everything, clear glass on it, and white for what is chosen.

/// The bright, thin line where glass catches the light.
struct Rim: View {
    let corner: CGFloat; var strength = 1.0
    var body: some View { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.42 * strength), .white.opacity(0.10 * strength), .white.opacity(0.26 * strength)], startPoint: .top, endPoint: .bottom), lineWidth: 0.9).blendMode(.plusLighter).allowsHitTesting(false).accessibilityHidden(true) }
}
private struct OnGlass: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var onGlass: Bool { get { self[OnGlass.self] } set { self[OnGlass.self] = newValue } } }
/// One pane of clear glass. Nothing made of glass goes on top of it.
struct GlassSheet: View {
    let corner: CGFloat; var pool = 0.2
    /// In a window that is glass itself, the panes on it are drawn: glass on glass looks dull and costs twice.
    @Environment(\.onGlass) private var onGlass
    var body: some View {
        let s = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            if onGlass { s.fill(.white.opacity(0.1)) } else if Lens.ready, !Island.solid { Lens(round: corner, kind: 19); Haze(round: corner, radius: 5) } else { s.fill(Color(white: 0.16).opacity(Island.solid ? 1 : 0.7)) }
            s.fill(.black.opacity(pool)); s.fill(LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom)).blendMode(.plusLighter); Rim(corner: corner)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
/// A round button of glass.
struct GlassRound: View {
    let symbol: String, name: String; var on = false, badge: String? = nil; let go: () -> Void
    var body: some View {
        Button(action: go) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(on ? .black : .white).frame(width: 44, height: 44)
                .background { if on { Circle().fill(.white) } else { GlassSheet(corner: 22) } }
                .overlay(alignment: .topTrailing) { if let b = badge { Text(b).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.paper).frame(minWidth: 16, minHeight: 16).background(Theme.flare, in: Capsule()).offset(x: 3, y: -3) } }.contentShape(Circle())
        }.buttonStyle(Press()).help(name).accessibilityLabel(name).accessibilityValue(badge.map { "\($0) to look at" } ?? "").accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// A large square to switch something on: a round symbol, a bold name and a quiet line. White and black once it is on.
struct GlassTile: View {
    let symbol: String, title: String, note: String, on: Bool, go: () -> Void
    var body: some View {
        Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { go() } } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(on ? Color.black : .primary.opacity(0.85)).frame(width: 48, height: 48).background(on ? Color.white : .primary.opacity(0.17), in: Circle()).padding(.bottom, 6)
                Text(title).font(.system(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                if !note.isEmpty { Text(note).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8) }
            }.padding(.horizontal, 8).frame(maxWidth: .infinity).frame(height: 136).card(34)
        }.buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(on ? "On" : "Off").accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}
/// A choice as a capsule: white when chosen, dark glass when not.
struct PageChip: View {
    let title: String, symbol: String?; var badge: String? = nil; let on: Bool, go: () -> Void
    var body: some View {
        Button(action: go) {
            HStack(spacing: 7) { if let s = symbol { Image(systemName: s).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(on ? .black : .primary.opacity(0.9)) }; Text(title); if let b = badge { Text(b).monospacedDigit().opacity(0.55) } }.font(.system(size: 12.5, weight: .semibold)).lineLimit(1).foregroundStyle(on ? Color.black : .primary.opacity(0.9))
                .padding(.horizontal, 14).frame(height: 32).background { if on { Capsule().fill(.white) } else { Capsule().fill(Color.black.opacity(0.26)).overlay { Rim(corner: 16, strength: 0.6) } } }.contentShape(Capsule())
        }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// A slider as one white bar.
struct WhiteBar: View {
    let name: String; @Binding var v: Double; let r: ClosedRange<Double>
    @Environment(\.colorScheme) private var scheme
    @State private var held = false
    var body: some View {
        GeometryReader { g in
            let k = min(1, max(0, (v - r.lowerBound) / (r.upperBound - r.lowerBound))), tall: CGFloat = held ? 11 : 9
            ZStack(alignment: .leading) { Capsule().fill(.primary.opacity(0.2)); Rectangle().fill(scheme == .dark ? Color.white : Theme.accentDeep).frame(width: max(5, g.size.width * k)) }.clipShape(Capsule()).frame(height: tall).frame(maxHeight: .infinity).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { d in held = true; v = r.lowerBound + Double(min(1, max(0, d.location.x / max(1, g.size.width)))) * (r.upperBound - r.lowerBound) }.onEnded { _ in held = false }).animation(.easeOut(duration: 0.12), value: held)
        }.frame(height: 22).focusable().onMoveCommand { d in if d == .left { step(-1) } else if d == .right { step(1) } }
            .accessibilityElement().accessibilityLabel(name).accessibilityValue("\(Int(((v - r.lowerBound) / (r.upperBound - r.lowerBound) * 100).rounded())) percent").accessibilityAdjustableAction { $0 == .increment ? step(1) : step(-1) }
    }
    private func step(_ s: Double) { v = min(r.upperBound, max(r.lowerBound, v + s * (r.upperBound - r.lowerBound) / 20)) }
}

/// The mountain behind the window. Sharp on the first page, soft behind the others, and its peak on its own so the clock can stand behind it.
final class Vista: ObservableObject {
    static let shared = Vista()
    struct Set3 { let sharp: CGImage, front: CGImage, soft: CGImage }
    @Published private(set) var set: Set3?
    private var busy = false
    /// The photo's height for a width of one, and where its highest peak is.
    static let tall = 1333.0 / 2000, peak = CGPoint(x: 0.5375, y: 0.373)
    func load() { guard set == nil, !busy else { return }; busy = true; DispatchQueue.global(qos: .userInitiated).async { let s = Self.make(); DispatchQueue.main.async { self.set = s; self.busy = false } } }
    /// The pictures take some memory, so they go with the window.
    func drop() { set = nil }
    static func make() -> Set3? {
        func read(_ n: String, _ e: String) -> CGImage? { guard let u = Bundle.main.url(forResource: n, withExtension: e), let s = CGImageSourceCreateWithURL(u as CFURL, nil) else { return nil }; return CGImageSourceCreateImageAtIndex(s, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) }
        // The mask is white where the mountain is, so the peak is the same photo without its sky.
        guard let p = read("Peak", "jpg"), let m = read("PeakFront", "png"), let s = read("PeakSoft", "jpg"), let f = p.masking(m) else { return nil }
        return Set3(sharp: p, front: f, soft: s)
    }
}
/// Behind every page but the first: the mountain out of focus, darker towards the bottom.
struct VistaView: View {
    @ObservedObject var v = Vista.shared
    var body: some View {
        GeometryReader { g in ZStack {
            Color(white: 0.12)
            if let p = v.set?.soft { Image(decorative: p, scale: 1).resizable().interpolation(.high).scaledToFill().frame(width: g.size.width, height: g.size.height).clipped() }
            LinearGradient(stops: [.init(color: .black.opacity(0.46), location: 0), .init(color: .black.opacity(0.46), location: 0.4), .init(color: .black.opacity(0.62), location: 1)], startPoint: .top, endPoint: .bottom)
        } }.clipped().allowsHitTesting(false).accessibilityHidden(true).onAppear { v.load() }
    }
}
/// The mountain in a card, with the peak in view.
struct PeakPhoto: View {
    @ObservedObject var v = Vista.shared
    var body: some View {
        GeometryReader { g in
            let w = max(g.size.width, g.size.height / Vista.tall), h = w * Vista.tall
            ZStack(alignment: .topLeading) { Color(red: 0.36, green: 0.62, blue: 0.66); if let p = v.set?.sharp { Image(decorative: p, scale: 1).resizable().interpolation(.high).frame(width: w, height: h).offset(x: (g.size.width - w) / 2, y: (g.size.height - h) * 0.52) }; LinearGradient(stops: [.init(color: .black.opacity(0.1), location: 0), .init(color: .clear, location: 0.4), .init(color: .black.opacity(0.78), location: 1)], startPoint: .top, endPoint: .bottom) }.frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }.clipped().accessibilityHidden(true).onAppear { v.load() }
    }
}
/// The mountain across the whole window, with the time standing behind the peak.
struct PeakClock: View {
    @ObservedObject var v = Vista.shared
    let w: CGFloat, floor: Color
    var body: some View {
        let h = w * Vista.tall
        ZStack(alignment: .top) {
            Color(red: 0.36, green: 0.62, blue: 0.66)
            if let p = v.set?.sharp { Image(decorative: p, scale: 1).resizable().interpolation(.high).frame(width: w, height: h) }
            LinearGradient(colors: [.black.opacity(0.34), .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: h * 0.42)
            TimelineView(.everyMinute) { t in
                VStack(spacing: -w * 0.035) {
                    Text(t.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).font(.system(size: max(15, w * 0.018), weight: .semibold)).opacity(0.92)
                    Text(Self.time(t.date)).font(.system(size: w * 0.27, weight: .bold).width(.compressed)).monospacedDigit().lineLimit(1).fixedSize()
                }.foregroundStyle(.white).shadow(color: .black.opacity(0.16), radius: 8, y: 2).accessibilityElement(children: .combine)
            }.padding(.top, max(66, h * 0.115))
            if let p = v.set?.front { Image(decorative: p, scale: 1).resizable().interpolation(.high).frame(width: w, height: h).allowsHitTesting(false) }
            LinearGradient(stops: [.init(color: floor.opacity(0), location: 0.52), .init(color: floor.opacity(0.72), location: 0.76), .init(color: floor, location: 0.97)], startPoint: .top, endPoint: .bottom)
        }.frame(width: w, height: h).clipped().onAppear { v.load() }
    }
    /// Without AM and PM, the way a Lock Screen shows it.
    static func time(_ d: Date) -> String { let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("jmm"); f.dateFormat = f.dateFormat.replacingOccurrences(of: "a", with: "").trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\u{202f}\u{a0}"))); return f.string(from: d) }
}
