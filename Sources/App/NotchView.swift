import SwiftUI

/// Flush with the top edge, flaring outward where it meets it. A pill floats just below the edge instead.
struct NotchShape: Shape {
    var flare: CGFloat, round: CGFloat, pill = false
    var animatableData: AnimatablePair<CGFloat, CGFloat> { get { .init(flare, round) } set { flare = newValue.first; round = newValue.second } }
    func path(in r: CGRect) -> Path {
        if pill { let b = CGRect(x: r.minX + 4, y: r.minY + 3, width: max(0, r.width - 8), height: max(0, r.height - 4)); return Path(roundedRect: b, cornerRadius: min(round + 4, b.height / 2), style: .continuous) }
        let f = min(flare, r.height / 2), b = min(round, r.height - f, (r.width - 2 * f) / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + f, y: r.minY + f), control: CGPoint(x: r.minX + f, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + f, y: r.maxY - b))
        p.addQuadCurve(to: CGPoint(x: r.minX + f + b, y: r.maxY), control: CGPoint(x: r.minX + f, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - f - b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - f, y: r.maxY - b), control: CGPoint(x: r.maxX - f, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - f, y: r.minY + f))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - f, y: r.minY))
        p.closeSubpath(); return p
    }
}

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
    func set(on: Bool, color: NSColor, style s: WaveStyle) {
        CATransaction.begin(); CATransaction.setDisableActions(true); bars.forEach { $0.backgroundColor = color.cgColor }; CATransaction.commit()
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
    func updateNSView(_ v: WaveView, context: Context) { v.set(on: on, color: NSColor(tint), style: style) }
    func sizeThatFits(_ p: ProposedViewSize, nsView: WaveView, context: Context) -> CGSize? { CGSize(width: 21, height: 14) }
}
struct Artwork: View {
    @ObservedObject var m = Media.shared
    let size: CGFloat
    var body: some View {
        Group {
            if let a = m.art { Image(nsImage: a).resizable().aspectRatio(contentMode: .fill) }
            else if let i = m.appIcon { Image(nsImage: i).resizable().aspectRatio(contentMode: .fit).padding(size * 0.12).background(Theme.faint) }
            else { ZStack { Theme.faint; Image(systemName: "music.note").font(.system(size: size * 0.42)).foregroundStyle(Theme.dim) } }
        }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.2, style: .continuous))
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
    @State private var stretch: CGFloat = 1
    let close: () -> Void
    private var look: NotchLook { prefs.look }
    private var pill: Bool { look.pill && !model.real }
    private var job: Jobs.Job? { act.locked ? nil : jobs.active }
    private var level: Bool { if case .level = act.current { return true }; return false }

    private var showsMedia: Bool { prefs.showMedia && media.track != nil && media.playing && (!act.locked || prefs.lockScreen) }
    private var showsTimer: Bool { timer.active && !act.locked }
    private var idle: (Readout, Readout) { act.locked ? (.nothing, .nothing) : (has(prefs.idleLeft), has(prefs.idleRight)) }
    /// Desktop Macs have no battery to show.
    private func has(_ r: Readout) -> Readout { r == .battery && !bat.present ? .nothing : r }
    private var load: Downloads.Item? { act.locked ? nil : down.list.first }
    private var thinking: Bool { !act.locked && agents.bots.contains { $0.working } }
    /// The line being sung, shown under the closed notch.
    private var sung: String? { showsMedia && act.current == nil && !act.locked ? lyrics.line : nil }
    private var showsStats: Bool { idle.0 != .nothing || idle.1 != .nothing || gadget != nil }
    private var gadget: Gadget? { act.locked || !prefs.showDevices || !prefs.deviceBattery ? nil : bat.devices.first }
    /// The device takes an empty side, and the left one when both are used.
    private var gadgetLeft: Bool { idle.0 == .nothing || idle.1 != .nothing }
    private var message: Note? { if case .message(let n) = act.current, !act.locked { return n }; return nil }
    /// Headphones shown as a large card below the notch.
    private var greeting: (String, EarKind, EarPower, Bool)? { if case .ears(let n, let k, let p, let on) = act.current, look.ears == .card, !act.locked { return (n, k, p, on) }; return nil }
    private var wing: CGFloat {
        if let c = act.current {
            switch c { case .level: switch look.hud { case .sides: return 96; case .icon: return 52; case .bar: return 24; case .slim: return 34 }
            case .ears: return look.ears == .mini ? 58 : look.ears == .card ? 0 : 128; case .converted, .notice: return 128; case .device, .event, .focus: return 128; case .lock: return 34; case .lowBattery, .timerDone, .charged, .update: return 116; case .mic: return 112; case .message: return 0; default: return 96 }
        }
        return job != nil || showsTimer || load != nil ? 60 : showsMedia ? (gadget == nil ? 40 : 62) : thinking ? 40 : showsStats ? 58 : 0
    }
    private var size: CGSize {
        if model.open { return CGSize(width: NotchModel.openSize.width, height: NotchModel.openSize.height + model.notch.height) }
        if greeting != nil { return CGSize(width: model.notch.width + 250, height: model.notch.height + 82) }
        if message != nil { return CGSize(width: model.notch.width + 210, height: model.notch.height + 50) }
        if level, look.hud == .bar { return CGSize(width: model.notch.width + wing * 2 + 12, height: model.notch.height + 26) }
        if level, look.hud == .slim { return CGSize(width: model.notch.width + wing * 2 + 12, height: model.notch.height + 8) }
        if sung != nil { return CGSize(width: model.notch.width + max(wing * 2, 130) + 12, height: model.notch.height + 24) }
        let hide = !model.real && prefs.hideWhenIdle && wing == 0
        return CGSize(width: model.notch.width + wing * 2 + 12, height: hide ? 0 : model.notch.height)
    }
    private var shape: NotchShape { NotchShape(flare: model.open ? 12 : 6, round: model.open ? CGFloat(look.corner) : message != nil ? 20 : greeting != nil ? 24 : CGFloat(look.closedCorner), pill: pill) }
    private var edge: Color? {
        switch look.outline { case .off: return nil; case .soft: return .white.opacity(0.28); case .accent: return Theme.accent; case .artwork: return media.track != nil ? media.tint : .white.opacity(0.28) }
    }
    var body: some View {
        let s = size, shape = shape
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                SkinFill(skin: look.skin)
                if model.open, look.artGlow, model.tab == .now, let a = media.art { Glow(art: a).frame(width: s.width, height: s.height) }
                if model.open { OpenPanel(model: model, close: close).padding(.horizontal, 30).transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top))) }
                else if let n = message { MessageCard(n: n, preview: prefs.messagePreviews).padding(.top, model.notch.height).padding(.horizontal, 22).transition(.opacity) }
                else if let g = greeting { EarCard(name: g.0, kind: g.1, power: g.2, on: g.3).padding(.top, model.notch.height + 2).padding(.horizontal, 22).transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top))) }
                else { closed.frame(height: model.notch.height).offset(y: pill ? 1 : 0).padding(.horizontal, 14).transition(.opacity)
                    if let s = sung { Text(s).font(.system(size: 11.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(.white.opacity(0.85)).id(s).transition(Effects.swap).padding(.horizontal, 22).padding(.top, model.notch.height + 2) }
                    if level, case .level(_, let v, let m) = act.current { under(m ? 0 : v) } }
            }
            .frame(width: s.width, height: s.height, alignment: .top)
            .clipShape(shape)
            .overlay { if edge == nil, let r = look.skin.rim, s.height > 0 { shape.stroke(r, lineWidth: 1.2).mask(alignment: .bottom) { Rectangle().padding(.top, pill ? 0 : 1.5) }.allowsHitTesting(false) } }
            .overlay { if let e = edge, s.height > 0 { shape.stroke(e, lineWidth: CGFloat(look.outlineWidth)).mask(alignment: .bottom) { Rectangle().padding(.top, pill ? 0 : 1.5) } } }
            .scaleEffect(x: stretch, y: 1, anchor: .top)
            .shadow(color: .black.opacity(model.open && look.shadow ? 0.45 : 0), radius: 14, y: 6)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark).foregroundStyle(.white)
        .onDrop(of: [.fileURL], isTargeted: nil) { p in
            guard !act.locked else { return false }
            if model.open, model.tab == .convert { return ConvertDesk.shared.drop(p) }
            model.tab = .shelf; return Shelf.shared.take(p) }
        .animation(Theme.spring, value: s).steadyIfNeeded()
        .onAppear { model.shape = s }.onChange(of: s) { _, n in model.shape = n }
        .onChange(of: act.bump) { _, _ in
            guard look.overshoot, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
            withAnimation(.easeOut(duration: 0.08)) { stretch = 1.05 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { stretch = 1 } } }
    }
    /// The level shown below the notch, for the styles that use it.
    @ViewBuilder private func under(_ v: Double) -> some View {
        if look.hud == .bar { HStack(spacing: 8) { Meter(value: v, tint: .white, height: 6); if look.hudNumber { Text("\(Int((v * 100).rounded()))").font(.system(size: 11, weight: .semibold)).monospacedDigit().frame(width: 24, alignment: .trailing) } }.padding(.horizontal, 24).padding(.top, model.notch.height + 3) }
        else if look.hud == .slim { Meter(value: v, tint: Theme.accent, height: 3).padding(.horizontal, 20).padding(.top, model.notch.height + 1) }
    }

    @ViewBuilder private var closed: some View {
        if let c = act.current { TransientRow(t: c, gap: model.notch.width - 14, wing: wing, look: look).id(c.kind).transition(Effects.swap) }
        else if let j = job {
            HStack {
                if showsMedia, look.duo { Artwork(size: min(20, model.notch.height - 6)) } else { Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Theme.accent) }
                Spacer()
                ZStack { Circle().stroke(Theme.accent.opacity(0.25), lineWidth: 2.5); Circle().trim(from: 0, to: max(0.06, j.progress)).stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90)) }.frame(width: 14, height: 14)
            }.font(.system(size: 12, weight: .medium)).padding(.horizontal, 6).accessibilityLabel("Converting, \(j.finished) of \(j.total) done")
        }
        else if showsTimer {
            HStack {
                if showsMedia, look.duo { Artwork(size: min(20, model.notch.height - 6)) } else { Image(systemName: timer.paused == nil ? "timer" : "pause.fill").foregroundStyle(Theme.ember) }
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { _ in Text(Countdown.clock(timer.left)).foregroundStyle(Theme.ember) }
            }.font(.system(size: 12, weight: .medium)).monospacedDigit().padding(.horizontal, 6).accessibilityLabel("Timer running")
        }
        else if let d = load {
            HStack {
                if showsMedia, look.duo { Artwork(size: min(20, model.notch.height - 6)) } else { Image(systemName: "arrow.down.circle").foregroundStyle(Theme.accent) }
                Spacer()
                if let v = d.share { Text("\(Int(v * 100))%").foregroundStyle(Theme.accent) } else { Text(bytes(d.got)).font(.system(size: 10.5)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Theme.accent) }
            }.font(.system(size: 12, weight: .medium)).monospacedDigit().padding(.horizontal, 6).accessibilityLabel("Downloading \(d.name)")
        }
        else if showsMedia {
            HStack { Artwork(size: min(20, model.notch.height - 6)); Spacer(); if let g = gadget { EarRing(value: g.percent, size: min(20, model.notch.height - 6)).help("\(g.name), \(g.percent)%") }; Wave(on: true, tint: media.tint, style: look.wave) }.padding(.horizontal, 6)
                .accessibilityLabel("Playing \(media.track?.title ?? "")")
        } else if thinking {
            HStack { Image(systemName: "brain").foregroundStyle(Theme.accent); Spacer(); Wave(on: true, tint: Theme.accent, style: .dots) }.font(.system(size: 12, weight: .medium)).padding(.horizontal, 6).accessibilityLabel("An AI agent is working")
        } else if showsStats {
            HStack { if let g = gadget, gadgetLeft { GadgetTag(g: g) } else { readout(idle.0) }; Spacer(); if let g = gadget, !gadgetLeft { GadgetTag(g: g) } else { readout(idle.1) } }.font(.system(size: 11, weight: .medium)).monospacedDigit().padding(.horizontal, 2)
        }
    }
    @ViewBuilder private func readout(_ r: Readout) -> some View {
        switch r {
        case .nothing: EmptyView()
        case .battery: HStack(spacing: 4) { Text("\(bat.percent)%"); Image(systemName: bat.symbol).foregroundStyle(bat.tint) }.accessibilityLabel("Battery \(bat.percent) percent")
        case .temperature: if let t = stats.cpuTemp { HStack(spacing: 4) { Circle().fill(Theme.heat(t)).frame(width: 5, height: 5); Text(prefs.temp(t, digits: 0)) }.accessibilityLabel("CPU \(Int(t)) degrees") }
        case .cpu: HStack(spacing: 4) { Image(systemName: "cpu").foregroundStyle(Theme.dim); Text("\(Int((stats.cpu * 100).rounded()))%") }
        case .memory: HStack(spacing: 4) { Image(systemName: "memorychip").foregroundStyle(Theme.dim); Text("\(Int((stats.memPressure * 100).rounded()))%") }
        case .unread: HStack(spacing: 4) { Image(systemName: inbox.unread > 0 ? "envelope.badge" : "envelope").foregroundStyle(Theme.dim); Text("\(inbox.unread)") }
        case .clock: TimelineView(.everyMinute) { t in Text(t.date, format: .dateTime.hour().minute()) }
        }
    }
}

/// A connected device and how full it is, small enough for the closed notch.
struct GadgetTag: View {
    let g: Gadget; var name = false
    var body: some View {
        HStack(spacing: 5) { Image(systemName: g.symbol).frame(width: 15); if name { Text(g.name).lineLimit(1).truncationMode(.tail) }; Text("\(g.percent)%").foregroundStyle(g.percent <= 20 ? Theme.flare : name ? Theme.dim : .white) }
            .monospacedDigit().accessibilityElement(children: .ignore).accessibilityLabel("\(g.name) battery \(g.percent) percent")
    }
}
struct MessageCard: View {
    let n: Note, preview: Bool
    var body: some View {
        HStack(spacing: 10) {
            AppIcon(bundle: n.bundle, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                HStack { Text(preview ? n.title : n.app).font(.system(size: 12.5, weight: .semibold)).lineLimit(1); Spacer(); if preview, n.title != n.app { Text(n.app).font(.system(size: 10.5)).foregroundStyle(Theme.dim).lineLimit(1) } }
                Text(preview ? n.body : "New notification").font(.system(size: 11.5)).foregroundStyle(Theme.dim).lineLimit(1)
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
struct TransientRow: View {
    let t: Transient, gap: CGFloat, wing: CGFloat, look: NotchLook
    var body: some View {
        HStack(spacing: 0) {
            left.frame(width: wing - 8, alignment: .leading); Spacer(minLength: gap); right.frame(width: wing - 8, alignment: .trailing)
        }.font(.system(size: 12, weight: .medium)).lineLimit(1).monospacedDigit().padding(.horizontal, 2)
    }
    private func tag(_ s: String, _ text: String, _ c: Color = .white) -> some View {
        HStack(spacing: 6) { Image(systemName: s).foregroundStyle(c).frame(width: 18); if !text.isEmpty { Text(text).truncationMode(.tail) } }
    }
    @ViewBuilder private var left: some View {
        switch t {
        case .level(let l, let v, let m):
            let words = look.hud == .sides
            switch l {
            case .volume: tag(m ? "speaker.slash.fill" : v < 0.34 ? "speaker.wave.1.fill" : v < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill", !words ? "" : m ? "Muted" : "Volume")
            case .brightness: tag(v < 0.5 ? "sun.min.fill" : "sun.max.fill", words ? "Display" : "")
            case .keyboard: tag("light.max", words ? "Keys" : "")
            }
        case .power(let c, _): tag(c ? "bolt.fill" : "powerplug", c ? "Charging" : "Unplugged", c ? Theme.accent : .white)
        case .lowBattery: tag("battery.25percent", "Low battery", Theme.flare)
        case .device(let n, let s, _, _): tag(s, n)
        case .ears(let n, let k, _, let on): if look.ears == .icon { tag(k.symbol, n) } else { EarSpin(kind: k).frame(width: 34, height: 30).opacity(on ? 1 : 0.45).accessibilityLabel("\(n) \(on ? "connected" : "disconnected")") }
        case .focus(let n, let s, _): tag(s, n, Theme.accent)
        case .lock(let l): Image(systemName: l ? "lock.fill" : "lock.open.fill").morphs()
        case .event(let title, _): tag("calendar", title, Theme.accent)
        case .heat: tag("thermometer.high", "Hot CPU", Theme.flare)
        case .timerDone: tag("timer", "Time's up", Theme.ember)
        case .mic(let m): tag(m ? "mic.slash.fill" : "mic.fill", "Microphone", m ? Theme.flare : .white)
        case .charged: tag("bolt.fill", "Unplug now", Theme.accent)
        case .message: EmptyView()
        case .converted(let n, let f): tag(f > 0 ? "exclamationmark.circle.fill" : "checkmark.circle.fill", n, f > 0 ? Theme.ember : Theme.accent)
        case .update: tag("arrow.down.circle.fill", "Onset update", Theme.accent)
        case .notice(let i, let a, _, let w): tag(i, a, w ? Theme.flare : Theme.accent)
        }
    }
    @ViewBuilder private var right: some View {
        switch t {
        case .level(_, let v, let m):
            let n = Text("\(Int((v * 100).rounded()))")
            switch look.hud {
            case .sides: HStack(spacing: 6) { Meter(value: m ? 0 : v, tint: .white); if look.hudNumber { n.frame(width: 24, alignment: .trailing) } }
            case .icon: n
            case .bar, .slim: EmptyView()
            }
        case .power(let c, let p): HStack(spacing: 5) { Text("\(p)%"); Image(systemName: c ? "battery.100percent.bolt" : "battery.75percent") }.foregroundStyle(c ? Theme.accent : .white)
        case .lowBattery(let p): Text("\(p)% left").foregroundStyle(Theme.flare)
        case .device(_, _, let b, let on):
            if let b { HStack(spacing: 6) { Meter(value: Double(b) / 100, tint: b <= 20 ? Theme.flare : Theme.accent).frame(width: 36); Text("\(b)%") } }
            else { Text(on ? "Connected" : "Disconnected").foregroundStyle(Theme.dim) }
        case .ears(_, _, let p, let on):
            if !on { Text(look.ears == .icon ? "Disconnected" : "Off").foregroundStyle(Theme.dim) } else if let b = p.lowest { EarRing(value: b, size: 22) } else { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent).accessibilityLabel("Connected") }
        case .focus(_, _, let on): Text(on ? "On" : "Off").foregroundStyle(Theme.dim)
        case .lock, .message: EmptyView()
        case .converted(_, let f): Text(f > 0 ? "\(f) failed" : "Done").foregroundStyle(Theme.dim)
        case .update(let v): Text("\(v) is ready").foregroundStyle(Theme.dim)
        case .notice(_, _, let v, let w): Text(v).foregroundStyle(w ? Theme.flare : Theme.dim)
        case .timerDone(let m): Text(m > 0 ? "\(m) min" : "Done").foregroundStyle(Theme.dim)
        case .mic(let m): Text(m ? "Muted" : "On").foregroundStyle(Theme.dim)
        case .charged(let p): Text("\(p)% charged").foregroundStyle(Theme.accent)
        case .event(_, let m): Text("in \(m) min").foregroundStyle(Theme.dim)
        case .heat(let c): Text(Prefs.shared.temp(c)).foregroundStyle(Theme.flare)
        }
    }
}

/// The song's colors, spread softly behind the panel. A few pixels of the cover stretched wide, which costs far less than a live blur.
struct Glow: View {
    let art: NSImage
    var body: some View {
        Image(nsImage: Self.small(art)).resizable().interpolation(.high).opacity(0.38)
            .mask(LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: UnitPoint(x: 0.62, y: 0.5))).allowsHitTesting(false).accessibilityHidden(true)
    }
    private static var last: (NSImage, NSImage)?
    static func small(_ i: NSImage) -> NSImage { if let l = last, l.0 === i { return l.1 }; let n = i.compact(4); last = (i, n); return n }
}
struct OpenPanel: View {
    @ObservedObject var extras = Tools.shared
    @ObservedObject var model: NotchModel
    @ObservedObject var prefs = Prefs.shared
    let close: () -> Void
    var body: some View {
        let tabs = NotchModel.Tab.shown(prefs.look), half = tabs.count / 2
        VStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(tabs.prefix(half), id: \.self) { TabButton(tab: $0, model: model, tight: tabs.count > 9) }
                Spacer(minLength: model.real ? model.notch.width : 20)
                ForEach(tabs.dropFirst(half), id: \.self) { TabButton(tab: $0, model: model, tight: tabs.count > 9) }
            }.frame(height: max(28, model.notch.height)).padding(.top, 2)
            Group {
                switch model.tab {
                case .now: NowTab()
                case .inbox: InboxTab()
                case .shelf: ShelfTab()
                case .calendar: CalendarTab()
                case .convert: ConvertTab()
                case .timer: TimerTab()
                case .activity: ActivityTab()
                case .power: PowerTab()
                case .tools: ToolsTab(close: close)
                case .agents: AgentsView()
                case .notes: ScratchView(bare: true)
                case .mixer: ScrollView(showsIndicators: false) { MixerList() }
                case .camera: MirrorView().clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.bottom, 16)
        }.onAppear { if !tabs.contains(model.tab) { model.tab = tabs[0] } }
    }
}
struct TabButton: View {
    let tab: NotchModel.Tab; @ObservedObject var model: NotchModel; var tight = false
    @ObservedObject var inbox = Inbox.shared
    var body: some View {
        let on = model.tab == tab
        Button { withAnimation(.easeOut(duration: 0.16)) { model.tab = tab } } label: {
            HStack(spacing: 5) { Image(systemName: tab == .inbox && inbox.unseen > 0 ? "bell.badge.fill" : tab.symbol).frame(width: 16); if on, !tight { Text(tab.title) } }.lineLimit(1).fixedSize().font(.system(size: 11.5, weight: on ? .semibold : .regular)).foregroundStyle(on ? .white : Theme.dim)
                .padding(.horizontal, tight ? 4 : 7).padding(.vertical, 4).background(on ? Theme.faint : .clear, in: Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain).help(tab.title).accessibilityLabel(tab.title).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct NowTab: View {
    @ObservedObject var words = Lyrics.shared
    @ObservedObject var m = Media.shared
    @ObservedObject var cal = CalendarStore.shared
    @ObservedObject var bat = Battery.shared
    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            if let t = m.track {
                HStack(alignment: .top, spacing: 14) {
                    Button { m.openPlayer() } label: { Artwork(size: 104) }.buttonStyle(.plain).help("Open the player").accessibilityLabel("Open the player")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Text(t.artist.isEmpty ? t.album : t.artist).font(.system(size: 12)).foregroundStyle(Theme.dim).lineLimit(1)
                        Spacer(minLength: 6)
                        Scrubber()
                        HStack(spacing: 10) {
                            MediaButton(s: "shuffle", z: 11, t: "Shuffle", tint: Theme.dim) { m.send(.shuffle) }
                            ctl("backward.fill", 14, "Previous track") { m.send(.previous) }
                            ctl(m.playing ? "pause.fill" : "play.fill", 20, m.playing ? "Pause" : "Play") { m.send(.toggle) }
                            ctl("forward.fill", 14, "Next track") { m.send(.next) }
                            MediaButton(s: "repeat", z: 11, t: "Repeat", tint: Theme.dim) { m.send(.repeats) }
                            OutputMenu()
                        }.frame(maxWidth: .infinity).frame(height: 28)
                    }.frame(height: 108)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "music.note").font(.system(size: 20)).foregroundStyle(Theme.accent)
                    Text("Nothing playing").font(.system(size: 14, weight: .semibold))
                    Text("Start something in any app and it shows up here.").font(.system(size: 12)).foregroundStyle(Theme.dim)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            if m.track != nil, !words.lines.isEmpty { LyricsView().frame(width: 200).mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2), .init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)) }
            else { VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(Date.now, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated)).font(.system(size: 12, weight: .semibold))
                    Spacer()
                    if bat.present { HStack(spacing: 4) { Text("\(bat.percent)%"); Image(systemName: bat.symbol).foregroundStyle(bat.tint) }.font(.system(size: 11.5, weight: .medium)).monospacedDigit().help(bat.status) }
                }
                if bat.present { Text(bat.status).font(.system(size: 11)).foregroundStyle(Theme.dim).monospacedDigit().padding(.top, -5) }
                if !cal.authorized {
                    Text("See your next events here.").font(.system(size: 11.5)).foregroundStyle(Theme.dim)
                    Button("Connect Calendar") { cal.ask() }.buttonStyle(Pill())
                } else if cal.items.isEmpty { Text("No more events today or tomorrow.").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }
                else { ForEach(cal.items.prefix(3)) { i in
                    HStack(spacing: 7) {
                        Capsule().fill(i.color).frame(width: 3, height: 24)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(i.title).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
                            Text((Calendar.current.isDateInToday(i.start) ? "" : "Tomorrow ") + i.start.formatted(date: .omitted, time: .shortened)).font(.system(size: 10.5)).foregroundStyle(Theme.dim)
                        }
                        if let u = i.link { Spacer(minLength: 2); Button("Join") { NSWorkspace.shared.open(u) }.buttonStyle(Pill()) }
                    }
                } }
            }.frame(width: 180, alignment: .leading) }
        }
    }
    private func ctl(_ s: String, _ z: CGFloat, _ label: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Image(systemName: s).font(.system(size: z)).frame(width: 30, height: 28).contentShape(Rectangle()).morphs() }
            .buttonStyle(.plain).accessibilityLabel(label)
    }
}
struct Scrubber: View {
    @ObservedObject var m = Media.shared
    @State private var drag: Double?
    private func clock(_ s: Double) -> String { let i = Int(s); return i >= 3600 ? String(format: "%d:%02d:%02d", i / 3600, i / 60 % 60, i % 60) : String(format: "%d:%02d", i / 60, i % 60) }
    var body: some View {
        TimelineView(.periodic(from: .now, by: m.playing ? 0.5 : 60)) { _ in
            let d = m.duration, p = drag ?? m.position
            VStack(spacing: 3) {
                GeometryReader { g in
                    Meter(value: d > 0 ? p / d : 0, tint: m.tint).frame(maxHeight: .infinity).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { if d > 0 { drag = min(1, max(0, $0.location.x / g.size.width)) * d } }
                            .onEnded { _ in if let x = drag { m.seek(x) }; drag = nil })
                }.frame(height: 12)
                HStack { Text(clock(p)); Spacer(); Text(d > 0 ? "-" + clock(max(0, d - p)) : "") }.font(.system(size: 10)).foregroundStyle(Theme.dim).monospacedDigit()
            }
        }
    }
}
struct Pill: ButtonStyle {
    var tint: Color = Theme.accent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 11).padding(.vertical, 5)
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
struct ActivityTab: View {
    @ObservedObject var s = Stats.shared
    @ObservedObject var p = Prefs.shared
    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 9) {
                row("CPU", s.cpu, "\(Int((s.cpu * 100).rounded()))%")
                row("GPU", s.gpu ?? 0, s.gpu.map { "\(Int(($0 * 100).rounded()))%" } ?? "n/a")
                row("Memory", s.memPressure, "\(Int((s.memPressure * 100).rounded()))%")
                HStack(spacing: 14) { Label(rate(s.netIn), systemImage: "arrow.down"); Label(rate(s.netOut), systemImage: "arrow.up"); Spacer() }
                    .font(.system(size: 11)).foregroundStyle(Theme.dim).monospacedDigit().padding(.top, 3)
                HStack(spacing: 14) {
                    if let w = s.watts { Text(String(format: "%.1f W", w)) }
                    ForEach(s.fans) { f in Label("\(Int(f.rpm)) rpm", systemImage: "fan") }
                    Spacer()
                }.font(.system(size: 11)).foregroundStyle(Theme.dim).monospacedDigit()
            }.frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 2) {
                Text("CPU temperature").font(.system(size: 11)).foregroundStyle(Theme.dim)
                Text(s.cpuTemp.map { p.temp($0) } ?? "n/a").font(.system(size: 34, weight: .medium).width(.expanded)).monospacedDigit().foregroundStyle(.white)
                Spark(values: s.tempHistory, range: 30...105, tint: Theme.heat(s.cpuTemp ?? 0)).frame(height: 36)
                HStack { Text("GPU"); Spacer(); Text(s.gpuTemp.map { p.temp($0) } ?? "n/a") }.font(.system(size: 11)).foregroundStyle(Theme.dim).monospacedDigit().padding(.top, 4)
            }.frame(width: 190)
        }
    }
    private func row(_ n: String, _ v: Double, _ t: String) -> some View {
        HStack(spacing: 10) { Text(n).foregroundStyle(Theme.dim).frame(width: 54, alignment: .leading); Meter(value: v, tint: Theme.accent); Text(t).monospacedDigit().frame(width: 38, alignment: .trailing) }.font(.system(size: 12))
    }
}
struct PowerTab: View {
    @ObservedObject var p = Power.shared
    @ObservedObject var bat = Battery.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !bat.devices.isEmpty { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 16) { ForEach(bat.devices) { GadgetTag(g: $0, name: true) } } }.font(.system(size: 11.5, weight: .medium)).frame(height: 16) }
            HStack(spacing: 8) {
                ForEach(Power.Profile.allCases) { x in
                    let on = p.installed && p.profile == x
                    Button { p.apply(x) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack { Image(systemName: x.symbol).foregroundStyle(on ? .black : Theme.accent); Text(x.title).font(.system(size: 13, weight: .semibold)); Spacer(minLength: 0); if on { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) } }
                            Text(x.blurb).font(.system(size: 10.5)).opacity(0.72).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }.padding(10).frame(maxWidth: .infinity, alignment: .leading).frame(height: bat.devices.isEmpty ? 82 : 70).foregroundStyle(on ? .black : .white)
                            .background(on ? Theme.accent : Theme.faint, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(!p.installed || p.busy)
                }
            }
            HStack {
                Toggle("Keep awake", isOn: Binding(get: { p.awake }, set: { p.setAwake($0) })).toggleStyle(.switch).controlSize(.mini).font(.system(size: 12)).tint(Theme.accent)
                Spacer()
                if p.busy { ProgressView().controlSize(.small) }
                else if !p.installed { Text("Needs a one-time setup").font(.system(size: 11)).foregroundStyle(Theme.dim); Button("Set up") { p.install() }.buttonStyle(Pill()) }
                else if let m = p.message { Text(m).font(.system(size: 11)).foregroundStyle(Theme.ember).lineLimit(2) }
            }
        }
    }
}
struct InboxTab: View {
    @ObservedObject var i = Inbox.shared
    @ObservedObject var p = Prefs.shared
    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            Group {
                if !KeyTap.trusted {
                    VStack(alignment: .leading, spacing: 7) { Text("See notifications from every app").font(.system(size: 14, weight: .semibold)); Text("Mail, Messages, WhatsApp and others. Onset needs Accessibility access to read banners as they appear.").font(.system(size: 12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true); Button("Allow access") { KeyTap.ask() }.buttonStyle(Pill()) }
                } else if i.notes.isEmpty { VStack(alignment: .leading, spacing: 4) { Text("Nothing new").font(.system(size: 14, weight: .semibold)); Text("New notifications appear here as they arrive.").font(.system(size: 12)).foregroundStyle(Theme.dim) } }
                else { ScrollView(showsIndicators: false) { LazyVStack(spacing: 4) { ForEach(i.notes) { n in
                    Button { i.open(n) } label: { HStack(spacing: 9) {
                        AppIcon(bundle: n.bundle, size: 24)
                        VStack(alignment: .leading, spacing: 0) { Text(p.messagePreviews ? n.title : n.app).font(.system(size: 12, weight: .medium)); Text(p.messagePreviews ? n.body : "New notification").font(.system(size: 11)).foregroundStyle(Theme.dim) }.lineLimit(1)
                        Spacer(); Text(n.date, style: .time).font(.system(size: 10.5)).foregroundStyle(Theme.dim)
                    }.frame(height: 30).contentShape(Rectangle()) }.buttonStyle(.plain).contextMenu { Button("Mute \(n.app) in Onset") { p.mutedApps.append(n.app); i.notes.removeAll { $0.app == n.app } } }
                } } } }
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text("Unread").font(.system(size: 12, weight: .semibold)); Spacer(); if !i.notes.isEmpty { Button("Clear") { i.notes = [] }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Theme.accent) } }
                if i.badges.isEmpty { Text("No unread badges in the Dock.").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }
                ForEach(i.badges.prefix(4)) { b in Button { if let x = b.path { NSWorkspace.shared.open(URL(fileURLWithPath: x)) } } label: { HStack(spacing: 7) { AppIcon(bundle: nil, path: b.path, size: 18); Text(b.name).lineLimit(1); Spacer(); Text(b.label).monospacedDigit().foregroundStyle(Theme.accent) }.font(.system(size: 12)).contentShape(Rectangle()) }.buttonStyle(.plain) }
            }.frame(width: 170)
        }.onAppear { i.unseen = 0 }.onDisappear { i.unseen = 0 }
    }
}
struct ShelfTab: View {
    @ObservedObject var s = Shelf.shared
    @ObservedObject var c = Clipboard.shared
    @ObservedObject var p = Prefs.shared
    private func link(_ t: String, _ a: @escaping () -> Void) -> some View { Button(t, action: a).buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Theme.accent) }
    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 12) { Text("Files").font(.system(size: 12, weight: .semibold)); Spacer(); link("Add") { s.choose() }; if !s.files.isEmpty { link("AirDrop") { s.airDrop() }; link("Clear") { s.clear() } } }
                if s.files.isEmpty {
                    VStack(spacing: 4) { Image(systemName: "tray.and.arrow.down").font(.system(size: 18)).foregroundStyle(Theme.accent); Text("Drop files here to keep them handy").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                } else { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(s.files, id: \.self) { f in
                    VStack(spacing: 4) { Image(nsImage: NSWorkspace.shared.icon(forFile: f.path)).resizable().frame(width: 46, height: 46); Text(f.lastPathComponent).font(.system(size: 10.5)).lineLimit(1).truncationMode(.middle) }
                        .frame(width: 72, height: 78).padding(4).background(Theme.faint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .onDrag { NSItemProvider(contentsOf: f) ?? NSItemProvider() }.onTapGesture(count: 2) { NSWorkspace.shared.open(f) }
                        .contextMenu { Button("Open") { NSWorkspace.shared.open(f) }; Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([f]) }; Button("Remove from Shelf") { s.remove(f) } }
                } } } }
            }.frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 5) {
                HStack { Text("Clipboard").font(.system(size: 12, weight: .semibold)); Spacer(); if !c.clips.isEmpty { link("Clear") { c.clear() } } }
                if !p.clipboardOn { Text("Keep the last 20 things you copy. Passwords are skipped and nothing is saved to disk.").font(.system(size: 11.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true); Button("Turn on") { p.clipboardOn = true }.buttonStyle(Pill()) }
                else if c.clips.isEmpty { Text("Copy some text and it shows up here.").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }
                else { ScrollView(showsIndicators: false) { LazyVStack(spacing: 3) { ForEach(c.clips) { x in Button { c.copy(x) } label: { Label(x.kind == .files ? x.files.map(\.lastPathComponent).joined(separator: ", ") : x.kind == .picture ? "Picture" : x.line, systemImage: x.kind == .files ? "doc" : x.kind == .picture ? "photo" : "text.alignleft").labelStyle(ClipLabel(plain: x.kind == .text)).font(.system(size: 11.5)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 5).background(Theme.faint, in: RoundedRectangle(cornerRadius: 7)).contentShape(Rectangle()) }.buttonStyle(.plain).help("Copy again") } } } }
            }.frame(width: 230)
        }
    }
}
struct ClipLabel: LabelStyle { let plain: Bool; func makeBody(configuration c: Configuration) -> some View { HStack(spacing: 5) { if !plain { c.icon.foregroundStyle(Theme.accent) }; c.title } } }
struct TimerTab: View {
    @ObservedObject var t = Countdown.shared
    var body: some View {
        if t.active {
            HStack(spacing: 26) {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    ZStack { Circle().stroke(Theme.ember.opacity(0.2), lineWidth: 7); Circle().trim(from: 0, to: max(0.002, 1 - t.progress)).stroke(Theme.ember, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90)); Text(Countdown.clock(t.left)).font(.system(size: 22, weight: .medium)).monospacedDigit() }.frame(width: 104, height: 104)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text(t.paused != nil ? "Paused" : t.stage ?? "Timer running").font(.system(size: 14, weight: .semibold))
                    HStack { Button(t.paused == nil ? "Pause" : "Resume") { t.toggle() }.buttonStyle(Pill()); Button("+1 min") { t.add(60) }.buttonStyle(Pill(tint: .white.opacity(0.85))); if t.stage != nil { Button("Skip") { t.skip() }.buttonStyle(Pill(tint: .white.opacity(0.85))) }; Button("Stop") { t.cancel() }.buttonStyle(Pill(tint: .white.opacity(0.85))) }
                }
                Spacer()
            }.padding(.top, 4)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack { Text("Start a timer").font(.system(size: 14, weight: .semibold)); Spacer(); Button("Focus rounds") { t.startRounds() }.buttonStyle(Pill()).help("Focus and break stretches, one after another") }
                HStack(spacing: 8) { ForEach([1, 5, 10, 25, 50], id: \.self) { m in
                    Button { t.start(Double(m) * 60) } label: { VStack(spacing: 0) { Text("\(m)").font(.system(size: 24, weight: .medium)).monospacedDigit(); Text("min").font(.system(size: 11)).foregroundStyle(Theme.dim) }.frame(maxWidth: .infinity).frame(height: 68).background(Theme.faint, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
                } }
            }
        }
    }
}
struct ToolsTab: View {
    let close: () -> Void
    @ObservedObject var c = Cleaner.shared
    @ObservedObject var s = Switches.shared
    @ObservedObject var p = Power.shared
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                quick("Dark mode", "moon.fill", s.dark) { s.setDark(!s.dark) }
                quick("Mute mic", "mic.slash.fill", s.micMuted) { s.toggleMic() }
                quick("Keep awake", "cup.and.saucer.fill", p.awake) { p.setAwake(!p.awake) }
                quick("Screenshot", "camera.viewfinder", false) { close(); s.screenshot() }
                quick("Display off", "display", false) { s.displayOff() }
            }
            HStack(spacing: 8) {
                tool("Clean this Mac", "sparkles", .cleaner); tool("Uninstall apps", "xmark.bin", .uninstaller); tool("Settings", "slider.horizontal.3", .settings)
                Button { close(); Launcher.shared.show() } label: { HStack(spacing: 8) { Image(systemName: "square.grid.3x3").foregroundStyle(Theme.accent); Text("Launcher").font(.system(size: 12.5, weight: .medium)); Spacer(minLength: 0) }.padding(.horizontal, 12).frame(maxWidth: .infinity).frame(height: 42).background(Theme.faint, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
            }
        }.onAppear { s.refresh() }
    }
    private func quick(_ t: String, _ i: String, _ on: Bool, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { VStack(spacing: 5) { Image(systemName: i).font(.system(size: 16)).frame(height: 20); Text(t).font(.system(size: 11)) }.foregroundStyle(on ? .black : .white).frame(maxWidth: .infinity).frame(height: 62).background(on ? Theme.accent : Theme.faint, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func tool(_ t: String, _ i: String, _ g: Page) -> some View {
        Button { close(); MainWindow.shared.show(g) } label: { HStack(spacing: 8) { Image(systemName: i).foregroundStyle(Theme.accent); Text(t).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 0) }.padding(.horizontal, 12).frame(maxWidth: .infinity).frame(height: 42).background(Theme.faint, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}
