import AppKit
import SwiftUI

/// Every size of the island, in points and in one place. The size slider in Settings scales them.
enum Island {
    /// The camera notch of a MacBook, in millimeters. Every model has the same one, so a Mac without a camera there gets a notch that is just as large to the eye.
    static let real = CGSize(width: 37, height: 6.4)
    /// At rest when it floats below the edge instead, which is a choice in Settings.
    static let rest = CGSize(width: 99, height: 25)
    /// Space between the top of the screen and the island.
    static let gap: CGFloat = 3
    /// Open: one width, and a height that fits what is inside.
    static let wide: CGFloat = 345, low: CGFloat = 150, tall: CGFloat = 311
    /// Space around the contents and the corner that goes with it. What sits inside is rounded by the difference, so the corners nest.
    static let pad: CGFloat = 16, corner: CGFloat = 36, inner: CGFloat = corner - pad
    /// The row of page icons along the bottom of the open island, the space over it, and the space above and below everything.
    static let strip: CGFloat = 24, stripGap: CGFloat = 8, head: CGFloat = 14, foot: CGFloat = 10
    /// The most a page can take, with the row under it.
    static let full: CGFloat = tall - head - foot - strip - stripGap
    /// How close two pieces of glass come before they run together.
    static let merge: CGFloat = 16
    /// How far the size slider goes.
    static let scales = 0.85...1.4

    static var scale: CGFloat { CGFloat(min(scales.upperBound, max(scales.lowerBound, Prefs.shared.look.scale))) }
    /// A notch for a display that has none: life-size, however large the display is and however its resolution is set, and always a little shorter than the menu bar, like the real one.
    static func notch(points: CGSize, millimeters mm: CGSize, bar: CGFloat, scale: CGFloat = 1) -> CGSize {
        // Projectors and some televisions don't say how large they are, or say nonsense.
        let each = mm.width > 100 ? points.width / mm.width : 0, per = each > 1.5 && each < 9 ? each : 5, tall = bar > 18 ? min(bar, 40) * 0.87 : 26
        return CGSize(width: min(240, max(140, real.width * per * scale)).rounded(), height: min(tall, max(20, real.height * per * scale)).rounded())
    }
    /// Where the island goes on a display, and how large it is there. `camera` means there is a real notch to go around.
    static func place(_ s: NSScreen?) -> (size: CGSize, camera: Bool, hangs: Bool) {
        if let s, s.safeAreaInsets.top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea, s.frame.width - l.width - r.width > 40 {
            return (CGSize(width: s.frame.width - l.width - r.width, height: s.safeAreaInsets.top), true, true) // exactly the notch, so at rest there is nothing extra to see
        }
        guard let s, !Prefs.shared.look.floats else { return (restSize, false, false) }
        let mm = (s.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID).map(CGDisplayScreenSize) ?? .zero
        return (notch(points: s.frame.size, millimeters: mm, bar: s.frame.maxY - s.visibleFrame.maxY, scale: scale), false, true)
    }
    static var restSize: CGSize { CGSize(width: (rest.width * scale).rounded(), height: (rest.height * scale).rounded()) }
    /// Smaller settings shrink the resting island only, because the pages need their room.
    static var openWidth: CGFloat { (wide * max(1, scale)).rounded() }
    /// How tall the island gets for contents of this height, with or without the row of pages.
    static func open(_ content: CGFloat, bar: Bool = true) -> CGFloat { min(max(tall, tall * scale), max(low, content + (bar ? head + foot + strip + stripGap : pad * 2))) }

    /// How much room each page wants for its contents.
    static func page(_ t: NotchModel.Tab) -> CGFloat {
        switch t {
        case .now: return Media.shared.track == nil || Lyrics.shared.lines.isEmpty && !UpNext.shared.open ? 114 : 208
        case .calendar: return CalendarStore.shared.authorized ? full : 122
        case .inbox: return KeyTap.trusted && !(Inbox.shared.notes.isEmpty && Inbox.shared.badges.isEmpty) ? 240 : 122
        case .shelf: return !Prefs.shared.clipboardOn ? 204 : Clipboard.shared.clips.isEmpty ? 160 : full
        case .convert: return ConvertDesk.shared.files.isEmpty && Jobs.shared.list.isEmpty ? 162 : full
        case .timer: return Stopwatch.shared.active && !Stopwatch.shared.laps.isEmpty ? 206 : 122
        case .activity: return 196
        case .power: return (Battery.shared.devices.isEmpty ? 158 : 186) + (EarModes.shared.name == nil ? 0 : 38)
        case .tools: return 188
        case .agents: return min(full, max(118, CGFloat(Agents.shared.bots.count) * 53 + 20))
        case .notes: return full
        case .mixer: return Mixer.shared.quiet ? 118 : min(full, CGFloat(Mixer.shared.apps.count + 1) * 42 + 40 + (EarModes.shared.name == nil ? 0 : 38))
        case .camera: return (wide - pad * 2) * 9 / 16
        case .weather: return Weather.shared.report == nil ? 118 : Weather.shared.detail ? 178 : 158
        }
    }
    /// The width of a few words, so the island can grow by exactly as much as it needs.
    static func width(_ s: String, _ size: CGFloat = 12, _ w: NSFont.Weight = .medium) -> CGFloat {
        s.isEmpty ? 0 : ceil((s as NSString).size(withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: w)]).width) + 1
    }
    /// The Mac's own switch for people who want solid surfaces.
    static var solid: Bool { KeyTap.quiet && ProcessInfo.processInfo.environment["ONSET_SOLID"] != nil || NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }
    static var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

/// What the open island is made of.
enum IslandStyle: String, Codable, CaseIterable, Identifiable {
    case glass, light, dark, custom
    var id: String { rawValue }
    var title: String { ["glass": "Glass", "light": "Light", "dark": "Dark", "custom": "Your own"][rawValue]! }
    /// The three to choose from on the first launch.
    static let plain: [IslandStyle] = [.glass, .light, .dark]
}
extension NotchLook {
    /// The surface that goes with the chosen style.
    var face: Skin {
        switch style {
        case .glass: return Skin(.clear, .black, .black, tint: 0)
        case .light: return Skin(.clear, .white, .white, tint: 0, light: true)
        case .dark: return Skin(.solid)
        case .custom: return skin
        }
    }
    /// Whether the island is the system's own glass, with nothing painted over it but a veil.
    var liquid: Bool { (style == .glass || style == .light) && !Island.solid }
    /// Darker at the top, clearer toward the bottom. `depth` moves the whole veil.
    var veil: Gradient {
        let d = min(1, max(0, depth)), c: Color = style == .light ? .white : .black
        let stops: [(Double, Double)] = style == .light ? [(0.72, 0), (0.55, 0.5), (0.40, 1)] : [(1, 0), (0.99, 0.30), (0.84, 0.50), (0.58, 0.74), (0.38, 1)]
        return Gradient(stops: stops.map { .init(color: c.opacity(min(1, $0.0 + (d - 0.5) * 0.9 * $0.1)), location: $0.1) })
    }
    /// Laid over the veil when there is something bright behind it, so words stay readable down to the lower edge.
    static let shade = Gradient(stops: [(1, 0), (0.90, 0.50), (0.62, 0.74), (0.58, 1)].map { .init(color: .black.opacity($0.0), location: $0.1) })
}

/// A rounded shape that floats below the edge, or one that hangs from it and flares out where it meets a real notch.
struct IslandShape: Shape {
    var round: CGFloat, flare: CGFloat = 0, hangs = false
    var animatableData: AnimatablePair<CGFloat, CGFloat> { get { .init(round, flare) } set { round = newValue.first; flare = newValue.second } }
    func path(in r: CGRect) -> Path {
        guard r.width > 0, r.height > 0 else { return Path() }
        if !hangs { return Path(roundedRect: r, cornerRadius: min(round, r.height / 2, r.width / 2), style: .continuous) }
        let f = min(flare, r.height / 2), b = min(round, r.height - f, (r.width - 2 * f) / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        /// A quarter of a circle around the corner between two points, as smooth as the edge of a real notch.
        func bend(_ to: CGPoint, _ c: CGPoint) { let a = p.currentPoint ?? to, k: CGFloat = 0.5523; p.addCurve(to: to, control1: CGPoint(x: a.x + (c.x - a.x) * k, y: a.y + (c.y - a.y) * k), control2: CGPoint(x: to.x + (c.x - to.x) * k, y: to.y + (c.y - to.y) * k)) }
        bend(CGPoint(x: r.minX + f, y: r.minY + f), CGPoint(x: r.minX + f, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + f, y: r.maxY - b))
        bend(CGPoint(x: r.minX + f + b, y: r.maxY), CGPoint(x: r.minX + f, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - f - b, y: r.maxY))
        bend(CGPoint(x: r.maxX - f, y: r.maxY - b), CGPoint(x: r.maxX - f, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - f, y: r.minY + f))
        bend(CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX - f, y: r.minY))
        p.closeSubpath(); return p
    }
}

/// Clear glass that bends what is behind it around the rim, like a thick lens. It is macOS's own glass, but apps are only offered two softer kinds, so this one is asked for by its number.
/// Should a macOS update take it away, `ready` turns false and the island goes back to the public glass.
struct Lens: View, Animatable {
    static let kind = 11
    static let ready: Bool = {
        guard !Effects.plain, #available(macOS 26.0, *) else { return false }
        return NSGlassEffectView.instancesRespond(to: NSSelectorFromString("set_variant:")) && NSGlassEffectView.instancesRespond(to: NSSelectorFromString("_variant"))
    }()
    static var on: Bool { ready && Prefs.shared.look.bend && !Island.solid }
    var round: CGFloat, light = false, kind = Lens.kind
    var animatableData: CGFloat { get { round } set { round = newValue } }
    var body: some View { if #available(macOS 26.0, *) { Pane(round: round, light: light, kind: kind).allowsHitTesting(false).accessibilityHidden(true) } }
    @available(macOS 26.0, *) private struct Pane: NSViewRepresentable {
        let round: CGFloat, light: Bool, kind: Int
        final class Sheet: NSGlassEffectView { override func hitTest(_ p: NSPoint) -> NSView? { nil } }
        func makeNSView(context: Context) -> Sheet { let v = Sheet(); if Lens.ready { v.setValue(kind, forKey: "_variant") } else { v.style = .clear }; return v }
        func updateNSView(_ v: Sheet, context: Context) {
            if v.cornerRadius != round { v.cornerRadius = round }
            let want: NSAppearance.Name = light ? .aqua : .darkAqua; if v.appearance?.name != want { v.appearance = NSAppearance(named: want) }
        }
    }
}
/// The island's body as a lens: a clear rim, and a soft pool in the middle that keeps words readable. `depth` goes from bare glass to a dark or white pane.
struct LensBody: View {
    let depth: Double, shape: IslandShape, light: Bool
    /// How far in from the rim the pool begins.
    static let rim: CGFloat = 11
    var body: some View {
        let d = min(1, max(0, depth)), c: Color = light ? .white : .black, f = shape.hangs ? shape.flare : 0
        ZStack {
            Lens(round: shape.round, light: light).padding(.horizontal, f).padding(.top, shape.hangs ? -40 : 0)
            Rectangle().fill(.ultraThinMaterial).opacity(min(1, d * 0.9))
                .overlay { LinearGradient(colors: [c.opacity(light ? 0.02 + d * 0.46 : 0.03 + d * 0.5), c.opacity(light ? d * 0.34 : d * 0.24)], startPoint: .top, endPoint: .bottom) }
                .mask { Self.pool(shape) }
            // Beside a real camera the glass begins as black as the camera itself.
            if shape.hangs { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.55), .init(color: .black.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom).frame(height: 46).frame(maxHeight: .infinity, alignment: .top) }
        }.environment(\.colorScheme, light ? .light : .dark)
    }
    /// The middle, fading out before the rim.
    static func pool(_ s: IslandShape) -> some View {
        RoundedRectangle(cornerRadius: max(4, s.round - rim), style: .continuous).padding(.horizontal, (s.hangs ? s.flare : 0) + rim).padding(.bottom, rim).padding(.top, s.hangs ? -40 : rim).blur(radius: rim * 0.6)
    }
}
/// The soft shadow a piece of glass throws. Only outside it, so the inside stays clear.
struct LensCast: View {
    let shape: IslandShape
    var body: some View {
        shape.fill(.black.opacity(0.28)).blur(radius: 11).offset(y: 8).mask { Rectangle().padding(-44).overlay { shape.blendMode(.destinationOut) }.compositingGroup() }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
/// Hears from macOS how bright the desktop behind the island is, so words can be white on dark and black on light. It is one number, never a picture, and only while the island is open.
struct LightMeter: NSViewRepresentable {
    let heard: (Double) -> Void
    private static let layer = NSClassFromString("CABackdropLayer") as? CALayer.Type
    static let ready: Bool = Lens.ready && ["tracksLuma", "windowServerAware", "groupName", "scale"].allSatisfy { (n: String) in layer.map { class_getProperty($0, n) != nil } ?? false }
    final class Ear: NSObject, CALayerDelegate {
        var heard: (Double) -> Void = { _ in }
        @objc(backdropLayer:didChangeLuma:) func changed(_ l: CALayer, _ v: Double) { let h = heard; DispatchQueue.main.async { h(v) } }
    }
    final class Eye: NSView {
        let ear = Ear(); private var glass: CALayer?, again: Timer?, turn = 0
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow(); again?.invalidate(); again = nil; glass?.removeFromSuperlayer(); glass = nil
            guard window != nil, LightMeter.ready else { return }; wantsLayer = true; look()
            let r = Timer(timeInterval: 1.2, repeats: true) { [weak self] _ in self?.look() }; r.tolerance = 0.3; RunLoop.main.add(r, forMode: .common); again = r
        }
        /// Only the first answer always comes, and only when it is asked for on screen, so every look uses a fresh layer.
        private func look() {
            guard let t = LightMeter.layer else { return }; let old = glass, l = t.init(); turn += 1
            CATransaction.begin(); CATransaction.setDisableActions(true)
            l.frame = bounds; l.delegate = ear; l.setValue(true, forKey: "windowServerAware"); l.setValue(0.25, forKey: "scale"); l.setValue("onset-light-\(ObjectIdentifier(self).hashValue)-\(turn)", forKey: "groupName")
            layer?.addSublayer(l); l.setValue(true, forKey: "tracksLuma"); glass = l; old?.delegate = nil; old?.removeFromSuperlayer(); CATransaction.commit()
        }
        override func layout() { super.layout(); CATransaction.begin(); CATransaction.setDisableActions(true); glass?.frame = bounds; CATransaction.commit() }
    }
    func makeNSView(context: Context) -> Eye { let v = Eye(); v.ear.heard = heard; return v }
    func updateNSView(_ v: Eye, context: Context) { v.ear.heard = heard }
}

/// The nearest system material on macOS 14 and 15, seen through to the desktop.
private struct Frost: NSViewRepresentable {
    let light: Bool
    func makeNSView(context: Context) -> NSVisualEffectView { let v = NSVisualEffectView(); v.blendingMode = .behindWindow; v.state = .active; return v }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = light ? .popover : .fullScreenUI; v.appearance = NSAppearance(named: .aqua) }
}
/// Keeps pieces of glass in one container, so they merge and split like drops of water.
struct GlassGroup<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        if #available(macOS 26.0, *), !Effects.plain { GlassEffectContainer(spacing: Island.merge) { content } } else { content }
    }
}
extension View {
    /// The system's own glass in a shape, or its nearest material before macOS 26. Off, it costs nothing.
    @ViewBuilder func liquid(_ on: Bool, _ s: Cutout, light: Bool) -> some View {
        // Only as large as the island is right now, because macOS blurs everything under it at every step.
        // The brighter frost takes its color from the desktop, and the veil over it darkens it from the top.
        // Before macOS 26 a material may blend only with its own window, so those versions get the older view, which always blends with the desktop.
        background(alignment: .top) { if on { Group { if #available(macOS 26.0, *), !Effects.plain { s.shape.fill(.ultraThinMaterial).environment(\.colorScheme, .light) } else { Frost(light: light).clipShape(s.shape) } }.frame(width: s.size.width, height: s.size.height) } }
    }
}

/// The public glass, left out entirely under a lens: macOS dulls glass that sits inside other glass, even when the outer one is off.
private struct Pour: ViewModifier {
    let lens: Bool, on: Bool, shape: Cutout, light: Bool
    @ViewBuilder func body(content: Content) -> some View { if lens { content } else { content.liquid(on, shape, light: light) } }
}

/// The island as a hole in a larger sheet, in the middle of its upper edge.
struct Cutout: Shape {
    var size: CGSize, shape: IslandShape
    func path(in r: CGRect) -> Path { shape.path(in: CGRect(x: r.midX - size.width / 2, y: r.minY, width: size.width, height: size.height)) }
}
/// Contents that are only worked out again when the island is given new ones, not at every step of a movement.
struct Still<C: View>: View, Equatable {
    let mark: Int, content: C
    var body: some View { content }
    static func == (a: Self, b: Self) -> Bool { a.mark == b.mark }
}
nonisolated(unsafe) private var stillMarks = 0
/// Counts the steps of a movement, for the smoothness check.
nonisolated(unsafe) var islandSteps = 0
/// How tall the island was at each step, while a check asks for it.
nonisolated(unsafe) var islandTrace: [(Double, CGFloat)]?
/// The island itself: solid black at rest, and glass once it opens. One piece the whole time, so nothing ever fades from one window to another.
/// SwiftUI moves every layer by itself, and they drift apart on the way. So one size and one shape move here, and each layer is drawn from them at every step.
struct IslandBody<C: View, O: View>: View, Animatable {
    let look: NotchLook
    /// The size and shape right now, on the way to where they are going.
    var size: CGSize, shape: IslandShape
    /// Everything lies still on a sheet of this size, each page already as large as it will be, and only the hole over it moves. So nothing slides sideways, and no page is laid out again on the way.
    private static var room: CGSize { CGSize(width: 640, height: 540) }
    /// Whether the words are dark, for the light style and for glass over something bright.
    let light: Bool
    /// How full the pool is, see `LensBody`.
    let depth: Double
    /// How much of the extra shade is on, from 0 to 1.
    let shade: Double
    /// Open, or showing something to read.
    let grown: Bool
    @ViewBuilder var content: C
    private let mark: Int = { stillMarks += 1; return stillMarks }()
    /// Lines along the edge. They are part of the glass, because macOS lifts glass above anything laid over it.
    @ViewBuilder var edge: (IslandShape) -> O
    /// The glass stays until the black has closed over it, then goes, so a resting island costs nothing.
    @State private var glass = false
    @State private var turn = 0
    var animatableData: AnimatablePair<CGSize.AnimatableData, IslandShape.AnimatableData> {
        get { .init(size.animatableData, shape.animatableData) }
        set { size.animatableData = newValue.first; shape.animatableData = newValue.second }
    }
    var body: some View {
        islandSteps += 1; if islandTrace != nil { islandTrace?.append((CACurrentMediaTime(), size.height)) }
        let on = grown || glass, clear = look.liquid, lens = clear && Lens.on, w = max(0, size.width), h = max(0, size.height)
        return ZStack(alignment: .top) {
            if on, lens { LensBody(depth: depth, shape: shape, light: light).frame(width: w, height: h).transition(.identity) }
            else if on { Group {
                if clear {
                    // Plain gradients, cut to shape by the hole around everything. A shape filled with one is painted by the processor at every step, and the movement stutters.
                    LinearGradient(gradient: look.veil, startPoint: .top, endPoint: .bottom)
                    if look.style == .glass, shade > 0 { LinearGradient(gradient: NotchLook.shade, startPoint: .top, endPoint: .bottom).opacity(shade) }
                }
                else { SkinFill(skin: look.style == .light ? Skin(.solid, RGB(hex: 0xf5f5f5), light: true) : look.style == .glass ? Skin(.solid) : look.face).clipShape(shape) }
            }.frame(width: w, height: h).transition(.identity) }
            shape.fill(.black).frame(width: w, height: h).opacity(grown ? 0 : 1).animation(Island.calm ? nil : grown ? .easeOut(duration: 0.34) : .easeIn(duration: 0.18), value: grown)
            Still(mark: mark, content: content).equatable().frame(width: Self.room.width, height: Self.room.height, alignment: .top)
            // It lies over everything, so without this it would take every click.
            edge(shape).frame(width: w, height: h).allowsHitTesting(false)
        }
        .frame(width: Self.room.width, height: Self.room.height, alignment: .top)
        .clipShape(Cutout(size: CGSize(width: w, height: h), shape: shape)).modifier(Pour(lens: lens, on: on && clear, shape: Cutout(size: CGSize(width: w, height: h), shape: shape), light: look.face.pale))
        .background(alignment: .top) { if on, lens, look.shadow { LensCast(shape: shape).frame(width: w, height: h).opacity(grown ? 1 : 0) } }
        .onAppear { glass = grown }
        .onChange(of: grown) { _, g in
            turn += 1; let mine = turn
            if g { glass = true } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { if mine == turn { glass = false } } }
        }
    }
}

/// Onset's own touch: a hairline of early light along the lower edge.
struct DawnLine: View {
    enum Mood: Equatable { case calm, music, charge(Double) }
    let shape: IslandShape, mood: Mood, grown: Bool
    /// Goes up by one for every alert, and the light swells once.
    let alerts: Int
    @State private var swell = 0.0
    var body: some View {
        let warm = mood == .music, a = Prefs.shared.look.accent.color, e = Color(red: 0.68, green: 0.68, blue: 0.68)
        GeometryReader { g in
            let w = g.size.width, full: CGFloat = { if case .charge(let p) = mood { return CGFloat(min(1, max(0.06, p))) }; return 1 }(), edge = min(shape.round, g.size.height / 2)
            // A plain gradient seen through the outline. Stroking with the gradient itself would be painted by hand at every step.
            LinearGradient(stops: [.init(color: a.opacity(0), location: 0.04), .init(color: a, location: 0.3), .init(color: warm ? e : Color.white.opacity(0.9), location: 0.5), .init(color: warm ? e.opacity(0.8) : a, location: 0.7), .init(color: a.opacity(0), location: 0.96)], startPoint: .leading, endPoint: .trailing).mask { shape.stroke(.black, lineWidth: 2 + 2 * swell) }
                .mask(alignment: .bottomLeading) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(width: w * full, height: max(6, edge)).mask { HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, full < 0.99 ? .clear : .black], startPoint: .leading, endPoint: .trailing).frame(width: min(18, w * 0.15)) } } }
                .opacity(min(1, (grown ? (warm ? 0.85 : 0.55) + (full < 1 ? 0.3 : 0) : 0) + 0.5 * swell)) // at rest the island is plain black, like the notch it stands for
        }
        .animation(.easeInOut(duration: 0.8), value: mood).allowsHitTesting(false).accessibilityHidden(true)
        .onChange(of: alerts) { _, _ in
            guard !Island.calm else { return }
            withAnimation(.easeOut(duration: 0.22)) { swell = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { withAnimation(.easeOut(duration: 0.9)) { swell = 0 } }
        }
    }
}

/// The pages, in a row along the bottom of the open island, the most useful first. The chosen one sits in a soft pill that slides between them.
struct PageStrip: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var tools = Tools.shared
    @ObservedObject var inbox = Inbox.shared
    var body: some View {
        let tabs = NotchModel.Tab.shown(prefs.look), roomy = tabs.count <= 11
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { t in
                let on = model.tab == t
                Button { model.pick(t); Haptic.tap() } label: {
                    Image(systemName: t == .inbox && inbox.unseen > 0 ? "bell.badge.fill" : t.symbol).font(.system(size: roomy ? 13 : 11.5, weight: on ? .semibold : .regular)).foregroundStyle(on ? Theme.accent : Theme.ink.opacity(0.72))
                        .frame(maxWidth: .infinity).frame(height: Island.strip).contentShape(Rectangle())
                }.buttonStyle(.plain).help(t.title).accessibilityLabel(t.title).accessibilityAddTraits(on ? .isSelected : []).onHover { model.ready($0 ? t : nil) }
            }
        }
        .background { marker(tabs) { Capsule().fill(Theme.ink.opacity(0.14)) } }
        .frame(height: Island.strip)
    }
    /// One pill that slides to the chosen page.
    @ViewBuilder private func marker<P: View>(_ tabs: [NotchModel.Tab], @ViewBuilder _ pill: () -> P) -> some View {
        if let i = tabs.firstIndex(of: model.tab) {
            let p = pill()
            GeometryReader { g in let w = g.size.width / CGFloat(tabs.count)
                p.frame(width: min(w, 46), height: Island.strip).position(x: w * (CGFloat(i) + 0.5), y: Island.strip / 2).animation(Theme.spring, value: i)
            }.allowsHitTesting(false)
        }
    }
}
