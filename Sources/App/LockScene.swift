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
/// The song stands in one column under the clock, as on a phone, with its words in a slim column beside it.
enum LockPlan {
    /// How far down it all reaches. Below that the password field stays as macOS draws it.
    static let reach = 0.8
    static let clock = 62.0, top = 258.0, cover = 384.0, gap = 16.0, playerHeight = 162.0, wide = 416.0, thumb = 76.0, card = 222.0, words = 430.0, aside = 48.0
    /// With the words under it, the cover makes room for three lines and the player stays where it is.
    static let less = 236.0, lines = 134.0
    static var player: Double { top + cover + gap }
    /// The player holds a small cover of its own when there is no large one, and is taller then.
    static func box(big: Bool) -> (y: Double, height: Double) { big ? (player, playerHeight) : (player - 34, card) }
    static func scale(_ height: CGFloat) -> CGFloat { min(1.3, max(0.62, height / 1117)) }
    /// The room for the words beside the song, never more than a third of the display.
    static func words(_ s: CGSize) -> CGRect {
        let k = scale(s.height), x = s.width / 2 + (wide / 2 + aside) * k, w = min(words * k, s.width - x - 40 * k)
        return CGRect(x: x, y: top * k, width: max(0, w), height: (cover + gap + playerHeight) * k)
    }
    /// The room for the words between the cover and the player. Without a large cover they stand right above the player.
    static func under(_ s: CGSize, big: Bool) -> CGRect {
        let k = scale(s.height), h = big ? lines : 210, w = min(s.width - 80 * k, 560 * k)
        return CGRect(x: (s.width - w) / 2, y: (box(big: big).y - gap / 2 - h) * k, width: w, height: h * k)
    }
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

/// The date and the time, for when something of Onset's lies over the ones macOS draws.
struct LockClock: View {
    let k: CGFloat
    @ObservedObject var p = Prefs.shared
    var body: some View {
        TimelineView(.everyMinute) { c in
            VStack(spacing: -4 * k) {
                Text(c.date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: 21 * k, weight: .semibold)).opacity(0.92)
                Text(c.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute()).font(p.lock.face.font(112 * k)).monospacedDigit()
            }.foregroundStyle(.white).shadow(color: .black.opacity(0.22), radius: 14 * k, y: 2)
        }
    }
}

/// The song on the Lock Screen: the cover, a glass player under it and the words beside them. Your wallpaper stays clear around it.
struct LockScene: View {
    let size: CGSize
    @ObservedObject var m = Media.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var l = Lyrics.shared
    @ObservedObject var cut = Standout.shared
    @ObservedObject var alive = MovingCovers.shared
    @State private var up = Island.calm
    private var full: Bool { p.lock.fill && m.art != nil }
    private var moves: Bool { alive.on && !alive.still }
    /// Apple's moving cover is on show, and nothing can stand in front of the clock then.
    private var film: Bool { moves && alive.player != nil }
    var body: some View {
        let k = LockPlan.scale(size.height), tall = size.height * LockPlan.reach, under = p.lock.under, big = p.lock.big && !full && m.art != nil, w = under ? LockPlan.under(size, big: big) : LockPlan.words(size)
        // Without words the cover keeps its full size.
        let less = under && p.lock.words && !l.lines.isEmpty
        ZStack(alignment: .top) {
            if full, let a = m.art {
                still(a, alive.player).frame(width: size.width, height: tall).clipped().mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.84), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)).opacity(up ? 1 : 0)
                LockClock(k: k).padding(.top, LockPlan.clock * k)
                if p.lock.depth, !film, let i = cut.image { still(i).frame(width: size.width, height: tall).clipped().mask(LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 0.72)], startPoint: .top, endPoint: .bottom)).transition(.opacity).allowsHitTesting(false) }
            }
            LockSong(k: k, big: big, side: less ? LockPlan.less : LockPlan.cover).padding(.top, LockPlan.top * k).offset(y: up ? 0 : 36 * k).opacity(up ? 1 : 0)
            if p.lock.words, w.width > 200 { SungColumn(size: (under ? 25 : 32) * k, height: w.height, middle: under, after: under ? big ? 1 : 3 : 8).frame(width: w.width, height: w.height).position(x: w.midX, y: w.midY) }
        }.frame(width: size.width, height: tall, alignment: .top).foregroundStyle(.white).environment(\.colorScheme, .dark)
            .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.9)) { up = true }; alive.want(true); Outputs.shared.refresh() }.onDisappear { alive.want(false) }
            .onReceive(m.$art) { a in if p.lock.fill, p.lock.depth { cut.want(a, clock: LockPlan.numbers(size)) } }
    }
    /// When the cover drifts, what is cut out of it drifts with it.
    @ViewBuilder private func still(_ i: NSImage, _ v: AVPlayer? = nil) -> some View { if moves { LiveCover(image: i, player: v, moving: m.playing, reach: 0.8) } else { Image(nsImage: i).resizable().interpolation(.high).aspectRatio(contentMode: .fill) } }
}

/// The cover and the player as one piece. A click on the cover tucks it into the player, and another brings it back.
struct LockSong: View {
    let k: CGFloat, big: Bool; var side = LockPlan.cover
    @ObservedObject var m = Media.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var alive = MovingCovers.shared
    private var moves: Bool { alive.on && !alive.still }
    var body: some View {
        let wide = LockPlan.wide * k, cover = side * k, small = LockPlan.thumb * k, box = LockPlan.box(big: big), down = (box.y - LockPlan.top) * k, z = big ? cover : small
        ZStack(alignment: .topLeading) {
            LockPlayer(k: k, big: big).frame(width: wide, height: box.height * k).offset(y: down)
            if let a = m.art {
                Button { if !p.lock.fill { withAnimation(Island.calm ? .easeOut(duration: 0.15) : .spring(response: 0.46, dampingFraction: 0.86)) { p.lock.big.toggle() } } } label: {
                    Group { if moves, big { LiveCover(image: alive.layers?.back ?? a, front: alive.layers?.front, player: alive.player, moving: m.playing) } else { Image(nsImage: a).resizable().interpolation(.high).aspectRatio(contentMode: .fill) } }
                        .frame(width: z, height: z).clipShape(RoundedRectangle(cornerRadius: big ? 14 * k : 18 * k, style: .continuous)).contentShape(Rectangle())
                }.buttonStyle(.plain).shadow(color: .black.opacity(big ? 0.34 : 0.16), radius: big ? 24 * k : 6, y: big ? 12 * k : 2)
                    .scaleEffect(m.playing || !big ? 1 : 0.94).animation(.spring(response: 0.5, dampingFraction: 0.8), value: m.playing)
                    .offset(x: big ? (wide - cover) / 2 : 24 * k, y: big ? 0 : down + 24 * k).accessibilityLabel("Cover of \(m.track?.album ?? "this album")").help(big ? "Make the cover small" : "Make the cover large")
                    .animation(Island.calm ? nil : .spring(response: 0.46, dampingFraction: 0.86), value: side)
            }
        }.frame(width: wide, height: down + box.height * k, alignment: .topLeading)
    }
}

/// The words, large, with the line being sung at the top and those to come under it. A click on a line goes there.
struct SungColumn: View {
    let size: CGFloat, height: CGFloat; var middle = false, after = 8
    @ObservedObject var l = Lyrics.shared
    @ObservedObject var m = Media.shared
    /// The lines on show: the one before, the one being sung, and as many after it as could fit.
    static func span(_ now: Int?, _ count: Int, after: Int = 8) -> Range<Int> { let i = now ?? 0; return max(0, i - 1)..<max(0, min(count, i + after + 1)) }
    var body: some View {
        if !l.lines.isEmpty {
            let now = l.now, r = Self.span(now, l.lines.count, after: after)
            VStack(alignment: middle ? .center : .leading, spacing: size * (middle ? 0.36 : 0.52)) {
                ForEach(Array(r), id: \.self) { i in
                    let on = i == now, x = l.lines[i], far = Double(max(0, i - (now ?? -1) - 1))
                    Button { m.seek(max(0, x.at - l.shift)) } label: {
                        Group { if on, !x.text.isEmpty { SungLine(l: x, next: l.lines.indices.contains(i + 1) ? l.lines[i + 1].at : nil) } else { Text(x.text.isEmpty ? "♪" : x.text) } }
                            .font(.system(size: size, weight: .bold)).lineSpacing(size * 0.06).multilineTextAlignment(middle ? .center : .leading).fixedSize(horizontal: false, vertical: true)
                            .scaleEffect(on ? 1 : 0.95, anchor: middle ? .center : .leading).opacity(on ? 1 : i < (now ?? 0) ? 0.28 : max(0.24, 0.55 - far * 0.05)).frame(maxWidth: .infinity, alignment: middle ? .center : .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).transition(.opacity)
                        // Each line leaves a moment after the one above it.
                        .animation(Island.calm ? .easeOut(duration: 0.2) : .spring(response: 0.6, dampingFraction: 0.88).delay(min(0.24, Double(max(0, i - (now ?? 0))) * 0.035)), value: now)
                }
            }.shadow(color: .black.opacity(0.3), radius: 8, y: 1).padding(.top, size * (middle ? 0.2 : 0.4)).frame(height: height, alignment: .top).clipped()
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.05), .init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        }
    }
}
/// The line being sung, filling in as it goes. The edge of the light is a few letters wide, so it glides.
struct SungLine: View {
    let l: Lyric, next: Double?
    @ObservedObject var m = Media.shared
    var body: some View {
        TimelineView(.periodic(from: .now, by: m.playing ? 0.06 : 60)) { _ in
            let c = Array(l.text), n = min(c.count, l.sung(Lyrics.shared.position, next: next)), soft = [0.85, 0.7, 0.58].enumerated().map { j, a in n + j < c.count ? Text(String(c[n + j])).foregroundColor(.white.opacity(a)) : Text("") }
            Text(String(c[..<n])) + soft[0] + soft[1] + soft[2] + Text(String(c[min(c.count, n + 3)...])).foregroundColor(.white.opacity(0.45))
        }.accessibilityElement(children: .ignore).accessibilityLabel(l.text)
    }
}

/// The player: the song, where it is, the controls, and where the sound goes, on clear glass.
struct LockPlayer: View {
    let k: CGFloat, big: Bool
    @ObservedObject var m = Media.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var o = Outputs.shared
    @State private var drag: Double?
    /// The places the sound can go are listed in the player itself, because menus don't open on the Lock Screen.
    @State var places = false
    private func clock(_ s: Double) -> String { Stopwatch.clock(max(0, s)) }
    var body: some View {
        Group { if places { list.transition(.opacity) } else { song.transition(.opacity) } }
            .padding(.horizontal, (big ? 20 : 24) * k).padding(.top, (big ? 15 : 24) * k).padding(.bottom, (big ? 13 : 18) * k).frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(.white).shadow(color: .black.opacity(0.22), radius: 5 * k, y: 1).liquid(RoundedRectangle(cornerRadius: 38 * k, style: .continuous), kind: p.lock.glass, round: 38 * k).environment(\.colorScheme, .dark)
    }
    private var song: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: big ? .center : .leading, spacing: 1) {
                    Text(m.track?.title ?? "").font(.system(size: 16.5 * k, weight: .semibold))
                    Text(m.track.map { $0.artist.isEmpty ? $0.album : $0.artist } ?? "").font(.system(size: 14.5 * k)).opacity(0.78)
                }.lineLimit(1).truncationMode(.tail).padding(.leading, (big ? 34 : LockPlan.thumb + 24) * k).padding(.trailing, 34 * k).padding(.bottom, big ? 0 : 3 * k).frame(maxWidth: .infinity, minHeight: (big ? 54 : LockPlan.thumb) * k, maxHeight: (big ? 54 : LockPlan.thumb) * k, alignment: big ? .center : .bottomLeading)
                Wave(on: m.playing, tint: .white.opacity(0.85)).scaleEffect(k * (big ? 1 : 1.15)).padding(.top, (big ? 5 : 22) * k)
            }
            Spacer(minLength: 0)
            TimelineView(.periodic(from: .now, by: m.playing ? 0.5 : 60)) { _ in
                let d = m.duration, at = drag ?? (d > 0 ? m.position / d : 0)
                HStack(spacing: 10 * k) {
                    Text(clock(at * d)).frame(minWidth: 32 * k, alignment: .leading)
                    GeometryReader { g in
                        Meter(value: at, tint: .white, height: (drag == nil ? 7 : 11) * k).frame(maxHeight: .infinity).contentShape(Rectangle()).animation(.spring(response: 0.25, dampingFraction: 0.8), value: drag == nil)
                            .gesture(DragGesture(minimumDistance: 0).onChanged { if d > 0 { drag = min(1, max(0, $0.location.x / g.size.width)) } }.onEnded { _ in if let x = drag { m.seek(x * d) }; drag = nil })
                    }.frame(height: 18 * k)
                    Text(d > 0 ? "-" + clock(d - at * d) : "").frame(minWidth: 36 * k, alignment: .trailing)
                }.font(.system(size: 11.5 * k, weight: .medium)).monospacedDigit().opacity(0.85)
            }.accessibilityElement(children: .ignore).accessibilityLabel("Progress")
            Spacer(minLength: 0)
            ZStack {
                HStack(spacing: 40 * k) {
                    key("backward.fill", 23, "Previous track") { m.send(.previous) }
                    key(m.playing ? "pause.fill" : "play.fill", 34, m.playing ? "Pause" : "Play") { m.send(.toggle) }
                    key("forward.fill", 23, "Next track") { m.send(.next) }
                }
                HStack { key("shuffle", 16, "Shuffle") { m.send(.shuffle) }.opacity(0.7); Spacer(); key(o.list.first { $0.id == o.current }?.symbol ?? "airplayaudio", 17, "Where the sound goes") { o.refresh(); turn(true) }.opacity(0.85) }
            }.frame(height: 40 * k)
        }
    }
    private var list: some View {
        VStack(spacing: 6 * k) {
            HStack { Text("Play on").font(.system(size: 14 * k, weight: .semibold)); Spacer(); key("xmark", 12, "Back to the song") { turn(false) }.frame(height: 20 * k) }
            ScrollView(showsIndicators: false) { VStack(spacing: 4 * k) { ForEach(o.list) { d in
                Button { o.use(d); turn(false) } label: { HStack(spacing: 10 * k) { Image(systemName: d.symbol).frame(width: 22 * k); Text(d.name).lineLimit(1); Spacer(); if d.id == o.current { Image(systemName: "checkmark") } }.font(.system(size: 13.5 * k, weight: .medium)).padding(.horizontal, 10 * k).frame(height: 30 * k).background(.white.opacity(d.id == o.current ? 0.2 : 0.08), in: RoundedRectangle(cornerRadius: 10 * k, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
            } } }
        }
    }
    private func turn(_ on: Bool) { withAnimation(.easeOut(duration: 0.18)) { places = on } }
    private func key(_ s: String, _ z: CGFloat, _ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Image(systemName: s).font(.system(size: z * k)).frame(width: 44 * k, height: 40 * k).contentShape(Rectangle()).morphs() }.buttonStyle(Press()).accessibilityLabel(t) }
}

/// Puts the song on the Lock Screen and takes it away again. With nothing playing, the Lock Screen is left as macOS draws it.
final class LockCards {
    static let shared = LockCards()
    private var panel: NSPanel?, scene = false, watch: AnyCancellable?
    var window: NSWindow? { panel }
    private var on: Bool { let l = Prefs.shared.lock; return Prefs.shared.lockScreen && l.on }
    /// Starts with a song that is playing, and stays while it is paused so it can be started again.
    private var wanted: Bool { let m = Media.shared; return m.track != nil && (m.playing || scene) }
    func show() {
        end(); guard on else { return }; scene = false; scene = wanted; make()
        watch = Media.shared.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in guard let self, self.wanted != self.scene else { return }; self.scene = self.wanted; self.make() }
    }
    private func make() {
        guard let s = NSScreen.main else { return }; let old = panel, f = s.frame; panel = nil
        if scene {
            // One window for all of it, so the cover, the player and the words move together. Where it is empty, clicks go through.
            let tall = f.height * LockPlan.reach; panel = board(NSRect(x: f.minX, y: f.maxY - tall, width: f.width, height: tall), 2, LockScene(size: f.size))
        }
        old?.orderOut(nil); old?.close()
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
        watch = nil; let gone = panel; panel = nil; scene = false; guard let gone else { return }
        gone.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup({ c in c.duration = 0.28; gone.animator().alphaValue = 0 }, completionHandler: { gone.orderOut(nil); gone.close() })
    }
    private func end() { watch = nil; panel?.orderOut(nil); panel?.close(); panel = nil }
}
