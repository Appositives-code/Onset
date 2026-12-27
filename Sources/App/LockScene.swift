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

/// How the time is written: tall and narrow, thin and light, soft and round, or like a printed page.
enum ClockFace: String, Codable, CaseIterable, Identifiable {
    case tall, thin, round, serif
    var id: String { rawValue }
    var title: String { ["tall": "Tall", "thin": "Thin", "round": "Round", "serif": "Serif"][rawValue]! }
    /// The two faces from before 3.0.8 that are gone become the new one.
    init(from d: Decoder) throws { self = ClockFace(rawValue: try d.singleValueContainer().decode(String.self)) ?? .tall }
    func font(_ z: CGFloat) -> Font {
        switch self {
        case .tall: return .system(size: z * 1.18, weight: .semibold).width(.compressed)
        case .thin: return .system(size: z * 1.1, weight: .thin)
        case .round: return .system(size: z, weight: .bold, design: .rounded)
        case .serif: return .system(size: z * 1.04, weight: .regular, design: .serif)
        }
    }
    /// The space between the numbers, for letters `z` large.
    func apart(_ z: CGFloat) -> CGFloat { switch self { case .tall: return z * 0.012; case .thin: return z * -0.045; case .round: return z * -0.03; case .serif: return z * -0.02 } }
}

/// Where things go on the Lock Screen, measured on a display 1117 points tall and scaled to the real one.
/// The song stands in one column under the clock, as on a phone, with its words in a slim column beside it.
enum LockPlan {
    /// How far down it all reaches. Below that the password field stays as macOS draws it.
    static let reach = 0.8
    static let clock = 62.0, top = 258.0, cover = 384.0, gap = 16.0, playerHeight = 162.0, wide = 416.0, thumb = 76.0, card = 222.0
    /// With the words under it, the cover makes room for three lines and the player stays where it is.
    static let less = 262.0, lines = 120.0
    /// The large cover of the dark stage, with the player under it.
    static let grand = 440.0
    static var player: Double { top + cover + gap }
    /// The player holds a small cover of its own when there is no large one, and is taller then.
    static func box(big: Bool) -> (y: Double, height: Double) { big ? (player, playerHeight) : (player - 34, card) }
    static func scale(_ height: CGFloat) -> CGFloat { min(1.3, max(0.62, height / 1117)) }
    /// The large cover and its player on the dark stage: at the left, or in the middle while there are no words.
    static func stage(_ s: CGSize, words: Bool) -> CGRect {
        let k = scale(s.height), w = grand * k
        return CGRect(x: words ? max(40 * k, s.width * 0.29 - w / 2) : (s.width - w) / 2, y: top * k, width: w, height: (grand + gap + playerHeight) * k)
    }
    /// The words at its right.
    static func aside(_ s: CGSize) -> CGRect {
        let k = scale(s.height), c = stage(s, words: true), x = max(c.maxX + 56 * k, s.width * 0.5), w = min(760 * k, s.width - x - 48 * k)
        return CGRect(x: x, y: c.minY, width: max(0, w), height: c.height)
    }
    /// The room for the words between the cover and the player. Without a large cover they stand right above the player.
    static func under(_ s: CGSize, big: Bool) -> CGRect {
        let k = scale(s.height), h = big ? lines : 210, w = min(s.width - 80 * k, 560 * k)
        return CGRect(x: (s.width - w) / 2, y: (box(big: big).y - gap / 2 - h) * k, width: w, height: h * k)
    }
    /// Where the clock's numbers fall on a cover that fills the scene, from 0 to 1 and from the top left.
    static func numbers(_ s: CGSize) -> CGRect {
        let k = scale(s.height), side = max(s.width, s.height), left = (side - s.width) / 2, top = (side - s.height) / 2, w = min(s.width, 520 * k)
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
    let k: CGFloat; var plain = false
    /// How much larger the numbers are when something stands in front of them.
    var grow: CGFloat = 1
    @ObservedObject var p = Prefs.shared
    @ObservedObject private var tools = Tools.shared
    var body: some View {
        if tools.text.on, tools.text.lock { TimelineView(.everyMinute) { c in worded(c.date) } } else { usual }
    }
    /// In the letters of the desktop. The time is always there: when neither line has it, it takes the place of the small one.
    private func worded(_ d: Date) -> some View {
        var t = tools.text.locked; if !t.ticks { t.small = .time }; let a = t.say(t.small, t.smallWords, d), b = t.say(t.big, t.bigWords, d, large: true), wide = 780 * k * max(1, grow)
        return VStack(spacing: 0) {
            if !a.isEmpty, let i = WordsArt.line(a, t, small: true, tall: 19 * k, wide: 620 * k, plain: plain) { Image(nsImage: i).padding(.vertical, -22) }
            if let i = WordsArt.line(b.isEmpty ? a : b, t, small: b.isEmpty, tall: min(98, CGFloat(t.size)) * k * grow, wide: wide, plain: plain) { Image(nsImage: i).padding(.top, -16 * k) }
        }.fixedSize()
    }
    private var usual: some View {
        TimelineView(.everyMinute) { c in
            let f = p.lock.face, z = 124 * k * grow, time = Text(c.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute()).font(f.font(z)).tracking(f.apart(z)).monospacedDigit()
            VStack(spacing: (-5 - (grow - 1) * 24) * k) {
                Text(c.date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: 20 * k, weight: .semibold, design: f == .round ? .rounded : f == .serif ? .serif : .default)).opacity(0.94)
                // Light falls on the numbers from above, and some of what is behind them shows through toward the bottom.
                time.foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.94), .white.opacity(f == .thin ? 0.86 : 0.66)], startPoint: .top, endPoint: .bottom)).lineLimit(1).fixedSize()
            }.foregroundStyle(.white).shadow(color: .black.opacity(plain ? 0 : 0.28), radius: 16 * k, y: 3 * k)
        }
    }
}

/// The cover of the song, softened until only its colors and light are left. Made once for each cover, very small, and then stretched, so it costs nothing while it stands there.
final class SoftCover: ObservableObject {
    static let shared = SoftCover()
    @Published private(set) var image: CGImage?
    private weak var of: NSImage?
    func want(_ i: NSImage?) {
        guard of !== i else { return }; of = i; guard let i, let c = i.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        DispatchQueue.global(qos: .userInitiated).async { let n = Self.make(c); DispatchQueue.main.async { if self.of === i { withAnimation(Island.calm ? nil : .easeInOut(duration: 0.6)) { self.image = n } } } }
    }
    static func make(_ c: CGImage) -> CGImage? {
        guard let s = Wallpaper.cut(c, 320, 320) else { return nil }; let i = CIImage(cgImage: s), r = i.extent
        let o = i.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 30]).applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.3]).cropped(to: r)
        return CIContext().createCGImage(o, from: r)
    }
}

/// What lies behind the song: nothing on your wallpaper, the cover softened, or the cover itself, with the time on it. It reaches over the whole
/// screen but leaves the password field as macOS draws it.
struct LockBack: View {
    let size: CGSize
    @ObservedObject var m = Media.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var cut = Standout.shared
    @ObservedObject var soft = SoftCover.shared
    @ObservedObject var alive = MovingCovers.shared
    @State private var up = Island.calm
    private var moves: Bool { alive.on && !alive.still }
    /// Apple's moving cover is on show, and nothing can stand in front of the clock then.
    private var film: Bool { moves && alive.player != nil }
    var body: some View {
        let k = LockPlan.scale(size.height)
        ZStack(alignment: .top) {
            if p.lock.mode == .stage, m.art != nil, let i = soft.image {
                Image(decorative: i, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fill).frame(width: size.width, height: size.height).clipped().id(ObjectIdentifier(i)).transition(.opacity)
                // Dark enough for white words on the brightest cover.
                LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0), .init(color: .black.opacity(0.34), location: 0.3), .init(color: .black.opacity(0.46), location: 1)], startPoint: .top, endPoint: .bottom)
                LockClock(k: k).padding(.top, LockPlan.clock * k)
            } else if p.lock.mode == .stage {
                // Lighter at the top, where macOS draws the time.
                LinearGradient(stops: [.init(color: .black.opacity(0.34), location: 0), .init(color: .black.opacity(0.4), location: 0.2), .init(color: .black.opacity(0.66), location: 0.34), .init(color: .black.opacity(0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [.black.opacity(0), .black.opacity(0.45)], center: .center, startRadius: size.height * 0.2, endRadius: size.width * 0.62)
            } else if p.lock.mode == .photo, let a = m.art {
                still(a, alive.player).frame(width: size.width, height: size.height).clipped()
                LinearGradient(stops: [.init(color: .black.opacity(0.28), location: 0), .init(color: .black.opacity(0.10), location: 0.3), .init(color: .black.opacity(0.42), location: 1)], startPoint: .top, endPoint: .bottom)
                LockClock(k: k).padding(.top, LockPlan.clock * k)
                if p.lock.depth, !film, let i = cut.image { still(i).frame(width: size.width, height: size.height).clipped().mask(LinearGradient(stops: [.init(color: .black, location: 0.17), .init(color: .clear, location: 0.23)], startPoint: .top, endPoint: .bottom)).transition(.opacity) }
            }
        }.frame(width: size.width, height: size.height).opacity(up ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
            .mask { ZStack { Color.black.opacity(dark ? 0.6 : 0.42); if let g = Self.hole(size) { Image(decorative: g, scale: 1).resizable() }
                // The dark stage is even at the top. An opening for the small icons would show as a bright spot.
                if dark { VStack(spacing: 0) { Color.black; Color.clear } } } }
            .onAppear { withAnimation(.easeOut(duration: 0.6)) { up = true } }
            .onReceive(m.$art) { a in if p.lock.mode == .stage { soft.want(a) }; LiveWall.shared.rest(a != nil, "album"); if p.lock.mode == .photo, p.lock.depth { cut.want(a, clock: LockPlan.numbers(size)) } }
    }
    /// A song without a cover stands on a dark screen.
    private var dark: Bool { p.lock.mode == .stage && (m.art == nil || soft.image == nil) }
    private static var last: (CGSize, CGImage?)?
    private static func hole(_ s: CGSize) -> CGImage? { if let l = last, l.0 == s { return l.1 }; let g = LiveWall.gap(s); last = (s, g); return g }
    /// When the cover drifts, what is cut out of it drifts with it.
    @ViewBuilder private func still(_ i: NSImage, _ v: AVPlayer? = nil) -> some View { if moves { LiveCover(image: i, player: v, moving: m.playing, reach: 1) } else { Image(nsImage: i).resizable().interpolation(.high).aspectRatio(contentMode: .fill) } }
}

/// The song on the Lock Screen: the cover, a glass player under it and the words, under the cover or at its right.
struct LockScene: View {
    let size: CGSize
    @ObservedObject var m = Media.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var l = Lyrics.shared
    @ObservedObject var alive = MovingCovers.shared
    @State private var up = Island.calm
    /// The room for the words stays while the next song's are on their way, so nothing jumps between two songs.
    @State private var room = false
    private var sung: Bool { p.lock.words && (!l.lines.isEmpty || l.looking && room) }
    var body: some View {
        let k = LockPlan.scale(size.height), tall = size.height * LockPlan.reach, stage = p.lock.mode == .stage && m.art != nil
        ZStack(alignment: .topLeading) {
            if stage {
                let c = LockPlan.stage(size, words: sung), w = LockPlan.aside(size)
                LockSong(k: k, big: true, side: LockPlan.grand, stage: true).offset(x: c.minX, y: c.minY + (up ? 0 : 36 * k)).opacity(up ? 1 : 0)
                if sung { SungColumn(size: 38 * k, height: w.height, after: 8).frame(width: w.width, height: w.height).offset(x: w.minX, y: w.minY).opacity(up ? 1 : 0) }
            } else {
                let big = p.lock.big && m.art != nil, w = LockPlan.under(size, big: big)
                // Without words the cover keeps its full size.
                LockSong(k: k, big: big, side: sung ? LockPlan.less : LockPlan.cover).frame(width: size.width).offset(y: LockPlan.top * k + (up ? 0 : 36 * k)).opacity(up ? 1 : 0)
                if sung { SungColumn(size: 25 * k, height: w.height, middle: true, after: big ? 1 : 3).frame(width: w.width, height: w.height).offset(x: w.minX, y: w.minY) }
            }
        }.frame(width: size.width, height: tall, alignment: .topLeading).foregroundStyle(.white).environment(\.colorScheme, .dark)
            .animation(Island.calm ? nil : .spring(response: 0.6, dampingFraction: 0.88), value: sung).onChange(of: sung) { _, v in room = v }
            .onAppear { room = sung; withAnimation(.spring(response: 0.7, dampingFraction: 0.9)) { up = true }; alive.want(true); Outputs.shared.refresh() }.onDisappear { alive.want(false) }
    }
}

/// The cover and the player as one piece. A click on the cover tucks it into the player, and another brings it back.
struct LockSong: View {
    let k: CGFloat, big: Bool; var side = LockPlan.cover, stage = false
    @ObservedObject var m = Media.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var alive = MovingCovers.shared
    private var moves: Bool { alive.on && !alive.still }
    var body: some View {
        let wide = (stage ? side : LockPlan.wide) * k, cover = side * k, small = LockPlan.thumb * k, box = LockPlan.box(big: big), down = stage ? (side + LockPlan.gap) * k : (box.y - LockPlan.top) * k, z = big ? cover : small
        ZStack(alignment: .topLeading) {
            LockPlayer(k: k, big: big).frame(width: wide, height: box.height * k).offset(y: down)
            if let a = m.art {
                Button { if !stage { withAnimation(Island.calm ? .easeOut(duration: 0.15) : .spring(response: 0.46, dampingFraction: 0.86)) { p.lock.big.toggle() } } } label: {
                    Group { if moves, big { LiveCover(image: alive.layers?.back ?? a, front: alive.layers?.front, player: alive.player, moving: m.playing) } else { Image(nsImage: a).resizable().interpolation(.high).aspectRatio(contentMode: .fill) } }
                        .frame(width: z, height: z).clipShape(RoundedRectangle(cornerRadius: stage ? 20 * k : big ? 14 * k : 18 * k, style: .continuous)).contentShape(Rectangle())
                }.buttonStyle(.plain).background { RoundedRectangle(cornerRadius: 18 * k, style: .continuous).fill(.black).padding(2).shadow(color: .black.opacity(big ? 0.34 : 0.16), radius: big ? 24 * k : 6, y: big ? 12 * k : 2) }
                    .scaleEffect(m.playing || !big ? 1 : 0.94).animation(.spring(response: 0.5, dampingFraction: 0.8), value: m.playing)
                    .offset(x: big ? (wide - cover) / 2 : 24 * k, y: big ? 0 : down + 24 * k).accessibilityLabel("Cover of \(m.track?.album ?? "this album")").help(stage ? "" : big ? "Make the cover small" : "Make the cover large")
                    .animation(Island.calm ? nil : .spring(response: 0.46, dampingFraction: 0.86), value: side)
            }
        }.frame(width: wide, height: down + box.height * k, alignment: .topLeading)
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
            .foregroundStyle(.white).liquid(RoundedRectangle(cornerRadius: 38 * k, style: .continuous), kind: p.lock.glass, round: 38 * k).environment(\.colorScheme, .dark)
    }
    private var song: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: big ? .center : .leading, spacing: 1) {
                    Text(m.track?.title ?? "").font(.system(size: 16.5 * k, weight: .semibold))
                    Text(m.track.map { $0.artist.isEmpty ? $0.album : $0.artist } ?? "").font(.system(size: 14.5 * k)).opacity(0.78)
                }.shadow(color: .black.opacity(0.22), radius: 5 * k, y: 1).lineLimit(1).truncationMode(.tail).padding(.leading, (big ? 34 : LockPlan.thumb + 24) * k).padding(.trailing, 34 * k).padding(.bottom, big ? 0 : 3 * k).frame(maxWidth: .infinity, minHeight: (big ? 54 : LockPlan.thumb) * k, maxHeight: (big ? 54 : LockPlan.thumb) * k, alignment: big ? .center : .bottomLeading)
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
    private var panel: NSPanel?, back: NSPanel?, scene = false, watch: AnyCancellable?, gone: DispatchWorkItem?
    var window: NSWindow? { panel }
    private var on: Bool { let l = Prefs.shared.lock; return Prefs.shared.lockScreen && l.on }
    /// Starts with a song that is playing, and stays while it is paused so it can be started again.
    private var wanted: Bool { let m = Media.shared; return m.track != nil && (m.playing || scene) }
    func show() {
        end(); guard on else { return }; scene = false; scene = wanted; make()
        watch = Media.shared.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in
            guard let self else { return }; self.gone?.cancel(); self.gone = nil; guard self.wanted != self.scene else { return }
            if self.wanted { self.scene = true; self.make(); return }
            // Between two songs there is nothing for a moment. The scene waits for the next one.
            let w = DispatchWorkItem { [weak self] in guard let self, self.watch != nil, !self.wanted else { return }; self.scene = false; self.make() }; self.gone = w; DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: w)
        }
    }
    private func make() {
        guard let s = NSScreen.main else { return }; let old = [panel, back], f = s.frame; panel = nil; back = nil
        if scene {
            // One window for all of it, so the cover, the player and the words move together. Where it is empty, clicks go through.
            if Prefs.shared.lock.mode != .cover { back = board(f, 1, LockBack(size: f.size)); back?.ignoresMouseEvents = true
                // As long as nothing in it moves, it is one finished picture, and what moves behind it costs nothing more.
                if Prefs.shared.lock.mode == .stage || !MovingCovers.shared.on || MovingCovers.shared.still { back?.contentView?.wantsLayer = true; back?.contentView?.layer?.shouldRasterize = true; back?.contentView?.layer?.rasterizationScale = Prefs.shared.lock.mode == .stage ? 1 : f.width > 0 ? s.backingScaleFactor : 1 } }
            let tall = f.height * LockPlan.reach; panel = board(NSRect(x: f.minX, y: f.maxY - tall, width: f.width, height: tall), 2, LockScene(size: f.size))
        }
        // A film behind a cover that fills the screen can't be seen, so it stands still.
        if back == nil { LiveWall.shared.rest(false, "album") }
        for o in old { o?.orderOut(nil); o?.close() }
    }
    private func board<V: View>(_ r: NSRect, _ above: Int, _ v: V) -> NSPanel? {
        let w = NotchPanel(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + above)
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]; w.contentView = NotchHost(rootView: v); w.setFrame(r, display: true); w.orderFrontRegardless()
        guard onset_raise_above_lock(Int32(w.windowNumber)) || NotchController.showEverywhere else { w.close(); return nil }
        return w
    }
    /// Fades away as the desktop comes back.
    func hide() { LiveWall.shared.rest(false, "album");
        self.gone?.cancel(); self.gone = nil; watch = nil; let gone = [panel, back].compactMap { $0 }; panel = nil; back = nil; scene = false; guard !gone.isEmpty else { return }
        gone.forEach { $0.ignoresMouseEvents = true }
        NSAnimationContext.runAnimationGroup({ c in c.duration = 0.28; gone.forEach { $0.animator().alphaValue = 0 } }, completionHandler: { gone.forEach { $0.orderOut(nil); $0.close() } })
    }
    private func end() { watch = nil; for o in [panel, back] { o?.orderOut(nil); o?.close() }; panel = nil; back = nil }
}
