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

struct NotchView: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var act = Activities.shared
    @ObservedObject var media = Media.shared
    @ObservedObject var stats = Stats.shared
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var bat = Battery.shared
    @ObservedObject var timer = Countdown.shared
    @ObservedObject var inbox = Inbox.shared
    @ObservedObject var jobs = Jobs.shared
    @ObservedObject var down = Downloads.shared
    @ObservedObject var lyrics = Lyrics.shared
    @ObservedObject var agents = Agents.shared
    @ObservedObject var tour = Tour.shared
    @ObservedObject var watch = Stopwatch.shared
    @ObservedObject var stay = Awake.shared
    @ObservedObject var next = UpNext.shared
    @ObservedObject var weather = Weather.shared
    @ObservedObject var ears = EarModes.shared
    @ObservedObject var phone = PhoneLink.shared
    @ObservedObject var menus = MenuRoom.shared
    @State private var stretch: CGFloat = 1
    @State private var alerts = 0
    @Namespace private var space
    let close: () -> Void
    private var look: NotchLook { prefs.look }
    /// Around a camera, so what is shown goes to either side of it. A floating island uses its whole width.
    private var real: Bool { model.real }
    /// Touching the edge of the screen, with or without a camera.
    private var hangs: Bool { model.hangs }
    private var job: Jobs.Job? { act.locked ? nil : jobs.active }
    private var level: Bool { if case .level = act.current { return true }; return false }

    private var showsMedia: Bool { prefs.showMedia && media.track != nil && media.playing && (!act.locked || prefs.lockScreen) }
    private var idle: (Readout, Readout) { act.locked ? (.nothing, .nothing) : (has(prefs.idleLeft), has(prefs.idleRight)) }
    /// Desktop Macs have no battery to show.
    private func has(_ r: Readout) -> Readout { r == .battery && !bat.present ? .nothing : r }
    private var load: Downloads.Item? { act.locked ? nil : down.list.first }
    /// What is going on, and what of it goes in the drop beside the island.
    private var live: [Live] { Live.now }
    private var second: Live? { look.duo && live.count > 1 && !model.open && act.current == nil && guide == nil && fits(width(live[0]) + drop + Droplet.away) ? live[1] : nil }
    private var drop: CGFloat { hangs ? max(20, model.notch.height - 6) : model.notch.height }
    /// The words beside each activity, which decide how wide it is.
    private func says(_ l: Live) -> String {
        switch l {
        case .timer: return Countdown.clock(timer.left)
        case .stopwatch: return Stopwatch.clock(watch.time())
        case .asking: return agents.bots.first(where: \.needs)?.name ?? ""
        case .awake: return stay.until.map { Awake.left($0) } ?? ""
        case .download: return load?.share.map { "\(Int($0 * 100))%" } ?? bytes(load?.got ?? 0)
        default: return ""
        }
    }
    /// Around a camera: how far to go on each side. Floating: how much wider than at rest.
    private func width(_ l: Live) -> CGFloat {
        if real { switch l { case .music: return gadget == nil ? 40 : 62; case .agent: return 40; default: return 60 } }
        let need: CGFloat
        switch l { case .music: need = 18 + 21 + 60 + (gadget == nil ? 0 : 24) + 16; case .agent: need = 16 + 21 + 30 + 20; case .convert, .phone: need = 16 + 14 + 40 + 20; default: need = 16 + Island.width(says(l)) + 14 + 22 }
        return max(0, need - model.notch.width)
    }
    /// Whether the menus and icons leave this much room.
    private func fits(_ w: CGFloat) -> Bool { menus.free.map { $0 >= w + 8 } ?? true }
    /// How much wider than the notch the island may get for `w` more, without touching a menu or an icon.
    private func spare(_ w: CGFloat) -> CGFloat { min(w, menus.free.map { max(0, $0 - 8) * 2 } ?? w) }
    /// The line being sung.
    private var sung: String? { showsMedia && act.current == nil && !act.locked ? lyrics.line.flatMap { $0.isEmpty ? nil : $0 } : nil }
    private var showsStats: Bool { idle.0 != .nothing || idle.1 != .nothing || gadget != nil }
    private var gadget: Gadget? { act.locked || !prefs.showDevices || !prefs.deviceBattery ? nil : bat.devices.first }
    /// The device takes an empty side, and the left one when both are used.
    private var gadgetLeft: Bool { idle.0 == .nothing || idle.1 != .nothing }
    private var message: Note? { if case .message(let n) = act.current, !act.locked { return n }; return nil }
    /// Headphones shown as a large card.
    private var greeting: (String, EarKind, EarPower, Bool)? { if case .ears(let n, let k, let p, let on) = act.current, look.ears == .card, !act.locked { return (n, k, p, on) }; return nil }
    private var arrival: (URL, Int)? { if case .arrived(let u, let n) = act.current, !act.locked { return (u, n) }; return nil }
    /// How far the island reaches past a real camera, on each side.
    private var wing: CGFloat {
        guard real else { return 0 }
        if let c = act.current {
            switch c { case .message, .arrived: return 0; case .ears where look.ears == .card: return 0; case .level: switch look.hud { case .sides: return 96; case .icon: return 52; case .bar: return 24; case .slim: return 34 }; default: return c.brief(look, real: true).wing }
        }
        let w: CGFloat = live.first.map(width) ?? (showsStats ? 58 : 0)
        return fits(w) ? w : 0
    }
    private var guide: Tour.Step? { act.locked ? nil : tour.step }
    private var size: CGSize {
        // An island at the edge flares out where it meets it, and that comes on top.
        let n = model.notch, lip = model.lip * 2, most = Island.openWidth + (hangs ? Self.flare * 2 : 0)
        if let g = guide {
            if let w = g.small { return CGSize(width: max(n.width + (real ? 60 : 0), w) + lip, height: n.height) }
            return CGSize(width: most, height: model.height(g.height, bar: false))
        }
        if model.open { return CGSize(width: most, height: model.openHeight) }
        let under: CGFloat = real ? n.height : 0
        if greeting != nil { return CGSize(width: min(most, max(340, n.width + 100)), height: under + 88) }
        if message != nil { return CGSize(width: min(most, max(340, n.width + 100)), height: under + 62) }
        if arrival != nil { return CGSize(width: min(most, max(310, n.width + 80)), height: under + 74) }
        let hide = !real && prefs.hideWhenIdle && act.current == nil && live.isEmpty && !showsStats
        if hide { return CGSize(width: n.width, height: 0) }
        let swell: CGFloat = model.near ? 1 : 0
        if real {
            let w = n.width + wing * 2 + lip + swell * 10
            if level, look.hud == .bar { return CGSize(width: w, height: n.height + 26) }
            if level, look.hud == .slim { return CGSize(width: w, height: n.height + 8) }
            if sung != nil { return CGSize(width: n.width + max(wing * 2, spare(130)) + lip, height: n.height + 24) }
            return CGSize(width: w, height: n.height + swell * 3)
        }
        var w = n.width, h = n.height
        if let c = act.current {
            w = max(w, c.brief(look, real: false).floating)
            if level { if look.hud == .bar { w = max(w, 168); h += 15 } else if look.hud == .slim { w = max(w, 118); h += 5 } }
        } else if let l = live.first {
            let extra = width(l); if fits(extra / 2) { w += extra }
            if let s = sung { w = max(w, n.width + spare(max(0, 18 + 21 + 16 + 20 + Island.width(s, 11.5) - n.width))) }
        }
        return CGSize(width: min(most, w + lip) + swell * 10, height: h + swell * 2)
    }
    private static let flare: CGFloat = 12
    /// The size with the pull of a swipe.
    private var whole: CGSize { let s = size; return CGSize(width: s.width, height: max(0, s.height + (s.height > 0 ? model.pull : 0))) }
    /// A notch at the edge, or fully round where it floats. Open, the corner that everything inside nests in.
    private var shape: IslandShape {
        if hangs { return IslandShape(round: grown ? 32 : model.round + max(0, model.pull) * 0.5, flare: grown ? Self.flare : model.lip, hangs: true) }
        return IslandShape(round: grown ? Island.corner : min(Island.corner, size.height / 2 + max(0, model.pull) * 0.4))
    }
    private var edge: Color? {
        let soft: Color = pale && grown ? .black.opacity(0.22) : .white.opacity(0.28)
        switch look.outline { case .off: return nil; case .soft: return soft; case .accent: return Theme.accent; case .artwork: return media.track != nil ? media.tint : soft }
    }
    /// Open, or showing something to read. Otherwise the island is small and black.
    private var grown: Bool { if let g = guide { return g.small == nil }; return model.open || message != nil || greeting != nil || arrival != nil }
    /// Dark words: always in the light style, and in glass when what lies behind is bright.
    private var pale: Bool { look.style == .glass && Lens.on && listens ? model.bright : look.face.pale }
    /// Whether the island hears how bright the page behind it is.
    private var listens: Bool { look.liquid && LightMeter.ready && (Lens.on || look.style == .glass && look.adapts) }
    /// Darker over something bright. Where macOS can't tell, it is a little darker all the time.
    private var shade: Double { look.style == .glass && look.liquid && !Lens.on && look.adapts ? (LightMeter.ready ? (model.bright ? 1 : 0) : 0.5) : 0 }
    private var scheme: ColorScheme { pale && grown ? .light : .dark }
    private var mood: DawnLine.Mood { showsMedia && look.coverGlow ? .music : bat.present && bat.charging && !act.locked ? .charge(Double(bat.percent) / 100) : .calm }
    var body: some View {
        let s = size, shape = shape, two = second, d = drop, dark = Skin(.solid)
        let whole = whole
        GlassGroup {
            ZStack(alignment: .top) {
                if let l = two {
                    ZStack { LiveDrop(live: l, size: d).id(l).transition(Effects.swap) }.modifier(Budding(gap: Droplet.away, size: d, skin: dark))
                        .offset(x: s.width / 2 - model.lip + d / 2, y: (hangs ? 3 : 0) + (model.near ? 1 : 0)).transition(.modifier(active: Budding(gap: -d, size: d, skin: dark), identity: Budding(gap: Droplet.away, size: d, skin: dark)))
                }
                IslandBody(look: look, size: whole, shape: shape, light: pale, depth: look.depth + (look.style == .light && listens && !model.bright ? 0.5 : 0), shade: shade, grown: grown) {
                    ZStack(alignment: .top) {
                        if model.open, look.coverGlow, model.tab == .now, let a = media.art { Glow(art: a, full: look.style == .custom && look.player == .glass).opacity(look.liquid ? 0.4 : 1).frame(width: s.width, height: s.height).mask { if look.liquid, Lens.on { LensBody.pool(shape) } else { Rectangle() } }.transition(.opacity) }
                        inside
                    }.environment(\.colorScheme, scheme)
                } edge: { shape in if s.height > 0 {
                    if grown, look.style == .custom, edge == nil, let r = look.skin.rim { shape.stroke(r, lineWidth: 2.4).mask(alignment: .bottom) { Rectangle().padding(.top, hangs ? 1.5 : 0) } }
                    if grown, edge == nil, look.liquid, !Lens.on { shape.stroke(LinearGradient(colors: [.white.opacity(0), .white.opacity(pale ? 0.5 : 0.24)], startPoint: UnitPoint(x: 0.5, y: 0.35), endPoint: .bottom), lineWidth: 1.6) }
                    if let e = edge { shape.stroke(e, lineWidth: CGFloat(look.outlineWidth) * 2).mask(alignment: .bottom) { Rectangle().padding(.top, hangs ? 1.5 : 0) } }
                    if look.horizon { DawnLine(shape: shape, mood: mood, grown: grown, alerts: alerts) }
                } }
                .background(alignment: .top) { if listens, grown || model.near { LightMeter { v in model.lit(v) }.frame(width: s.width, height: s.height) } }
                .scaleEffect(x: stretch, y: 1, anchor: .top)
                .shadow(color: .black.opacity(grown && look.shadow && !look.liquid ? 0.45 : 0), radius: 14, y: 6)
            }
        }
        .padding(.top, model.top)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark).environment(\.controlActiveState, .key).foregroundStyle(Theme.ink)
        .onDrop(of: [.fileURL], isTargeted: nil) { p in
            guard !act.locked else { return false }
            if model.open, model.tab == .convert { return ConvertDesk.shared.drop(p) }
            Haptic.tap(); if model.open, model.tab == .phone { return Shelf.each(p) { PhoneLink.shared.offer([$0]) } }
            model.pick(.shelf); return Shelf.shared.take(p) }
        .animation(Theme.spring, value: s).animation(Theme.spring, value: two).steadyIfNeeded()
        .onAppear { model.shape = s; model.second = two; model.side = two == nil ? 0 : d + Droplet.away }.onChange(of: s) { _, n in model.shape = n }
        .onChange(of: two) { _, n in model.second = n; model.side = n == nil ? 0 : d + Droplet.away }
        .onChange(of: act.current?.kind) { _, k in if let k, k != "level" { alerts += 1 } }
        .onChange(of: act.bump) { _, _ in
            Haptic.tap(.levelChange)
            guard look.overshoot, !Island.calm else { return }
            withAnimation(.easeOut(duration: 0.08)) { stretch = 1.05 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { stretch = 1 } } }
    }
    @ViewBuilder private var inside: some View {
        let under: CGFloat = real ? model.notch.height : 0, whole = whole, side = Island.pad + (hangs ? Self.flare : 0)
        if let g = guide {
            if g.small == nil { TourView(step: g).id(g.key).transition(Effects.swap).padding(.top, real ? under + 6 : Island.pad).padding(.horizontal, side).padding(.bottom, Island.pad).frame(width: whole.width, height: whole.height, alignment: .top) }
            else { TourHint(step: g).id(g.key).frame(height: model.notch.height).frame(width: whole.width, height: whole.height, alignment: .top).transition(Effects.swap) }
        }
        else if model.open || model.warm {
            let on = model.open, room = CGSize(width: Island.openWidth + (hangs ? Self.flare * 2 : 0), height: model.openHeight)
            OpenPanel(model: model, space: space, lead: on, close: close).padding(.top, real ? under + 6 : Island.pad).padding(.horizontal, side).padding(.bottom, Island.pad).frame(width: room.width, height: room.height, alignment: .top)
                .opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.94, anchor: .top).allowsHitTesting(on).accessibilityHidden(!on)
        }
        if guide != nil || model.open {}
        else if let n = message { MessageCard(n: n, preview: prefs.messagePreviews).padding(.top, under + (real ? 4 : 10)).padding(.horizontal, 16).frame(width: whole.width, height: whole.height, alignment: .top).transition(.opacity) }
        else if let g = greeting { EarCard(name: g.0, kind: g.1, power: g.2, on: g.3).padding(.top, under + (real ? 4 : 11)).padding(.horizontal, 20).frame(width: whole.width, height: whole.height, alignment: .top).transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top))) }
        else if let a = arrival { ArrivalCard(url: a.0, count: a.1).padding(.top, under + (real ? 4 : 10)).padding(.horizontal, 18).frame(width: whole.width, height: whole.height, alignment: .top).transition(.opacity) }
        else { Group {
            closed.frame(height: model.notch.height).padding(.horizontal, model.lip + (real ? 8 : 0)).transition(.opacity)
            if real, let s = sung { Text(s).font(.system(size: 11.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(.white.opacity(0.85)).id(s).transition(Effects.swap).padding(.horizontal, 22).padding(.top, model.notch.height + 2) }
            if level, case .level(_, let v, let m) = act.current { below(m ? 0 : v) }
        }.frame(width: whole.width, height: whole.height, alignment: .top).environment(\.colorScheme, .dark) }
    }
    /// The level shown under the icon, for the styles that use it.
    @ViewBuilder private func below(_ v: Double) -> some View {
        let y = model.notch.height
        if look.hud == .bar { HStack(spacing: 8) { Meter(value: v, tint: .white, height: 6); if real, look.hudNumber { Text("\(Int((v * 100).rounded()))").font(.system(size: 11, weight: .semibold)).monospacedDigit().frame(width: 24, alignment: .trailing) } }.padding(.horizontal, real ? 24 : 14).padding(.top, real ? y + 3 : y) }
        else if look.hud == .slim { Meter(value: v, tint: Theme.accent, height: 3).padding(.horizontal, real ? 20 : 16).padding(.top, real ? y + 1 : y - 1) }
    }

    @ViewBuilder private var closed: some View {
        if let c = act.current { BriefRow(b: c.brief(look, real: real), real: real, gap: model.notch.width - 14, wing: wing).id(c.kind).transition(Effects.swap) }
        else if let l = live.first, !real || wing > 0 { row(l).font(.system(size: 12, weight: .medium)).monospacedDigit().padding(.horizontal, real ? 6 : l == .music && !hangs ? 4 : 10).id(l).transition(Effects.swap) }
        else if showsStats, !real || wing > 0 {
            HStack(spacing: 4) { if let g = gadget, gadgetLeft { GadgetTag(g: g) } else { readout(idle.0) }; Spacer(minLength: 0); if let g = gadget, !gadgetLeft { GadgetTag(g: g) } else { readout(idle.1) } }
                .font(.system(size: real ? 11 : 10.5, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, real ? 2 : 10)
        }
    }
    /// One activity: what it is on the left, how it is going on the right.
    @ViewBuilder private func row(_ l: Live) -> some View {
        let z = real ? min(20, model.notch.height - 6) : model.notch.height - 8
        HStack(spacing: 8) {
            // With no room for a drop, the cover still gets a place beside the timer.
            if l != .music, showsMedia, look.duo, second == nil { Artwork(size: z) } else {
                switch l {
                case .convert: Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Theme.accent)
                case .timer: Image(systemName: timer.paused == nil ? "timer" : "pause.fill").foregroundStyle(Theme.ember)
                case .stopwatch: Image(systemName: watch.running ? "stopwatch" : "pause.fill").foregroundStyle(Theme.ember)
                case .phone: Image(systemName: "iphone").foregroundStyle(Theme.accent)
                case .download: Image(systemName: "arrow.down.circle").foregroundStyle(Theme.accent)
                case .music: Artwork(size: z, space: space, lead: !model.open).clipShape(RoundedRectangle(cornerRadius: hangs ? 0 : z / 2, style: .continuous))
                case .agent: Helper(size: z).padding(.leading, hangs ? -2 : 0)
                case .asking: Image(systemName: "hand.raised.fill").foregroundStyle(Theme.ember)
                case .awake: Image(systemName: "cup.and.saucer.fill").font(.system(size: 11)).foregroundStyle(Theme.accent)
                }
            }
            if !real, l == .music, let s = sung { Text(s).font(.system(size: 11.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(.white.opacity(0.85)).frame(maxWidth: .infinity).id(s).transition(Effects.swap) } else { Spacer(minLength: 0) }
            switch l {
            case .convert: Ring(value: job?.progress ?? 0, tint: Theme.accent) { EmptyView() }.frame(width: 14, height: 14)
            case .timer: TimelineView(.periodic(from: .now, by: 1)) { _ in Text(Countdown.clock(timer.left)).foregroundStyle(Theme.ember) }
            case .stopwatch: TimelineView(.periodic(from: .now, by: watch.running ? 1 : 60)) { _ in Text(Stopwatch.clock(watch.time())).foregroundStyle(Theme.ember) }
            case .phone: Ring(value: phone.coming?.share ?? 0, tint: Theme.accent) { EmptyView() }.frame(width: 14, height: 14)
            case .download: Text(says(.download)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Theme.accent)
            case .music: if let g = gadget { EarRing(value: g.percent, size: z).help("\(g.name), \(g.percent)%") }; Wave(on: true, tint: media.tint, style: look.wave).padding(.trailing, hangs ? 0 : 6)
            case .agent: EmptyView()
            case .asking: Text(says(.asking)).lineLimit(1).foregroundStyle(Theme.ember)
            case .awake: TimelineView(.periodic(from: .now, by: 20)) { _ in Text(says(.awake)).lineLimit(1).foregroundStyle(Theme.accent) }
            }
        }.accessibilityElement(children: .ignore).accessibilityLabel(words(l))
    }
    private func words(_ l: Live) -> String {
        switch l { case .convert: return "Converting, \(job?.finished ?? 0) of \(job?.total ?? 0) done"; case .timer: return "Timer running"; case .stopwatch: return "Stopwatch running"; case .phone: return "Receiving \(phone.coming?.name ?? "")"
        case .download: return "Downloading \(load?.name ?? "")"; case .music: return "Playing \(media.track?.title ?? "")"; case .agent: return "An AI agent is working"; case .asking: return "\(says(.asking)) needs you"; case .awake: return "Awake for \(says(.awake))" }
    }
    @ViewBuilder private func readout(_ r: Readout) -> some View {
        switch r {
        case .nothing: EmptyView()
        case .battery: HStack(spacing: 3) { Text("\(bat.percent)%"); if real { Image(systemName: bat.symbol).foregroundStyle(bat.tint) } }.foregroundStyle(real ? .white : bat.tint).accessibilityLabel("Battery \(bat.percent) percent")
        case .temperature: if let t = stats.cpuTemp { HStack(spacing: 4) { Circle().fill(Theme.heat(t)).frame(width: 5, height: 5); Text(prefs.temp(t, digits: 0)) }.accessibilityLabel("CPU \(Int(t)) degrees") }
        case .cpu: HStack(spacing: 3) { Image(systemName: "cpu").foregroundStyle(Theme.dim); Text("\(Int((stats.cpu * 100).rounded()))%") }
        case .memory: HStack(spacing: 3) { Image(systemName: "memorychip").foregroundStyle(Theme.dim); Text("\(Int((stats.memPressure * 100).rounded()))%") }
        case .unread: HStack(spacing: 3) { Image(systemName: inbox.unread > 0 ? "envelope.badge" : "envelope").foregroundStyle(Theme.dim); Text("\(inbox.unread)") }
        case .clock: TimelineView(.everyMinute) { t in Text(t.date, format: .dateTime.hour().minute()) }
        }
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
        case .link(let u): return Brief(symbol: "link", words: u.host ?? "Link", value: "Open", tint: Theme.accent)
        case .message, .arrived: return Brief()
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
struct OpenPanel: View {
    @ObservedObject var extras = Tools.shared
    @ObservedObject var model: NotchModel
    @ObservedObject var prefs = Prefs.shared
    var space: Namespace.ID?, lead = true
    let close: () -> Void
    var body: some View {
        let tabs = NotchModel.Tab.shown(prefs.look)
        VStack(spacing: Island.stripGap) {
            if !model.bare { PageStrip(model: model).transition(.opacity.combined(with: .offset(y: -10))) }
            ZStack(alignment: .top) { page.id(model.tab).transition(.asymmetric(insertion: .offset(x: 34 * model.way).combined(with: .opacity), removal: .opacity.animation(.easeOut(duration: 0.1)))) }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .onAppear { if !tabs.contains(model.tab) { model.tab = tabs[0] } }
    }
    @ViewBuilder private var page: some View {
        switch model.tab {
        case .now: NowTab(space: space, lead: lead)
        case .inbox: InboxTab()
        case .shelf: ShelfTab()
        case .calendar: CalendarTab()
        case .convert: ConvertTab()
        case .timer: TimerTab()
        case .activity: ActivityTab()
        case .power: PowerTab()
        case .tools: ToolsTab(close: close)
        case .agents: AgentsView()
        case .notes: ScratchView(bare: true).padding(.horizontal, -12)
        case .weather: WeatherTab()
        case .phone: PhoneTab()
        case .mixer: MixerTab()
        case .camera: MirrorView().clipShape(RoundedRectangle(cornerRadius: Island.inner, style: .continuous))
        }
    }
}

/// A small creature made of blocks that keeps you company while a coding assistant works. Drawn here, one block at a time.
struct Helper: View {
    let size: CGFloat
    private static let steps = [["..o...o..", "...ooo...", ".ooooooo.", "oo.ooo.oo", "ooooooooo", ".o.....o."], ["...o.o...", "...ooo...", ".ooooooo.", "oo.ooo.oo", "ooooooooo", "..o...o.."]]
    var body: some View {
        TimelineView(.periodic(from: .now, by: Island.calm ? 60 : 0.6)) { t in
            let n = Int(t.date.timeIntervalSinceReferenceDate / 0.6) % 2, u = size / 7.5
            HStack(spacing: 4) {
                Canvas { c, _ in for (y, l) in Self.steps[n].enumerated() { for (x, s) in l.enumerated() where s == "o" { c.fill(Path(CGRect(x: CGFloat(x) * u, y: CGFloat(y) * u, width: u + 0.3, height: u + 0.3)), with: .color(Theme.ember)) } } }.frame(width: u * 9, height: u * 6)
                Image(systemName: "sparkle").font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(Theme.ember).opacity(n == 0 ? 1 : 0.55)
            }
        }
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
                Meter(value: d > 0 && m.track != nil ? p / d : 0, tint: m.track == nil ? Theme.ink : Theme.tone(m.tint)).frame(maxHeight: .infinity).contentShape(Rectangle())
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
