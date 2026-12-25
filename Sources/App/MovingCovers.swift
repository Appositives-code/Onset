import AppKit
import AVFoundation
import CoreImage.CIFilterBuiltins
import SwiftUI
import Vision

/// Brings the album cover to life. Onset moves the picture itself, on this Mac. If you allow it, albums Apple has made a moving cover for play that instead.
final class MovingCovers: ObservableObject {
    static let shared = MovingCovers()
    /// The cover in two layers: what stands in front, and the rest with the gap behind it filled in.
    struct Layers: Equatable { let front: NSImage, back: NSImage }
    @Published private(set) var layers: Layers?
    @Published private(set) var player: AVPlayer?
    @Published private(set) var on = false
    private var users = 0, watch: [Any] = [], art: NSImage?, album = "", known: [String: URL?] = [:], order: [String] = [], end: Any?, look: URLSessionDataTask?
    private static let web: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 15; c.httpAdditionalHeaders = ["User-Agent": "Onset (Mac app)"]; return URLSession(configuration: c) }()

    func start() {
        guard !on else { return }; on = true; let m = Media.shared
        watch = [m.$art.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.refresh() }, m.$playing.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.pace() }]
    }
    func stop() { on = false; watch = []; clear() }
    private func clear() { layers = nil; art = nil; album = ""; look?.cancel(); look = nil; quiet() }
    private func quiet() { if let e = end { NotificationCenter.default.removeObserver(e); end = nil }; player?.pause(); player?.replaceCurrentItem(with: nil); player = nil }
    /// Works only while a cover is on show.
    func want(_ v: Bool) { users = max(0, users + (v ? 1 : -1)); if users == 0 { clear() } else { refresh() } }
    var still: Bool { Island.calm || Effects.plain }
    func refresh() {
        guard on, users > 0, !still else { return }; let m = Media.shared
        if art !== m.art { art = m.art; layers = nil; if let a = m.art, let c = a.cgImage(forProposedRect: nil, context: nil, hints: nil) { DispatchQueue.global(qos: .utility).async { let l = Self.split(c); DispatchQueue.main.async { if self.art === a { withAnimation(.easeOut(duration: 0.5)) { self.layers = l } } } } } }
        guard Tools.shared.monitor.coverOnline else { if !album.isEmpty { album = ""; quiet() }; return }
        let t = m.track, k = t.map { $0.artist + "\n" + $0.album } ?? ""; guard k != album else { pace(); return }; album = k; look?.cancel(); quiet()
        guard let t, !t.artist.isEmpty, !t.album.isEmpty else { return }
        if let u = known[k] { if let u { show(u) } } else { find(t.artist, t.album, k) }
    }
    private func pace() { guard let p = player else { return }; Media.shared.playing ? p.play() : p.pause() }

    // MARK: Onset's own movement

    /// Cuts out what stands in front, and fills the hole it leaves with the colors around it. Nothing when the cover has no clear subject.
    static func split(_ c: CGImage) -> Layers? {
        let q = VNGenerateForegroundInstanceMaskRequest(), h = VNImageRequestHandler(cgImage: c)
        guard (try? h.perform([q])) != nil, let o = q.results?.first, !o.allInstances.isEmpty, let b = try? o.generateScaledMaskForImage(forInstances: o.allInstances, from: h) else { return nil }
        let pic = CIImage(cgImage: c), r = pic.extent, mask = CIImage(cvPixelBuffer: b), x = CIContext(), side = max(r.width, r.height)
        let mean = CIFilter.areaAverage(); mean.inputImage = mask; mean.extent = mask.extent; var px = [Float](repeating: 0, count: 4); guard let one = mean.outputImage else { return nil }
        x.render(one, toBitmap: &px, rowBytes: 16, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBAf, colorSpace: nil); guard fits(Double(px[0])) else { return nil }
        func blend(_ a: CIImage, _ m: CIImage, _ under: CIImage) -> CIImage? { let f = CIFilter.blendWithMask(); f.inputImage = a; f.maskImage = m; f.backgroundImage = under; return f.outputImage }
        let grow = CIFilter.morphologyMaximum(); grow.inputImage = mask.clampedToExtent(); grow.radius = Float(side * 0.014)
        guard let wide = grow.outputImage?.applyingGaussianBlur(sigma: side * 0.004).cropped(to: r), let front = blend(pic, mask, .empty()), let hole = blend(CIImage.empty(), wide, pic) else { return nil }
        // Blurred with the hole left empty, then made solid again, so only the colors around it flow in.
        func flow(_ s: Double) -> CIImage { hole.applyingGaussianBlur(sigma: side * s).cropped(to: r).unpremultiplyingAlpha().applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 60), "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)]).applyingFilter("CIColorClamp") }
        let fill = flow(0.03).premultiplyingAlpha().composited(over: flow(0.12).premultiplyingAlpha()).composited(over: flow(0.35).premultiplyingAlpha())
        guard let back = blend(fill, wide, pic), let f = x.createCGImage(front, from: r), let g = x.createCGImage(back.cropped(to: r), from: r) else { return nil }
        let z = NSSize(width: c.width, height: c.height); return Layers(front: NSImage(cgImage: f, size: z), back: NSImage(cgImage: g, size: z))
    }
    /// A speck isn't a subject, and a cover that is all subject has nothing behind it.
    static func fits(_ share: Double) -> Bool { share > 0.04 && share < 0.72 }

    // MARK: Apple's moving covers

    /// Apple has no official way to ask for these. Onset looks for the album in Apple's public search, then for the video on the album's public page.
    private func find(_ artist: String, _ name: String, _ k: String) {
        var c = URLComponents(string: "https://itunes.apple.com/search")!; let land = Locale.current.region?.identifier.lowercased() ?? "us"
        c.queryItems = [.init(name: "entity", value: "album"), .init(name: "limit", value: "10"), .init(name: "country", value: land.count == 2 ? land : "us"), .init(name: "term", value: "\(artist) \(name)")]; guard let u = c.url else { return }
        look = Self.web.dataTask(with: u) { d, p, _ in
            guard let code = (p as? HTTPURLResponse)?.statusCode else { return }; guard code == 200, let d, let page = Self.pick(d, artist: artist, album: name) else { DispatchQueue.main.async { if code == 200 { self.keep(k, nil) } }; return }
            let t = Self.web.dataTask(with: page) { d, p, _ in
                guard (p as? HTTPURLResponse)?.statusCode == 200, let d, d.count < 6_000_000 else { return }; let v = Self.video(String(decoding: d, as: UTF8.self)); DispatchQueue.main.async { self.keep(k, v) }
            }
            DispatchQueue.main.async { guard self.album == k else { return }; self.look = t; t.resume() }
        }
        look?.resume()
    }
    /// The album's own page, when Apple's answer has the same album by the same artist.
    static func pick(_ d: Data, artist: String, album: String) -> URL? {
        func plain(_ s: String) -> String { LyricFiles.plain(s.replacingOccurrences(of: " - Single", with: "").replacingOccurrences(of: " - EP", with: "")) }
        let a = plain(artist), n = plain(album); guard !a.isEmpty, !n.isEmpty, let l = (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["results"] as? [[String: Any]] else { return nil }
        let good = l.filter { x in let y = plain(x["artistName"] as? String ?? ""); return !y.isEmpty && (y == a || a.contains(y) || y.contains(a)) }
        guard let x = good.first(where: { plain($0["collectionName"] as? String ?? "") == n }) ?? good.first(where: { plain($0["collectionName"] as? String ?? "").hasPrefix(n) }), let s = x["collectionViewUrl"] as? String, var c = URLComponents(string: s), c.host == "music.apple.com", c.scheme == "https" else { return nil }
        c.query = nil; return c.url
    }
    /// Only an address on Apple's own video server counts.
    static func video(_ page: String) -> URL? {
        guard let r = page.range(of: #"https://mvod\.itunes\.apple\.com/[A-Za-z0-9/._\-]+\.m3u8"#, options: .regularExpression), let u = URL(string: String(page[r])), u.host == "mvod.itunes.apple.com" else { return nil }; return u
    }
    private func keep(_ k: String, _ u: URL?) { if order.count > 40 { known[order.removeFirst()] = nil }; known[k] = .some(u); order.append(k); if album == k, let u { show(u) } }
    private func show(_ u: URL) {
        guard on, users > 0, !still else { return }; quiet(); let i = AVPlayerItem(url: u); i.preferredPeakBitRate = 1_200_000; i.preferredMaximumResolution = CGSize(width: 720, height: 720); i.preferredForwardBufferDuration = 4
        let p = AVPlayer(playerItem: i); p.isMuted = true; p.volume = 0; p.allowsExternalPlayback = false; p.preventsDisplaySleepDuringVideoPlayback = false; p.actionAtItemEnd = .none
        end = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: i, queue: .main) { [weak p] _ in p?.seek(to: .zero) }
        player = p; if Media.shared.playing { p.play() }
    }
    /// For pictures only.
    func pose(_ l: Layers?) { layers = l; on = l != nil }
}

/// A picture that drifts very slowly. Core Animation does the moving, so Onset itself has nothing to do for it.
struct LiveCover: NSViewRepresentable {
    let image: NSImage; var front: NSImage?, player: AVPlayer?, moving = true
    /// How far it drifts, where 1 suits a small cover.
    var reach: CGFloat = 1
    final class Pane: NSView {
        private let back = CALayer(), top = CALayer(), film = AVPlayerLayer(); private var was: NSImage?, over: NSImage?, reach: CGFloat = 0, moving: Bool?, eye: NSKeyValueObservation?
        override var isFlipped: Bool { true }
        override init(frame f: NSRect) { super.init(frame: f); wantsLayer = true; layer?.masksToBounds = true; for l in [back, top, film] { l.contentsGravity = .resizeAspectFill; layer?.addSublayer(l) }; film.videoGravity = .resizeAspectFill; film.isHidden = true; setAccessibilityHidden(true) }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        override func layout() { super.layout(); CATransaction.begin(); CATransaction.setDisableActions(true); for l in [back, top, film] { l.bounds = bounds; l.position = CGPoint(x: bounds.midX, y: bounds.midY) }; CATransaction.commit(); drift() }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); drift() }
        func set(_ i: NSImage, _ f: NSImage?, _ p: AVPlayer?, _ m: Bool, _ r: CGFloat) {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            if was !== i { was = i; back.contents = i.cgImage(forProposedRect: nil, context: nil, hints: nil) }; if over !== f { over = f; top.contents = f?.cgImage(forProposedRect: nil, context: nil, hints: nil) }
            if film.player !== p { eye = nil; film.isHidden = true; film.player = p; if p != nil { eye = film.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] l, _ in DispatchQueue.main.async { self?.film.isHidden = !(l.isReadyForDisplay && l.player != nil) } } } }
            CATransaction.commit(); if r != reach { reach = r; drift() }; if moving != m { moving = m; pace(m) }
        }
        /// Every cover follows the same clock, so two that lie over each other move as one.
        static func path(_ z: CGSize, _ k: CGFloat, deep: Bool) -> [CATransform3D] {
            [(1.055, 0, 0), (1.085, 0.016, -0.009), (1.11, 0.003, -0.018), (1.08, -0.017, -0.006), (1.055, 0, 0)].map { s, x, y in
                let d: CGFloat = deep ? 2.1 : 1, g = 1 + (s - 1) * (deep ? 1.35 : 1) * max(0.6, k); return CATransform3DScale(CATransform3DMakeTranslation(x * d * k * z.width, y * d * k * z.height, 0), g, g, 1) }
        }
        private func drift() {
            for (l, deep) in [(back, false), (top, true)] {
                l.removeAnimation(forKey: "drift"); guard window != nil, bounds.width > 1 else { continue }
                let a = CAKeyframeAnimation(keyPath: "transform"); a.values = Self.path(bounds.size, reach, deep: deep).map { NSValue(caTransform3D: $0) }; a.duration = 26; a.calculationMode = .cubic; a.repeatCount = .infinity; a.beginTime = 0.001; a.isRemovedOnCompletion = false
                a.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30); l.add(a, forKey: "drift")
            }
        }
        private func pace(_ m: Bool) {
            for l in [back, top] { if m, l.speed == 0 { let t = l.timeOffset; l.speed = 1; l.timeOffset = 0; l.beginTime = 0; l.beginTime = l.convertTime(CACurrentMediaTime(), from: nil) - t } else if !m, l.speed != 0 { let t = l.convertTime(CACurrentMediaTime(), from: nil); l.speed = 0; l.timeOffset = t } }
        }
    }
    func makeNSView(context: Context) -> Pane { let v = Pane(); v.set(image, front, player, moving, reach); return v }
    func updateNSView(_ v: Pane, context: Context) { v.set(image, front, player, moving, reach) }
    static func dismantleNSView(_ v: Pane, coordinator: ()) { v.set(NSImage(), nil, nil, false, 1) }
}
/// Lies over the cover on the music page once the island has opened, and moves it from there.
struct CoverAlive: View {
    let size: CGFloat
    @ObservedObject var c = MovingCovers.shared
    @ObservedObject var m = Media.shared
    @State private var here = false
    var body: some View {
        ZStack { if here, c.on, !c.still, let a = m.art { LiveCover(image: c.layers?.back ?? a, front: c.layers?.front, player: c.player, moving: m.playing).frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)).transition(.opacity) } }
            .frame(width: size, height: size).allowsHitTesting(false).accessibilityHidden(true)
            .onAppear { c.want(true); DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { withAnimation(.easeOut(duration: 0.3)) { here = true } } }.onDisappear { here = false; c.want(false) }
    }
}
struct CoverOptions: View {
    @ObservedObject var t = Tools.shared
    var body: some View {
        Text("Onset moves the cover itself, and lifts out whoever or whatever stands in front. That happens on this Mac.").font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Toggle(isOn: $t.monitor.coverOnline) { label("Use Apple's own moving covers", "For albums that have one. Apple is sent the artist and album. It has no official way to ask for these, so it may stop working") }
    }
}
