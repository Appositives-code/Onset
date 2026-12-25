import AppKit
import AVFoundation
import Combine
import SwiftUI
import Vision

/// The path the sun takes over Onset's horizon. It stands for the day in the weather, and for a song on the Lock Screen.
struct SunArc: View {
    /// From 0 at the left to 1 at the right. Nothing leaves the sky empty.
    let along: Double?
    var warm = Theme.ember, cool = Theme.accent, line: CGFloat = 2.5, sun: CGFloat = 13
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, base = g.size.height - 1, top = sun / 2 + 1
            let at = { (x: Double) in CGPoint(x: w * CGFloat(x), y: base - (base - top) * CGFloat(sin(x * .pi))) }
            let path = { (end: Double) in Path { p in p.move(to: at(0)); for i in 1...48 { p.addLine(to: at(end * Double(i) / 48)) } } }
            path(1).stroke(.white.opacity(0.2), style: StrokeStyle(lineWidth: line * 0.8, lineCap: .round, dash: [1, 5]))
            Rectangle().fill(.white.opacity(0.24)).frame(width: w, height: 1).position(x: w / 2, y: base)
            if let k = along.map({ min(1, max(0, $0)) }) {
                path(k).stroke(LinearGradient(colors: [cool, warm], startPoint: .leading, endPoint: UnitPoint(x: max(0.05, k), y: 0.5)), style: StrokeStyle(lineWidth: line, lineCap: .round))
                Circle().fill(warm).frame(width: sun, height: sun).shadow(color: warm.opacity(0.85), radius: sun * 0.7).position(at(k))
            }
        }
    }
}

enum ClockFace: String, Codable, CaseIterable, Identifiable {
    case wide, round, serif, fixed
    var id: String { rawValue }
    var title: String { ["wide": "Wide", "round": "Round", "serif": "Serif", "fixed": "Typewriter"][rawValue]! }
    func font(_ z: CGFloat) -> Font {
        switch self {
        case .wide: return .system(size: z, weight: .semibold).width(.expanded)
        case .round: return .system(size: z, weight: .semibold, design: .rounded)
        case .serif: return .system(size: z, weight: .medium, design: .serif)
        case .fixed: return .system(size: z * 0.92, weight: .medium, design: .monospaced)
        }
    }
}

/// Where things go on the Lock Screen, measured on a display 1117 points tall and scaled to the real one.
enum LockPlan {
    /// How far down the scene reaches. Below that the password field stays as macOS draws it.
    static let reach = 0.8
    static let clock = 62.0, cover = 256.0, side = 236.0, player = 512.0, playerHeight = 164.0, words = 694.0
    static func scale(_ height: CGFloat) -> CGFloat { min(1.3, max(0.62, height / 1117)) }
    /// Where the clock's numbers fall on a cover that fills the scene, from 0 to 1 and from the top left.
    static func numbers(_ s: CGSize) -> CGRect {
        let k = scale(s.height), tall = s.height * reach, side = max(s.width, tall), left = (side - s.width) / 2, top = (side - tall) / 2, w = min(s.width, 520 * k)
        return CGRect(x: (left + (s.width - w) / 2) / side, y: (top + (clock + 30) * k) / side, width: w / side, height: 100 * k / side)
    }
}

/// The people or things on a cover, cut out so they can stand in front of the clock. macOS does the cutting, on this Mac.
final class Standout: ObservableObject {
    static let shared = Standout()
    @Published private(set) var image: NSImage?
    private weak var of: NSImage?
    func want(_ i: NSImage?, clock r: CGRect) {
        guard of !== i else { return }; of = i; image = nil; guard let i, let c = i.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        DispatchQueue.global(qos: .utility).async { let n = Self.cut(c, clock: r); DispatchQueue.main.async { if self.of === i { withAnimation(.easeOut(duration: 0.4)) { self.image = n } } } }
    }
    static func cut(_ c: CGImage, clock r: CGRect) -> NSImage? {
        let q = VNGenerateForegroundInstanceMaskRequest(), h = VNImageRequestHandler(cgImage: c)
        guard (try? h.perform([q])) != nil, let o = q.results?.first, !o.allInstances.isEmpty, let m = try? o.generateScaledMaskForImage(forInstances: o.allInstances, from: h), hides(m, r) else { return nil }
        let mask = CIImage(cvPixelBuffer: m), pic = CIImage(cgImage: c), f = CIFilter(name: "CIBlendWithMask", parameters: [kCIInputImageKey: pic, kCIInputMaskImageKey: mask, kCIInputBackgroundImageKey: CIImage.empty()])
        guard let out = f?.outputImage, let g = CIContext().createCGImage(out, from: pic.extent) else { return nil }
        return NSImage(cgImage: g, size: NSSize(width: g.width, height: g.height))
    }
    /// Only when it touches the clock and still leaves the time easy to read.
    static func fits(_ share: Double) -> Bool { share > 0.02 && share < 0.38 }
    private static func hides(_ m: CVPixelBuffer, _ r: CGRect) -> Bool {
        CVPixelBufferLockBaseAddress(m, .readOnly); defer { CVPixelBufferUnlockBaseAddress(m, .readOnly) }
        guard CVPixelBufferGetPixelFormatType(m) == kCVPixelFormatType_OneComponent32Float, let b = CVPixelBufferGetBaseAddress(m) else { return false }
        let w = CVPixelBufferGetWidth(m), h = CVPixelBufferGetHeight(m), row = CVPixelBufferGetBytesPerRow(m); var hit = 0, all = 0
        for y in stride(from: max(0, Int(r.minY * CGFloat(h))), to: min(h, Int(r.maxY * CGFloat(h))), by: 3) { let l = (b + y * row).assumingMemoryBound(to: Float.self); for x in stride(from: max(0, Int(r.minX * CGFloat(w))), to: min(w, Int(r.maxX * CGFloat(w))), by: 3) { all += 1; if l[x] > 0.5 { hit += 1 } } }
        return all > 0 && fits(Double(hit) / Double(all))
    }
}

/// Everything on the Lock Screen that isn't a button. The cover's colors fill the sky, and the clock is lit from below like something at sunrise.
struct LockSky: View {
    let size: CGSize
    @ObservedObject var m = Media.shared
    @ObservedObject var b = Battery.shared
    @ObservedObject var w = Weather.shared
    @ObservedObject var cal = CalendarStore.shared
    @ObservedObject var t = Countdown.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var cut = Standout.shared
    @ObservedObject var alive = MovingCovers.shared
    @State private var up = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    private var full: Bool { p.lock.full && m.art != nil }
    private var moves: Bool { alive.on && !alive.still }
    /// Apple's moving cover is on show, and nothing can stand in front of the clock then.
    private var film: Bool { moves && alive.player != nil }
    /// The whole scene. When it drifts, the cover and what is cut out of it drift together.
    @ViewBuilder private func still(_ i: NSImage, _ v: AVPlayer? = nil) -> some View { if moves { LiveCover(image: i, player: v, moving: m.playing, reach: 0.8) } else { Image(nsImage: i).resizable().interpolation(.high).aspectRatio(contentMode: .fill) } }
    var body: some View {
        let k = LockPlan.scale(size.height), tall = size.height * LockPlan.reach
        ZStack(alignment: .top) {
            sky.frame(width: size.width, height: tall).mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.84), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            clock(k).padding(.top, LockPlan.clock * k)
            if full, p.lock.depth, !film, let i = cut.image { still(i).frame(width: size.width, height: tall).clipped().mask(LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 0.72)], startPoint: .top, endPoint: .bottom)).transition(.opacity).allowsHitTesting(false) }
            status.font(.system(size: 15 * k, weight: .medium)).padding(.top, (LockPlan.clock + 158) * k)
            if !full { cover(LockPlan.side * k).padding(.top, LockPlan.cover * k) }
            if p.lock.words { SungLines(size: 23 * k).frame(width: min(size.width - 80, 760 * k)).padding(.top, LockPlan.words * k) }
        }.frame(width: size.width, height: tall, alignment: .top).foregroundStyle(.white).environment(\.colorScheme, .dark)
            .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.9)) { up = true }; alive.want(true) }.onDisappear { alive.want(false) }
            .onReceive(m.$art) { a in if p.lock.full, p.lock.depth { cut.want(a, clock: LockPlan.numbers(size)) } }
    }
    private func clock(_ k: CGFloat) -> some View {
                TimelineView(.everyMinute) { c in
                    VStack(spacing: -4 * k) {
                        Text(c.date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: 21 * k, weight: .semibold)).opacity(0.9)
                        Text(c.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute()).font(p.lock.face.font(112 * k)).monospacedDigit()
                            .foregroundStyle(LinearGradient(stops: [.init(color: .white, location: 0.25), .init(color: m.tint, location: 1)], startPoint: .top, endPoint: .bottom))
                    }
                }
    }
    private var sky: some View {
        ZStack {
            Color.black
            if full, let a = m.art { still(a, alive.player).frame(width: size.width, height: size.height * LockPlan.reach).clipped().opacity(up ? 1 : 0) } else if p.look.coverGlow, let a = m.art { Image(nsImage: Self.few(a)).resizable().interpolation(.high).opacity(up ? 0.85 : 0) }
            LinearGradient(colors: [.black.opacity(0.42), .black.opacity(full ? 0.08 : 0.2), .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
            if !full, p.look.coverGlow { EllipticalGradient(colors: [m.tint.opacity(0.5), m.tint.opacity(0)], center: UnitPoint(x: 0.5, y: 0.66), startRadiusFraction: 0, endRadiusFraction: 0.42).opacity(up ? 1 : 0) }
        }
    }
    @ViewBuilder private func cover(_ z: CGFloat) -> some View {
        if let a = m.art {
            Group { if moves { LiveCover(image: alive.layers?.back ?? a, front: alive.layers?.front, player: alive.player, moving: m.playing) } else { Image(nsImage: a).resizable().aspectRatio(contentMode: .fill) } }.frame(width: z, height: z).clipShape(RoundedRectangle(cornerRadius: z * 0.1, style: .continuous))
                .shadow(color: .black.opacity(0.45), radius: 26, y: 14).scaleEffect(m.playing ? 1 : 0.94).animation(.spring(response: 0.5, dampingFraction: 0.9), value: m.playing)
                .offset(y: up ? 0 : z * 0.35).opacity(up ? 1 : 0).accessibilityLabel("Cover of \(m.track?.album ?? "this album")")
        }
    }
    @ViewBuilder private var status: some View {
        HStack(spacing: 20) {
            if p.lock.weather, let r = w.report { item(Weather.symbol(r.code, day: r.day), Weather.temp(r.celsius)) }
            if p.lock.battery, b.present { item(b.symbol, "\(b.percent)%") }
            if p.lock.battery, let d = b.devices.first { item(d.symbol, "\(d.percent)%") }
            if t.active { TimelineView(.periodic(from: .now, by: 1)) { _ in item("timer", Countdown.clock(t.left)) } }
            if p.lock.calendar, let i = cal.items.first { item("calendar", "\(i.title) at \(i.start.formatted(date: .omitted, time: .shortened))") }
        }.monospacedDigit().lineLimit(1)
    }
    private func item(_ s: String, _ v: String) -> some View { HStack(spacing: 6) { Image(systemName: s); Text(v) }.accessibilityElement(children: .combine) }
    /// Looks like a deep blur of the cover, and costs almost nothing after the first time.
    private static var last: (NSImage, NSImage)?
    static func few(_ i: NSImage) -> NSImage { if let l = last, l.0 === i { return l.1 }; let n = i.soft(); last = (i, n); return n }
}

/// The line being sung fills in from left to right, with the next one waiting under it.
struct SungLines: View {
    let size: CGFloat
    @ObservedObject var l = Lyrics.shared
    @ObservedObject var m = Media.shared
    var body: some View {
        if let i = l.now, l.lines.indices.contains(i), !l.lines[i].text.isEmpty {
            let start = l.lines[i].at, next = l.lines.indices.contains(i + 1) ? l.lines[i + 1] : nil
            VStack(spacing: size * 0.3) {
                TimelineView(.periodic(from: .now, by: m.playing ? 0.08 : 60)) { _ in Sweep(text: l.lines[i].text, share: l.lines[i].words.isEmpty ? Self.share(m.position + l.shift, start, next?.at) : Double(l.lines[i].sung(l.position, next: next?.at)) / Double(max(1, l.lines[i].text.count)), size: size) }
                Text(next?.text ?? " ").font(.system(size: size * 0.72, weight: .medium)).opacity(0.45).lineLimit(1).minimumScaleFactor(0.6)
            }.id(i).transition(.opacity)
        }
    }
    /// Lines come with a start time only, so the end is taken from the next line and long pauses are left out.
    static func share(_ now: Double, _ start: Double, _ next: Double?) -> Double {
        let long = min(6, max(0.6, ((next ?? start + 4) - start) * 0.92)); return min(1, max(0, (now - start) / long))
    }
}
struct Sweep: View {
    let text: String, share: Double, size: CGFloat
    var body: some View {
        let t = Text(text).font(.system(size: size, weight: .bold)).lineLimit(1).minimumScaleFactor(0.5)
        t.opacity(0.35).overlay { t.mask(alignment: .leading) { GeometryReader { g in Rectangle().frame(width: g.size.width * share) } } }.accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}

/// The controls on the Lock Screen. The song's progress is the sun, and dragging it moves through the song.
struct LockPlayer: View {
    @ObservedObject var m = Media.shared
    @ObservedObject var p = Prefs.shared
    @State private var drag: Double?
    var body: some View {
        let s = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(spacing: 12) {
            TimelineView(.periodic(from: .now, by: m.playing ? 0.5 : 60)) { _ in
                let d = m.duration, k = drag ?? (d > 0 ? m.position / d : 0)
                VStack(spacing: 5) {
                    GeometryReader { g in
                        SunArc(along: d > 0 ? k : nil, cool: m.tint, sun: drag == nil ? 14 : 18).contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0).onChanged { if d > 0 { drag = min(1, max(0, $0.location.x / g.size.width)) } }.onEnded { _ in if let x = drag { m.seek(x * d) }; drag = nil })
                    }.frame(height: 42)
                    HStack { Text(Stopwatch.clock(k * d)); Spacer(); Text(d > 0 ? "-" + Stopwatch.clock(d - k * d) : "") }.font(.system(size: 11, weight: .medium)).opacity(0.7).monospacedDigit()
                }
            }.accessibilityElement(children: .ignore).accessibilityLabel("Progress")
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) { Text(m.track?.title ?? "").font(.system(size: 15, weight: .semibold)); Text(m.track.map { $0.artist.isEmpty ? $0.album : $0.artist } ?? "").font(.system(size: 12.5)).foregroundStyle(Theme.dim) }.lineLimit(1)
                Spacer(minLength: 6)
                HStack(spacing: 16) {
                    MediaButton(s: "backward.fill", z: 17, t: "Previous track") { m.send(.previous) }
                    MediaButton(s: m.playing ? "pause.fill" : "play.fill", z: 26, t: m.playing ? "Pause" : "Play") { m.send(.toggle) }
                    MediaButton(s: "forward.fill", z: 17, t: "Next track") { m.send(.next) }
                }
            }.padding(.horizontal, 18).frame(height: 68).background { SkinFill(skin: p.lock.skin, corner: 24).clipShape(s) }.overlay(s.strokeBorder(.white.opacity(0.16), lineWidth: 1))
        }.foregroundStyle(.white).environment(\.colorScheme, .dark)
    }
}

/// Puts the cards, or the whole scene, on the Lock Screen and takes them away again. Event names stay hidden unless chosen in Settings.
final class LockCards {
    static let shared = LockCards()
    private var panel: NSPanel?, sky: NSPanel?, scene = false, watch: AnyCancellable?
    var window: NSWindow? { panel }
    private var on: Bool { let l = Prefs.shared.lock; return Prefs.shared.lockScreen && l.on && (l.media || l.battery || l.calendar || l.clock) }
    /// Starts with a song that is playing, and stays while it is paused so it can be started again.
    private var wanted: Bool { let l = Prefs.shared.lock, m = Media.shared; return l.scene && l.media && m.track != nil && m.art != nil && (m.playing || scene) }
    func show() {
        end(); guard on else { return }; scene = false; scene = wanted; make()
        watch = Media.shared.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in guard let self, self.wanted != self.scene else { return }; self.scene = self.wanted; self.make() }
    }
    private func make() {
        guard let s = NSScreen.main else { return }; let old = [panel, sky], f = s.frame, l = Prefs.shared.lock; panel = nil; sky = nil
        if scene {
            let k = LockPlan.scale(f.height), tall = f.height * LockPlan.reach, wide = 430 * k, high = max(150, LockPlan.playerHeight * k)
            sky = board(NSRect(x: f.minX, y: f.maxY - tall, width: f.width, height: tall), 1, LockSky(size: f.size)); sky?.ignoresMouseEvents = true
            panel = board(NSRect(x: f.midX - wide / 2, y: f.maxY - LockPlan.player * k - high, width: wide, height: high), 2, LockPlayer().padding(.horizontal, 4))
        } else { panel = board(NSRect(x: f.midX - 190, y: f.minY + f.height * CGFloat(min(0.6, max(0.05, l.height))), width: 380, height: 260), 2, LockView()) }
        old.forEach { $0?.orderOut(nil); $0?.close() }
    }
    private func board<V: View>(_ r: NSRect, _ above: Int, _ v: V) -> NSPanel? {
        let w = NotchPanel(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + above)
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]; w.contentView = NotchHost(rootView: v); w.setFrame(r, display: true); w.orderFrontRegardless()
        guard onset_raise_above_lock(Int32(w.windowNumber)) || NotchController.showEverywhere else { w.close(); return nil }
        return w
    }
    /// Fades away as the desktop comes back.
    func hide() {
        watch = nil; let gone = [panel, sky].compactMap { $0 }; panel = nil; sky = nil; scene = false; guard !gone.isEmpty else { return }
        gone.forEach { $0.ignoresMouseEvents = true }
        NSAnimationContext.runAnimationGroup({ c in c.duration = 0.28; gone.forEach { $0.animator().alphaValue = 0 } }, completionHandler: { gone.forEach { $0.orderOut(nil); $0.close() } })
    }
    private func end() { watch = nil; [panel, sky].forEach { $0?.orderOut(nil); $0?.close() }; panel = nil; sky = nil }
}
