import SwiftUI

/// Bars animated by Core Animation, so they cost the app almost nothing while music plays.
/// The live style follows the sound itself.
final class WaveView: NSView {
    private let bars = (0..<5).map { _ in CALayer() }
    private var running = false, style = WaveStyle.bars, timer: Timer?, tapping = false
    override init(frame: NSRect) {
        super.init(frame: frame); wantsLayer = true
        for (i, b) in bars.enumerated() {
            b.frame = CGRect(x: CGFloat(i) * 4.5, y: 0, width: 2.5, height: 14); b.cornerRadius = 1.25
            b.transform = CATransform3DMakeScale(1, [0.45, 0.8, 1, 0.65, 0.5][i], 1); layer?.addSublayer(b)
        }
    }
    required init?(coder: NSCoder) { nil }
    deinit { timer?.invalidate(); if tapping { DispatchQueue.main.async { SoundTap.shared.want(false) } } }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); animate(running) }
    func set(on: Bool, color: CGColor, style s: WaveStyle) {
        CATransaction.begin(); CATransaction.setDisableActions(true); bars.forEach { $0.backgroundColor = color }; CATransaction.commit()
        if s != style { style = s; running = on; shape(); animate(on) } else if on != running { running = on; animate(on) }
    }
    private func shape() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for (i, b) in bars.enumerated() { b.transform = CATransform3DIdentity; b.frame = style == .dots ? CGRect(x: CGFloat(i) * 4.5, y: 5.5, width: 3, height: 3) : CGRect(x: CGFloat(i) * 4.5, y: 0, width: 2.5, height: 14); b.cornerRadius = b.frame.width / 2; if style != .dots { b.transform = CATransform3DMakeScale(1, [0.45, 0.8, 1, 0.65, 0.5][i], 1) } }
        CATransaction.commit()
    }
    private func animate(_ on: Bool) {
        let go = on && window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && style != .still, live = go && style == .live
        if live != tapping { tapping = live; SoundTap.shared.want(live) }
        timer?.invalidate(); timer = nil
        // Without permission to hear the Mac's sound, the live style moves like the ordinary bars.
        if live && SoundTap.shared.running { bars.forEach { $0.removeAllAnimations() }; let t = Timer(timeInterval: 1.0 / 24, repeats: true) { [weak self] _ in self?.follow() }; RunLoop.main.add(t, forMode: .common); timer = t; return }
        for (i, b) in bars.enumerated() {
            b.removeAllAnimations()
            guard go else { continue }
            let dot = style == .dots, a = CAKeyframeAnimation(keyPath: dot ? "transform.translation.y" : "transform.scale.y"), v: [Double] = dot ? [0, 4, -2, 5, -4, 1] : [0.3, 0.9, 0.5, 1, 0.35, 0.75]
            a.values = (0...6).map { v[($0 + i * 2) % 6] }; a.duration = 1.7 + Double(i) * 0.23; a.repeatCount = .infinity
            a.calculationMode = .cubic; a.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 30, preferred: 20)
            b.add(a, forKey: "wave")
        }
    }
    private func follow() {
        let l = SoundTap.shared.levels; CATransaction.begin(); CATransaction.setAnimationDuration(0.06)
        for (i, b) in bars.enumerated() { b.transform = CATransform3DMakeScale(1, max(0.18, CGFloat(l[i])), 1) }
        CATransaction.commit()
    }
}
struct Wave: NSViewRepresentable {
    let on: Bool, tint: Color; var style = Prefs.shared.look.wave
    func makeNSView(context: Context) -> WaveView { WaveView(frame: NSRect(x: 0, y: 0, width: 21, height: 14)) }
    func updateNSView(_ v: WaveView, context: Context) {
        let n = NSColor(tint); var c = n.cgColor
        NSAppearance(named: context.environment.colorScheme == .light ? .aqua : .darkAqua)?.performAsCurrentDrawingAppearance { c = n.cgColor }
        v.set(on: on, color: c, style: style)
    }
    func sizeThatFits(_ p: ProposedViewSize, nsView: WaveView, context: Context) -> CGSize? { CGSize(width: 21, height: 14) }
}
struct Artwork: View {
    @ObservedObject var m = Media.shared
    let size: CGFloat
    /// Shared by the small cover and the large one, so one turns into the other.
    var space: Namespace.ID?
    /// Which of the two covers says where they are.
    var lead = true
    var body: some View {
        if let s = space, !Effects.plain { picture.matchedGeometryEffect(id: "cover", in: s, isSource: lead).frame(width: size, height: size) } else { picture.frame(width: size, height: size) }
    }
    private var picture: some View {
        GeometryReader { g in let z = g.size.width
            Group {
                if let a = m.art { Image(nsImage: a).resizable().aspectRatio(contentMode: .fill) }
                else if let i = m.appIcon { Image(nsImage: i).resizable().aspectRatio(contentMode: .fit).padding(z * 0.12).background(Theme.faint) }
                else { ZStack { Theme.faint; Image(systemName: "music.note").font(.system(size: max(1, z * 0.42))).foregroundStyle(Theme.dim) } }
            }.frame(width: z, height: z).clipShape(RoundedRectangle(cornerRadius: z * 0.2, style: .continuous))
        }
    }
}
struct Meter: View {
    let value: Double, tint: Color; var height: CGFloat = 5
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.22))
                Capsule().fill(tint).frame(width: max(value > 0 ? height : 0, g.size.width * min(1, max(0, value))))
            }
        }.frame(height: height).accessibilityElement().accessibilityValue("\(Int(value * 100)) percent")
    }
}

/// The notch: plain black at rest, with the cover and moving bars while something plays. A message or headphones that connect get a small card for a moment. Open, it holds the player and the shelf on a tab each, and one button that opens the app, where everything else is. It listens to nothing else, so it costs nothing while other things change.
struct NotchView: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var tour = Tour.shared
    @ObservedObject var media = Media.shared
    @ObservedObject private var lyrics = Lyrics.shared
    @ObservedObject private var next = UpNext.shared
    @ObservedObject private var menus = MenuRoom.shared
    @ObservedObject private var herald = Herald.shared
    @Namespace private var space
    let close: () -> Void
    private var look: NotchLook { prefs.look }
    /// Around a camera, so what is shown goes below it.
    private var real: Bool { model.real }
    /// Touching the edge of the screen, with or without a camera.
    private var hangs: Bool { model.hangs }
    /// A song or a video is playing, so the notch shows its cover at rest.
    private var plays: Bool { prefs.showMedia && media.track != nil && media.playing && (!Activities.shared.locked || prefs.lockScreen) }
    /// How much wider that makes it: on each side of a camera, or in all where there is none. Never over a menu or an icon.
    private var wings: CGFloat { guard plays else { return 0 }; let w = real ? 40 : max(0, RestMusic.least - model.notch.width); return menus.free.map { $0 >= (real ? w : w / 2) + 8 } ?? true ? w : 0 }
    /// What it says right now, while it is closed.
    private var card: Transient? { guide == nil && !model.open ? herald.card : nil }
    private var guide: Tour.Step? { Activities.shared.locked ? nil : tour.step }
    private var size: CGSize {
        // An island at the edge flares out where it meets it, and that comes on top.
        let n = model.notch, lip = model.lip * 2, most = Island.openWidth + (hangs ? Self.flare * 2 : 0)
        if let g = guide {
            if let w = g.small { return CGSize(width: max(n.width + (real ? 60 : 0), w) + lip, height: n.height) }
            return CGSize(width: most, height: model.height(g.height, bar: false))
        }
        if model.open { return CGSize(width: most, height: model.openHeight) }
        if let c = card { return CGSize(width: max(n.width + (real ? 80 : 0), HeraldCard.wide) + lip, height: (real ? n.height : 12) + HeraldCard.tall(c) + 14) }
        if !real, prefs.hideWhenIdle, !model.near, !plays { return CGSize(width: n.width, height: 0) }
        let swell: CGFloat = model.near ? 1 : 0
        return CGSize(width: n.width + wings * (real ? 2 : 1) + lip + swell * 10, height: n.height + swell * (real ? 3 : 2))
    }
    private static let flare: CGFloat = 12
    /// The size with the pull of a swipe.
    private var whole: CGSize { let s = size; return CGSize(width: s.width, height: max(0, s.height + (s.height > 0 ? model.pull : 0))) }
    /// A notch at the edge, or fully round where it floats. Open, the corner that everything inside nests in.
    private var shape: IslandShape {
        if hangs { return IslandShape(round: grown ? 32 : card != nil ? 26 : model.round + max(0, model.pull) * 0.5, flare: grown ? Self.flare : model.lip, hangs: true) }
        return IslandShape(round: grown ? Island.corner : min(Island.corner, size.height / 2 + max(0, model.pull) * 0.4))
    }
    private var edge: Color? {
        let soft: Color = pale && grown ? .black.opacity(0.22) : .white.opacity(0.28)
        switch look.outline { case .off: return nil; case .soft: return soft; case .accent: return Theme.accent; case .artwork: return media.track != nil ? media.tint : soft }
    }
    /// Open. Otherwise the island is small and black.
    private var grown: Bool { if let g = guide { return g.small == nil }; return model.open }
    /// Dark words: always in the light style, and in glass when what lies behind is bright.
    private var pale: Bool { look.style == .glass && Lens.on && listens ? model.bright : look.face.pale }
    /// Whether the island hears how bright the page behind it is.
    private var listens: Bool { look.liquid && LightMeter.ready && (Lens.on || look.style == .glass && look.adapts) }
    /// Darker over something bright. Where macOS can't tell, it is a little darker all the time.
    private var shade: Double { look.style == .glass && look.liquid && !Lens.on && look.adapts ? (LightMeter.ready ? (model.bright ? 1 : 0) : 0.5) : 0 }
    private var scheme: ColorScheme { pale && grown ? .light : .dark }
    var body: some View {
        let s = size, shape = shape, whole = whole
        IslandBody(look: look, size: whole, shape: shape, light: pale, depth: look.depth + (look.style == .light && listens && !model.bright ? 0.5 : 0), shade: shade, grown: grown) {
            ZStack(alignment: .top) {
                if model.open, look.coverGlow, prefs.showMedia, let a = media.art { Glow(art: a, full: look.style == .custom && look.player == .glass).opacity(look.liquid ? 0.4 : 1).frame(width: s.width, height: s.height).mask { if look.liquid, Lens.on { LensBody.pool(shape) } else { Rectangle() } }.transition(.opacity) }
                inside
            }.environment(\.colorScheme, scheme)
        } edge: { shape in if s.height > 0 {
            if grown, look.style == .custom, edge == nil, let r = look.skin.rim { shape.stroke(r, lineWidth: 2.4).mask(alignment: .bottom) { Rectangle().padding(.top, hangs ? 1.5 : 0) } }
            if grown, edge == nil, look.liquid, !Lens.on { LinearGradient(colors: [.white.opacity(0), .white.opacity(pale ? 0.5 : 0.46)], startPoint: UnitPoint(x: 0.5, y: 0.25), endPoint: .bottom).mask { shape.stroke(.black, lineWidth: 1.6) } }
            if let e = edge { shape.stroke(e, lineWidth: CGFloat(look.outlineWidth) * 2).mask(alignment: .bottom) { Rectangle().padding(.top, hangs ? 1.5 : 0) } }
            if look.horizon { DawnLine(shape: shape, mood: plays && look.coverGlow ? .music : .calm, grown: grown, alerts: 0) }
        } }
        .background(alignment: .top) { if listens, grown || model.near { LightMeter { v in model.lit(v) }.frame(width: s.width, height: s.height) } }
        .shadow(color: .black.opacity(grown && look.shadow && !look.liquid ? 0.45 : 0), radius: 14, y: 6)
        .padding(.top, model.top)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark).environment(\.controlActiveState, .key).foregroundStyle(Theme.ink)
        .onDrop(of: [.fileURL], isTargeted: nil) { p in guard !Activities.shared.locked else { return false }; Haptic.tap(); model.pick(.shelf); return Shelf.shared.take(p) }
        .animation(Theme.spring, value: s).steadyIfNeeded()
        .onAppear { model.shape = s }.onChange(of: s) { _, n in model.shape = n }
    }
    @ViewBuilder private var inside: some View {
        let under: CGFloat = real ? model.notch.height : 0, whole = whole, side = Island.pad + (hangs ? Self.flare : 0)
        if let g = guide {
            if g.small == nil { TourView(step: g).id(g.key).transition(Effects.swap).padding(.top, real ? under + 6 : Island.pad).padding(.horizontal, side).padding(.bottom, Island.pad).frame(width: whole.width, height: whole.height, alignment: .top) }
            else { TourHint(step: g).id(g.key).frame(height: model.notch.height).frame(width: whole.width, height: whole.height, alignment: .top).transition(Effects.swap) }
        }
        else if model.open || model.warm {
            let on = model.open
            OpenPanel(model: model, space: space, lead: on, close: close).padding(.top, real ? under + 6 : Island.head).padding(.horizontal, side).padding(.bottom, Island.foot).frame(width: Island.openWidth + (hangs ? Self.flare * 2 : 0), height: model.openHeight, alignment: .top)
                .opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.94, anchor: .top).allowsHitTesting(on).accessibilityHidden(!on)
        }
        if let c = card {
            HeraldCard(t: c).padding(.top, real ? under + 2 : 13).padding(.horizontal, (real ? 16 : 20) + model.lip).frame(width: whole.width, height: whole.height, alignment: .top).environment(\.colorScheme, .dark).transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
        } else if guide == nil, !model.open, plays, !real || wings > 0 {
            RestMusic(model: model, space: space, style: look.wave).frame(height: model.notch.height).padding(.horizontal, model.lip + (real ? 8 : 0)).frame(width: whole.width, height: whole.height, alignment: .top).environment(\.colorScheme, .dark).transition(.opacity)
        }
    }
}
/// What is playing, in the resting notch: the cover on the left, moving bars on the right. The words being sung go between them where there is room, which is never beside a camera.
struct RestMusic: View {
    let model: NotchModel, space: Namespace.ID, style: WaveStyle
    @ObservedObject private var m = Media.shared
    @ObservedObject private var l = Lyrics.shared
    /// The narrowest it can be.
    static let least: CGFloat = 115
    var body: some View {
        let n = model.notch, real = model.real, z = real ? min(20, n.height - 6) : n.height - 8, room = n.width - n.height - 57
        HStack(spacing: 8) {
            Artwork(size: z, space: space, lead: !model.open).clipShape(RoundedRectangle(cornerRadius: model.hangs ? 0 : z / 2, style: .continuous))
            if !real, !Activities.shared.locked, l.line != nil, room > 40 { SungBit(room: room).frame(maxWidth: .infinity) } else { Spacer(minLength: 0) }
            Wave(on: m.playing, tint: m.shade, style: style).padding(.trailing, model.hangs ? 0 : 6)
        }.font(.system(size: 12, weight: .medium)).padding(.horizontal, real ? 6 : model.hangs ? 10 : 4).accessibilityElement(children: .ignore).accessibilityLabel("Playing \(m.track?.title ?? "")")
    }
}
/// A connected device and how full it is, small enough for the resting island.
struct GadgetTag: View {
    let g: Gadget; var name = false
    var body: some View {
        HStack(spacing: 5) { Image(systemName: g.symbol).frame(width: 15); if name { Text(g.name).lineLimit(1).truncationMode(.tail) }; Text("\(g.percent)%").foregroundStyle(g.percent <= 20 ? Theme.flare : name ? Theme.dim : Theme.ink) }
            .monospacedDigit().accessibilityElement(children: .ignore).accessibilityLabel("\(g.name) battery \(g.percent) percent")
    }
}
struct MessageCard: View {
    let n: Note, preview: Bool
    var body: some View {
        HStack(spacing: 11) {
            AppIcon(bundle: n.bundle, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                HStack { Text(preview ? n.title : n.app).font(.system(size: 13, weight: .semibold)).lineLimit(1); Spacer(); if preview, n.title != n.app { Text(n.app).font(.system(size: 10.5)).foregroundStyle(Theme.dim).lineLimit(1) } }
                Text(preview ? n.body : "New notification").font(.system(size: 12)).foregroundStyle(Theme.dim).lineLimit(1)
            }
        }.frame(height: 42).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }
}
struct AppIcon: View {
    let bundle: String?; var path: String? = nil; let size: CGFloat
    var body: some View {
        if let p = path ?? bundle.flatMap({ NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)?.path }) { Image(nsImage: NSWorkspace.shared.icon(forFile: p)).resizable().frame(width: size, height: size) }
        else { Image(systemName: "bell.fill").font(.system(size: size * 0.45)).frame(width: size, height: size).background(Theme.faint, in: RoundedRectangle(cornerRadius: size * 0.22)) }
    }
}

/// An alert in one line: what it is on the left, the detail on the right. It knows its own width, so the island grows by exactly that.
struct Brief {
    var symbol = "", words = "", value = "", after = ""
    var tint = Color.white, tone = Color.white.opacity(0.62)
    var bar: Double?, ring: Int?, ear: EarKind?, faded = false
    var lead: CGFloat { (ear != nil ? 30 : symbol.isEmpty ? 0 : 18) + (words.isEmpty ? 0 : 5 + min(180, Island.width(words))) }
    var trail: CGFloat { (bar != nil ? 78 : 0) + (ring != nil ? 20 : 0) + (value.isEmpty ? 0 : max(bar != nil ? 24 : 0, Island.width(value)) + (bar != nil || ring != nil ? 7 : 0)) + (after.isEmpty ? 0 : 23) }
    /// How far to reach on each side of a camera, and the full width of a floating island.
    var wing: CGFloat { min(128, max(34, max(lead, trail) + 14)) }
    var floating: CGFloat { lead + trail + (trail > 0 ? 12 : 0) + 24 }
}
extension Transient {
    func brief(_ look: NotchLook, real: Bool) -> Brief {
        switch self {
        case .level(let l, let v, let m):
            var b = Brief(), words = ""
            switch l {
            case .volume: b.symbol = m ? "speaker.slash.fill" : v < 0.34 ? "speaker.wave.1.fill" : v < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"; words = m ? "Muted" : "Volume"
            case .brightness: b.symbol = v < 0.5 ? "sun.min.fill" : "sun.max.fill"; words = "Display"
            case .keyboard: b.symbol = "light.max"; words = "Keys"
            }
            let n = "\(Int((v * 100).rounded()))"
            switch look.hud { case .sides: b.words = real ? words : ""; b.bar = m ? 0 : v; b.value = look.hudNumber ? n : ""; case .icon: b.value = n; case .bar: b.value = real || !look.hudNumber ? "" : n; case .slim: break }
            b.tone = .white; return b
        case .power(let c, let p): return Brief(symbol: c ? "bolt.fill" : "powerplug", words: c ? "Charging" : "Unplugged", value: "\(p)%", tint: c ? Theme.accent : .white, tone: c ? Theme.accent : .white)
        case .lowBattery(let p): return Brief(symbol: "battery.25percent", words: "Low battery", value: "\(p)%", tint: Theme.flare, tone: Theme.flare)
        case .device(let n, let s, let p, let on): return Brief(symbol: s, words: n, value: p.map { "\($0)%" } ?? (on ? "Connected" : "Disconnected"), ring: p)
        case .ears(let n, let k, let p, let on):
            if look.ears == .icon { return Brief(symbol: k.symbol, words: n, value: on ? "" : "Disconnected", after: on && p.lowest == nil ? "checkmark.circle.fill" : "", ring: on ? p.lowest : nil) }
            return Brief(value: on ? "" : "Off", after: on && p.lowest == nil ? "checkmark.circle.fill" : "", ring: on ? p.lowest : nil, ear: k, faded: !on)
        case .focus(let n, let s, let on): return Brief(symbol: s, words: n, value: on ? "On" : "Off", tint: Theme.accent)
        case .lock(let l): return Brief(symbol: l ? "lock.fill" : "lock.open.fill")
        case .event(let title, let m): return Brief(symbol: "calendar", words: title, value: "in \(m) min", tint: Theme.accent)
        case .heat(let c): return Brief(symbol: "thermometer.high", words: "Hot CPU", value: Prefs.shared.temp(c), tint: Theme.flare, tone: Theme.flare)
        case .timerDone(let m): return Brief(symbol: "timer", words: "Time's up", value: m > 0 ? "\(m) min" : "Done", tint: Theme.ember)
        case .mic(let m): return Brief(symbol: m ? "mic.slash.fill" : "mic.fill", words: "Microphone", value: m ? "Muted" : "On", tint: m ? Theme.flare : .white)
        case .charged(let p): return Brief(symbol: "bolt.fill", words: "Unplug now", value: "\(p)%", tint: Theme.accent, tone: Theme.accent)
        case .converted(let n, let f): return Brief(symbol: f > 0 ? "exclamationmark.circle.fill" : "checkmark.circle.fill", words: n, value: f > 0 ? "\(f) failed" : "Done", tint: f > 0 ? Theme.ember : Theme.accent)
        case .update(let v): return Brief(symbol: "arrow.down.circle.fill", words: "Onset update", value: v, tint: Theme.accent)
        case .notice(let i, let a, let v, let w): return Brief(symbol: i, words: a, value: v, tint: w ? Theme.flare : Theme.accent, tone: w ? Theme.flare : .white.opacity(0.62))
        case .message: return Brief()
        }
    }
}
struct BriefRow: View {
    let b: Brief, real: Bool, gap: CGFloat, wing: CGFloat
    var body: some View {
        HStack(spacing: 0) {
            if real { lead.frame(width: max(0, wing - 8), alignment: .leading); Spacer(minLength: gap); trail.frame(width: max(0, wing - 8), alignment: .trailing) }
            else { if b.trail > 0 { lead; Spacer(minLength: 10); trail } else { lead.frame(maxWidth: .infinity) } }
        }.font(.system(size: 12, weight: .medium)).lineLimit(1).monospacedDigit().padding(.horizontal, real ? 2 : 12)
    }
    private var lead: some View {
        HStack(spacing: 5) {
            if let k = b.ear { EarSpin(kind: k).frame(width: 30, height: 24).opacity(b.faded ? 0.45 : 1).accessibilityLabel("\(k.title) \(b.faded ? "disconnected" : "connected")") }
            else if !b.symbol.isEmpty { Image(systemName: b.symbol).morphs().foregroundStyle(b.tint).frame(width: 18) }
            if !b.words.isEmpty { Text(b.words).truncationMode(.tail) }
        }
    }
    private var trail: some View {
        HStack(spacing: 7) {
            if let v = b.bar { Meter(value: v, tint: .white).frame(width: 78) }
            if let r = b.ring { EarRing(value: r, size: 20) }
            if !b.value.isEmpty { Text(b.value).foregroundStyle(b.tone).frame(minWidth: b.bar != nil ? 24 : 0, alignment: .trailing) }
            if !b.after.isEmpty { Image(systemName: b.after).foregroundStyle(Theme.accent) }
        }.fixedSize()
    }
}

/// The song's colors behind the page. A few pixels of the cover stretched wide, which costs far less than a live blur.
struct Glow: View {
    let art: NSImage; var full = false
    @Environment(\.colorScheme) private var scheme
    private static func veil(_ a: Double, _ b: Double, _ c: Double) -> [Gradient.Stop] { [.init(color: Theme.paper.opacity(a), location: 0), .init(color: Theme.paper.opacity(b), location: 0.3), .init(color: Theme.paper.opacity(c), location: 1)] }
    var body: some View {
        ZStack {
            Image(nsImage: Self.small(art)).resizable().interpolation(.high).opacity(full ? 0.8 : 0.38)
                .mask(LinearGradient(colors: full ? [.black, .black.opacity(0.55)] : [.black, .clear], startPoint: .leading, endPoint: UnitPoint(x: full ? 1 : 0.8, y: 0.6)))
            // Strongest at the top, so the pages stay readable and the camera stays hidden.
            if full { LinearGradient(stops: scheme == .light ? Self.veil(0.94, 0.72, 0.6) : Self.veil(0.92, 0.5, 0.36), startPoint: .top, endPoint: .bottom) }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private static var last: (NSImage, NSImage)?
    static func small(_ i: NSImage) -> NSImage { if let l = last, l.0 === i { return l.1 }; let n = i.soft(); last = (i, n); return n }
}
/// The open notch: the player or the shelf, a tab for each, and the way into the app.
struct OpenPanel: View {
    @ObservedObject var model: NotchModel
    let space: Namespace.ID, lead: Bool, close: () -> Void
    var body: some View {
        let tabs = NotchModel.Tab.shown, front = model.front
        VStack(spacing: Island.stripGap) {
            ZStack(alignment: .top) {
                if front == .now { NowTab(space: space, lead: lead).transition(Self.turn(-34)) } else { ShelfTab().transition(Self.turn(34)) }
            }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top) // a page that is too tall must never push the buttons out of place
            HStack(spacing: 8) {
                if tabs.count > 1 { TabPair(tabs: tabs, front: front) { t in Haptic.tap(); model.pick(t) } }
                Button { Haptic.tap(); close(); MainWindow.shared.show() } label: {
                    HStack(spacing: 7) { Image(systemName: "macwindow").font(.system(size: 12, weight: .semibold)); Text("Open Onset").font(.system(size: 12.5, weight: .semibold)) }
                        .foregroundStyle(Theme.ink).frame(maxWidth: .infinity).frame(height: Island.strip).background(Theme.ink.opacity(0.15), in: Capsule()).overlay { Capsule().strokeBorder(Theme.ink.opacity(0.22), lineWidth: 0.8) }.contentShape(Capsule())
                }.buttonStyle(Press()).help("Everything else is in the app")
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    /// The new page comes from its own side while the old one is already gone.
    private static func turn(_ x: CGFloat) -> AnyTransition { .asymmetric(insertion: .offset(x: x).combined(with: .opacity), removal: .opacity.animation(.easeOut(duration: 0.1))) }
}
/// The player and the shelf side by side in one capsule. The one in front is white.
struct TabPair: View {
    let tabs: [NotchModel.Tab], front: NotchModel.Tab, pick: (NotchModel.Tab) -> Void
    @Namespace private var spot
    static let each: CGFloat = 46
    var body: some View {
        HStack(spacing: 0) { ForEach(tabs, id: \.self) { t in
            let on = t == front, name = t == .now ? "Music" : t.title
            Button { pick(t) } label: {
                Image(systemName: t == .now ? "music.note" : on ? "tray.fill" : "tray").font(.system(size: 13, weight: .semibold)).foregroundStyle(on ? Theme.paper : Theme.ink)
                    .frame(width: Self.each, height: Island.strip - 6).background { if on { Capsule().fill(Theme.ink).matchedGeometryEffect(id: "spot", in: spot) } }.contentShape(Rectangle())
            }.buttonStyle(Press()).help(name).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
        } }.padding(3).background(Theme.ink.opacity(0.15), in: Capsule()).overlay { Capsule().strokeBorder(Theme.ink.opacity(0.22), lineWidth: 0.8).allowsHitTesting(false) }
    }
}

struct Scrubber: View {
    @ObservedObject var m = Media.shared
    /// The times beside the line instead of under it.
    var inline = false
    @State private var drag: Double?
    private func clock(_ s: Double) -> String { let i = Int(s); return i >= 3600 ? String(format: "%d:%02d:%02d", i / 3600, i / 60 % 60, i % 60) : String(format: "%d:%02d", i / 60, i % 60) }
    var body: some View {
        TimelineView(.periodic(from: .now, by: m.playing ? 0.5 : 60)) { _ in
            let d = m.duration, p = drag ?? m.position
            let left = m.track == nil ? "-:--" : clock(p), rest = m.track == nil ? "-:--" : d > 0 ? "-" + clock(max(0, d - p)) : ""
            let bar = GeometryReader { g in
                Meter(value: d > 0 && m.track != nil ? p / d : 0, tint: m.track == nil ? Theme.ink : Theme.tone(m.shade)).frame(maxHeight: .infinity).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { if d > 0 { drag = min(1, max(0, $0.location.x / g.size.width)) * d } }
                        .onEnded { _ in if let x = drag { m.seek(x) }; drag = nil })
            }.frame(height: 14)
            if inline { HStack(spacing: 9) { Text(left).frame(minWidth: 28, alignment: .leading); bar; Text(rest).frame(minWidth: 32, alignment: .trailing) }.font(.system(size: 10.5)).foregroundStyle(Theme.dim).monospacedDigit() }
            else { VStack(spacing: 3) { bar; HStack { Text(left); Spacer(); Text(rest) }.font(.system(size: 10)).foregroundStyle(Theme.dim).monospacedDigit() } }
        }
    }
}
struct Pill: ButtonStyle {
    var tint: Color = Theme.accent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.paper).padding(.horizontal, 11).padding(.vertical, 5)
            .background(tint.opacity(configuration.isPressed ? 0.7 : 1), in: Capsule())
    }
}

struct Spark: View {
    let values: [Double], range: ClosedRange<Double>, tint: Color
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, n = max(values.count - 1, 1)
            let pts = values.enumerated().map { CGPoint(x: w - CGFloat(values.count - 1 - $0) * w / 59, y: h - 2 - (h - 4) * CGFloat(min(1, max(0, ($1 - range.lowerBound) / (range.upperBound - range.lowerBound))))) }
            if pts.count > 1 {
                Path { p in p.move(to: CGPoint(x: pts[0].x, y: h)); pts.forEach { p.addLine(to: $0) }; p.addLine(to: CGPoint(x: pts[n].x, y: h)); p.closeSubpath() }.fill(tint.opacity(0.14))
                Path { $0.addLines(pts) }.stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            Path { $0.move(to: CGPoint(x: 0, y: h)); $0.addLine(to: CGPoint(x: w, y: h)) }.stroke(Color.primary.opacity(0.14), lineWidth: 1)
        }.accessibilityHidden(true)
    }
}
