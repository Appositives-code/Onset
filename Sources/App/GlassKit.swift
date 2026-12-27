import Accelerate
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
/// Clear Liquid Glass for a small piece that floats by itself: what is behind it shows through and bends around the rim. Only the middle is a little darker, so words can be read.
struct LiquidPane: View {
    let corner: CGFloat; var pool = 0.34
    var body: some View {
        let s = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            s.fill(.black.opacity(0.26)).blur(radius: 9).offset(y: 5).mask { Rectangle().padding(-30).overlay { s.blendMode(.destinationOut) }.compositingGroup() }
            if Lens.ready, !Island.solid { Lens(round: corner, kind: 11); Haze(round: corner, radius: 2.6) } else { s.fill(.ultraThinMaterial) }
            if Island.solid { s.fill(Color(white: 0.14)) } else { s.fill(.black.opacity(pool)).padding(6).blur(radius: 6).clipShape(s) }
            s.fill(LinearGradient(colors: [.white.opacity(0.16), .clear], startPoint: .top, endPoint: .center)).blendMode(.plusLighter); Rim(corner: corner, strength: 1.3)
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

/// Your wallpaper behind the window. Sharp on the first page, soft behind the others, and what stands out in it on its own so the clock can stand behind it.
final class Vista: ObservableObject {
    static let shared = Vista()
    struct Set3 { let sharp: CGImage, front: CGImage?, soft: CGImage, small: CGImage, wide: CGImage, light: Double; var spot: Spot?, over = CGRect.zero }
    /// Where the time stands, from 0 to 1 across and down, and how large it is for a width of one.
    struct Spot { let x: Double, y: Double, size: Double }
    @Published private(set) var set: Set3?
    private var busy = false, again = false, known = ""
    /// The first page's height for a width of one.
    static let tall = 1333.0 / 2000
    func load() { if set == nil { renew() } }
    /// Reads the wallpaper once more. Nothing looks at it in between.
    func renew() {
        guard !busy else { again = true; return }; guard let p = Wallpaper.place() else { return }; let m = WallWords.mask(), now = Wallpaper.mark(p) + (m == nil ? "" : " front"); guard set == nil || now != known else { return }; busy = true; known = now
        DispatchQueue.global(qos: .userInitiated).async { let s = autoreleasepool { Wallpaper.read(p, most: 2000).flatMap { Self.make($0, m) } }; DispatchQueue.main.async { if let s { self.set = s; if !MainWindow.shared.visible, !KeyTap.quiet { self.rest() } }; self.busy = false; if self.again { self.again = false; self.renew() } } }
    }
    /// Another wallpaper, or another desktop. Only worth a look while the pictures are in use.
    func changed() { if set != nil { renew() } }
    func pose(_ s: Set3?) { set = s }
    /// Each text style as it would stand in your own wallpaper, once for both rows of cards. Drawn one after another beside the page, so opening it never waits.
    @Published private(set) var cards: [String: CGImage] = [:]
    private var dealt = ""
    func deal() {
        guard set != nil, dealt != known else { return }; dealt = known; let mine = known, s = CGSize(width: 1787, height: 1117), z = StyleRow.size, m = WallWords.mask(), g = WallWords.shared.ground, k = z.width / s.width * 2
        DispatchQueue.global(qos: .userInitiated).async {
            var l: [String: CGImage] = [:]
            for d in WallText.styles { autoreleasepool {
                var t = WallText().styled(d.id); t.depth = m != nil; if m == nil { t.x = 0.5; t.y = 0.5; t.size = min(330, t.size * 1.9) }
                guard let p = WordsArt.draw(t, s, scale: k, mask: m, ground: g), let c = CGContext(data: nil, width: Int(z.width * 2), height: Int(z.height * 2), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                c.draw(p.image, in: CGRect(x: p.frame.minX * k, y: p.frame.minY * k, width: p.frame.width * k, height: p.frame.height * k)); l[d.id] = c.makeImage()
            } }
            DispatchQueue.main.async { if self.dealt == mine { self.cards = l } }
        }
    }
    /// A closed window keeps only a small copy, which stands in for a blink when it opens again.
    func rest() { guard let s = set else { return }; known = ""; dealt = ""; cards = [:]; set = Set3(sharp: s.small, front: nil, soft: s.soft, small: s.small, wide: s.small, light: s.light) }
    /// The pictures take some memory, so they go with the window.
    func drop() { set = nil; cards = [:]; dealt = "" }
    /// Out of focus, worked out by the processor in a moment. The graphics chip would load tens of megabytes for one small picture.
    static func blurred(_ i: CGImage) -> CGImage? {
        guard let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue), let o = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); var a = vImage_Buffer(data: c.data, height: vImagePixelCount(i.height), width: vImagePixelCount(i.width), rowBytes: c.bytesPerRow), b = vImage_Buffer(data: o.data, height: a.height, width: a.width, rowBytes: o.bytesPerRow)
        for _ in 0..<2 { vImageTentConvolve_ARGB8888(&a, &b, nil, 0, 0, 49, 49, nil, vImage_Flags(kvImageEdgeExtend)); swap(&a, &b) }
        return c.makeImage()
    }
    static func make(_ i: CGImage, _ mask: CGImage?) -> Set3? {
        // Never larger than what was read: more points would only cost memory.
        let w = min(2000, Int(min(Double(i.width), Double(i.height) / tall))), h = Int(Double(w) * tall); guard let p = Wallpaper.cut(i, w, h), let s = Wallpaper.cut(i, 480, 320), let all = Wallpaper.cut(i, 1080, 1080 * i.height / i.width) else { return nil }
        let blur = Self.blurred(s) ?? s
        let l = Wallpaper.points(i), light = Double(l.reduce(0) { $0 + Int($1) }) / Double(l.count) / 255
        let m = mask.flatMap { Wallpaper.cut($0, w / 2, h / 2, gray: true) }, at = m.flatMap(spot)
        // Only the piece around the clock is kept a second time, never the whole picture.
        var front: CGImage?, over = CGRect.zero
        if let at, let m { let r = CGRect(x: at.x - at.size * 1.5, y: at.y - at.size * 1.5, width: at.size * 3, height: at.size * 3).intersection(CGRect(x: 0, y: 0, width: 1, height: 1)); func px(_ i: CGImage) -> CGRect { CGRect(x: r.minX * Double(i.width), y: r.minY * Double(i.height), width: r.width * Double(i.width), height: r.height * Double(i.height)).integral }
            let a = px(m), k = CGFloat(w) / CGFloat(m.width), b = CGRect(x: a.minX * k, y: a.minY * k, width: a.width * k, height: a.height * k)
            if let x = p.cropping(to: b), let y = m.cropping(to: a), let y = Wallpaper.cut(y, y.width, y.height, gray: true), let z = x.masking(y), let c = CGContext(data: nil, width: x.width, height: x.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) { c.draw(z, in: CGRect(x: 0, y: 0, width: x.width, height: x.height))
                // The same shade as at the top of the picture, so no edge shows.
                let top = Double(b.minY) + Double(x.height); if let g = CGGradient(colorsSpace: nil, colors: [CGColor(gray: 0, alpha: 0.34), CGColor(gray: 0, alpha: 0)] as CFArray, locations: [0, 1]) { c.setBlendMode(.sourceAtop); c.drawLinearGradient(g, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: top - Double(h) * 0.42), options: []) }
                front = c.makeImage(); over = CGRect(x: a.minX / Double(m.width), y: a.minY / Double(m.height), width: a.width / Double(m.width), height: a.height / Double(m.height)) } }
        return Set3(sharp: p, front: front, soft: blur, small: s, wide: all, light: light, spot: front == nil ? nil : at, over: over)
    }
    /// Behind or beside whoever is in the picture, and never over a face. Found the same way as the words on the desktop.
    static func spot(_ m: CGImage) -> Spot? {
        let s = CGSize(width: 1787, height: 1787 * tall); var t = WallText().styled("Tall"); t.big = .time; t.small = .none; t.size = 320; t.x = 0.5; t.y = 0.34; t.depth = true
        let n = WordsArt.placed(t, s, m, now: Date()); return n.x == t.x && n.y == t.y && n.size == t.size ? nil : Spot(x: n.x, y: n.y, size: n.size / s.width)
    }
}
/// Behind every page but the first: your wallpaper out of focus, darker towards the bottom, and darker still when it is bright.
struct VistaView: View {
    @ObservedObject var v = Vista.shared
    var body: some View {
        let d = 0.42 + 0.24 * (v.set?.light ?? 0.3); return GeometryReader { g in ZStack {
            Color(white: 0.12)
            if let p = v.set?.soft { Image(decorative: p, scale: 1).resizable().interpolation(.high).scaledToFill().frame(width: g.size.width, height: g.size.height).clipped() }
            LinearGradient(stops: [.init(color: .black.opacity(d), location: 0), .init(color: .black.opacity(d), location: 0.4), .init(color: .black.opacity(min(0.8, d + 0.16)), location: 1)], startPoint: .top, endPoint: .bottom)
        } }.clipped().allowsHitTesting(false).accessibilityHidden(true).onAppear { v.load() }
    }
}
/// Your wallpaper in a card.
struct PeakPhoto: View {
    @ObservedObject var v = Vista.shared
    var body: some View {
        GeometryReader { g in
            let w = max(g.size.width, g.size.height / Vista.tall), h = w * Vista.tall
            ZStack(alignment: .topLeading) { Color(white: 0.16); if let p = v.set?.sharp { Image(decorative: p, scale: 1).resizable().interpolation(.high).frame(width: w, height: h).offset(x: (g.size.width - w) / 2, y: (g.size.height - h) * 0.52) }; LinearGradient(stops: [.init(color: .black.opacity(0.1), location: 0), .init(color: .clear, location: 0.4), .init(color: .black.opacity(0.78), location: 1)], startPoint: .top, endPoint: .bottom) }.frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }.clipped().accessibilityHidden(true).onAppear { v.load() }
    }
}
/// Your wallpaper across the whole window, with the time standing behind whatever stands out in it.
struct PeakClock: View {
    @ObservedObject var v = Vista.shared
    let w: CGFloat, floor: Color
    var body: some View {
        let h = w * Vista.tall
        ZStack(alignment: .top) {
            Color(white: 0.16)
            if let p = v.set?.sharp { Image(decorative: p, scale: 1).resizable().interpolation(.high).frame(width: w, height: h) }
            LinearGradient(colors: [.black.opacity(0.34), .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: h * 0.42)
            TimelineView(.everyMinute) { t in
                let at = v.set?.spot, clock = VStack(spacing: -w * 0.035) {
                    Text(Self.day(t.date)).font(.system(size: max(15, w * 0.018), weight: .semibold)).opacity(at == nil ? 0.92 : 0)
                    Text(Self.time(t.date)).font(.system(size: w * (at?.size ?? 0.27), weight: .bold).width(.compressed)).monospacedDigit().lineLimit(1).fixedSize()
                }.foregroundStyle(.white).shadow(color: .black.opacity(0.16), radius: 8, y: 2).accessibilityElement(children: .combine)
                if let at { clock.position(x: w * at.x, y: h * at.y) } else { clock.padding(.top, max(66, h * 0.115)) }
            }
            if let v = v.set, let p = v.front { Image(decorative: p, scale: 1).resizable().interpolation(.high).frame(width: w * v.over.width, height: h * v.over.height).position(x: w * v.over.midX, y: h * v.over.midY).allowsHitTesting(false)
                // The date is small, so nothing stands in front of it.
                if let at = v.spot { TimelineView(.everyMinute) { t in VStack(spacing: -w * 0.035) { Text(Self.day(t.date)).font(.system(size: max(15, w * 0.018), weight: .semibold)).foregroundStyle(.white.opacity(0.92)).shadow(color: .black.opacity(0.3), radius: 4, y: 1); Text(Self.time(t.date)).font(.system(size: w * at.size, weight: .bold).width(.compressed)).monospacedDigit().lineLimit(1).fixedSize().hidden() }.position(x: w * at.x, y: h * at.y) }.accessibilityHidden(true) } }
            LinearGradient(stops: [.init(color: floor.opacity(0), location: 0.52), .init(color: floor.opacity(0.72), location: 0.76), .init(color: floor, location: 0.97)], startPoint: .top, endPoint: .bottom)
        }.frame(width: w, height: h).clipped().onAppear { v.load() }
    }
    static func day(_ d: Date) -> String { d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
    /// Without AM and PM, the way a Lock Screen shows it.
    static func time(_ d: Date) -> String { let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("jmm"); f.dateFormat = f.dateFormat.replacingOccurrences(of: "a", with: "").trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\u{202f}\u{a0}"))); return f.string(from: d) }
}
