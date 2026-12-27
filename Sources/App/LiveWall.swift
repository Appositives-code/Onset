import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers
import CryptoKit

/// Moving wallpapers: a gallery of real footage, or a video of your own.

/// One moving wallpaper. The app holds only a small picture of it, and the video downloads when it is chosen.
struct Clip: Codable, Identifiable, Equatable {
    var id: String, title: String, group: String, url: String
    /// The part of the video that is used, in seconds.
    var from: Double?, to: Double?
    /// Who made it, under which licence, and the page about it.
    var by = "", licence = "", page = "", mb = 0.0
    var own: Bool { id.hasPrefix("mine-") }
}
struct WallPrefs: Codable, Equatable {
    /// The one in use. Nothing means your own picture, as before.
    var id = "", saves = false, still = true
    /// Moving on the Lock Screen too, and a folder of your own videos that are read where they are.
    var lock = true, folder: String?
    var mine: [Clip] = [], hearts: [String] = []
    /// The pictures that were there before, by display, to put back later.
    var before: [String: String] = [:]
}
enum ClipShelf {
    static let all: [Clip] = Bundle.main.url(forResource: "Live", withExtension: "json").flatMap { try? JSONDecoder().decode([Clip].self, from: Data(contentsOf: $0)) } ?? []
    static var groups: [String] { var l: [String] = []; for c in all where !l.contains(c.group) { l.append(c.group) }; return l }
    static func find(_ id: String) -> Clip? { all.first { $0.id == id } ?? Tools.shared.wall.mine.first { $0.id == id } ?? LiveWall.shared.found.first { $0.id == id } }
    /// The only places the gallery downloads from.
    static let hosts = ["www.nps.gov", "cdn.eso.org", "cdn.esawebb.org", "cdn.esahubble.org", "upload.wikimedia.org", "images-assets.nasa.gov", "svs.gsfc.nasa.gov"]
    static func safe(_ u: URL) -> Bool { u.scheme == "https" && u.host.map(hosts.contains) == true && u.user == nil }
    private static let kept = NSCache<NSString, NSImage>()
    static func picture(_ c: Clip) -> NSImage? {
        if let i = kept.object(forKey: c.id as NSString) { return i }
        let u = c.own ? LiveWall.folder.appendingPathComponent("Previews/\(c.id).jpg") : Bundle.main.resourceURL!.appendingPathComponent("Live/\(c.id).jpg")
        guard let i = NSImage(contentsOf: u) else { return nil }; kept.countLimit = 80; kept.setObject(i, forKey: c.id as NSString); return i
    }
}

/// A video filling whatever it is put in.
final class FilmView: NSView {
    private let film = AVPlayerLayer(), open = CALayer(), held = CALayer()
    /// The part of the view where the film moves. Nil is all of it.
    private(set) var room: CGRect?; private var edges: [(CALayer, CGRect)] = []
    /// Where the whole film would be, when the view only shows a part of it.
    var whole: CGRect? { didSet { needsLayout = true } }
    override init(frame f: NSRect) { super.init(frame: f); let l = CALayer(); l.masksToBounds = true; layer = l; wantsLayer = true; film.videoGravity = .resizeAspectFill; open.masksToBounds = true; held.contentsGravity = .resizeAspectFill; held.masksToBounds = true; open.addSublayer(held); open.addSublayer(film); l.addSublayer(open) }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ p: NSPoint) -> NSView? { nil }
    var player: AVPlayer? { get { film.player } set { if film.player !== newValue { film.player = newValue } } }
    /// The picture the film stopped at. It stays under the film, so the film itself can leave the memory and come back unseen.
    func hold(_ i: CGImage?) { CATransaction.begin(); CATransaction.setDisableActions(true); held.contents = i; CATransaction.commit() }
    override func layout() { super.layout(); CATransaction.begin(); CATransaction.setDisableActions(true); let r = room ?? bounds; open.bounds = r; open.frame = r; film.frame = whole ?? bounds; held.frame = whole ?? bounds; for (e, f) in edges { e.frame = f }; CATransaction.commit() }

    /// Keeps the film still behind the Dock and the menu bar. macOS blurs what is behind them, and with a moving picture there it had to do that again sixty times a second, which cost more than the film itself.
    /// The film's first picture stands there in its place, and fades into the moving part. It also lies under the film, so the window is solid from the start and macOS doesn't mix in the desktop picture below.
    func calm(_ r: CGRect, _ still: CGImage?, scale: CGFloat) {
        guard let i = still, bounds.contains(r), r.width > 300, r.height > 200 else { return }; room = r; layer?.contents = i; layer?.contentsGravity = .resizeAspectFill; edges.forEach { $0.0.removeFromSuperlayer() }; edges = []
        for (f, from, to) in Self.edges(bounds, r) { guard let c = Self.edge(i, bounds.size, f, from, to, scale) else { continue }; let l = CALayer(); l.contents = c; layer?.addSublayer(l); edges.append((l, f)) }
        needsLayout = true
    }
    static let fade: CGFloat = 44
    /// Each strip outside the open part, with some of the open part to fade over, and where the fade begins and ends.
    static func edges(_ b: CGRect, _ r: CGRect) -> [(CGRect, CGPoint, CGPoint)] {
        var l: [(CGRect, CGPoint, CGPoint)] = []; let k = fade
        if r.minY > b.minY { l.append((CGRect(x: b.minX, y: b.minY, width: b.width, height: r.minY - b.minY + k), CGPoint(x: 0, y: r.minY), CGPoint(x: 0, y: r.minY + k))) }
        if r.maxY < b.maxY { l.append((CGRect(x: b.minX, y: r.maxY - k, width: b.width, height: b.maxY - r.maxY + k), CGPoint(x: 0, y: r.maxY), CGPoint(x: 0, y: r.maxY - k))) }
        if r.minX > b.minX { l.append((CGRect(x: b.minX, y: b.minY, width: r.minX - b.minX + k, height: b.height), CGPoint(x: r.minX, y: 0), CGPoint(x: r.minX + k, y: 0))) }
        if r.maxX < b.maxX { l.append((CGRect(x: r.maxX - k, y: b.minY, width: b.maxX - r.maxX + k, height: b.height), CGPoint(x: r.maxX, y: 0), CGPoint(x: r.maxX - k, y: 0))) }
        return l
    }
    /// One strip of the still, placed just as the film is, solid at the edge and clear where the film takes over.
    static func edge(_ i: CGImage, _ s: CGSize, _ f: CGRect, _ from: CGPoint, _ to: CGPoint, _ scale: CGFloat) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!; guard let c = CGContext(data: nil, width: Int(f.width * scale), height: Int(f.height * scale), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let g = CGGradient(colorsSpace: space, colors: [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)] as CFArray, locations: [0, 1]) else { return nil }
        let k = max(s.width / CGFloat(i.width), s.height / CGFloat(i.height)), w = CGFloat(i.width) * k, h = CGFloat(i.height) * k; c.scaleBy(x: scale, y: scale); c.translateBy(x: -f.minX, y: -f.minY); c.interpolationQuality = .high
        c.draw(i, in: CGRect(x: (s.width - w) / 2, y: (s.height - h) / 2, width: w, height: h)); c.setBlendMode(.destinationIn); c.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]); return c.makeImage()
    }
}
private struct FilmStage: NSViewRepresentable { let player: AVPlayer?; func makeNSView(context: Context) -> FilmView { FilmView() }; func updateNSView(_ v: FilmView, context: Context) { v.player = player }; static func dismantleNSView(_ v: FilmView, coordinator: ()) { v.player = nil } }

/// Plays the chosen one behind the icons of every display, and gets it first when it isn't here yet.
final class LiveWall: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = LiveWall()
    @Published private(set) var problem: String?
    /// What is on its way, how far it is, and what is happening to it.
    @Published private(set) var coming: Clip?
    @Published private(set) var share = 0.0
    @Published private(set) var word = ""
    /// What is in the folder you chose, and the card that is playing under the pointer.
    @Published private(set) var found: [Clip] = []
    @Published private(set) var near: String?
    private(set) var taste: AVPlayer?
    private var tasteEnd: Any?, tasteSoon: DispatchWorkItem?, veils: [NSWindow] = []
    private var player: AVQueuePlayer?, looper: AVPlayerLooper?, playing = "", back: [NSWindow] = [], started = false, task: URLSessionDownloadTask?, turn = 0
    /// Why it rests right now.
    private(set) var away: Set<String> = []
    /// Where the film stopped when it was put away, and what will put it away.
    private var parked: CMTime?, parking: DispatchWorkItem?
    lazy var web: URLSession = { let c = URLSessionConfiguration.ephemeral; c.urlCache = nil; c.httpCookieStorage = nil; c.httpAdditionalHeaders = ["User-Agent": "Onset"]; c.timeoutIntervalForRequest = 40; return URLSession(configuration: c, delegate: self, delegateQueue: .main) }()
    /// A check never touches the real folder or the desktop.
    static let folder: URL = Bundle.main.bundleIdentifier != "app.cove.Cove" && ProcessInfo.processInfo.environment["ONSET_FILMS"] != nil ? URL(fileURLWithPath: ProcessInfo.processInfo.environment["ONSET_FILMS"]!, isDirectory: true) : KeyTap.quiet || Bundle.main.bundleIdentifier != "app.cove.Cove" ? FileManager.default.temporaryDirectory.appendingPathComponent("onset-live-\(getpid())", isDirectory: true) : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Onset/Live wallpaper", isDirectory: true)
    private static var bench: URL { folder.appendingPathComponent("Arriving", isDirectory: true) }
    static func film(_ id: String) -> URL { folder.appendingPathComponent(id + ".mov") }
    static func still(_ id: String) -> URL { folder.appendingPathComponent(id + ".jpg") }
    static func has(_ id: String) -> Bool { !id.isEmpty && [film(id), still(id)].allSatisfy { FileManager.default.fileExists(atPath: $0.path) } }
    private var p: WallPrefs { Tools.shared.wall }
    var stage: AVPlayer? { player }

    func start() {
        guard !KeyTap.quiet, !started else { return }; started = true; try? FileManager.default.removeItem(at: Self.bench)
        let w = NSWorkspace.shared.notificationCenter, d = DistributedNotificationCenter.default(), c = NotificationCenter.default
        func rest(_ center: NotificationCenter, _ why: String, _ off: Notification.Name, _ on: Notification.Name) {
            center.addObserver(forName: off, object: nil, queue: .main) { [weak self] _ in self?.away.insert(why); self?.pace() }
            center.addObserver(forName: on, object: nil, queue: .main) { [weak self] _ in self?.away.remove(why); self?.pace() }
        }
        rest(w, "sleep", NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification); rest(w, "user", NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification); d.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.lock() } }
        d.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.unlock() }
        c.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.build(); self?.paint() }
        // macOS keeps a picture for each space.
        w.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.paint() }
        for n in [NSWindow.didChangeOcclusionStateNotification, .NSProcessInfoPowerStateDidChange] { c.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.pace() } }
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in if self?.player != nil { self?.pace() } }; t.tolerance = 15; RunLoop.main.add(t, forMode: .common)
        build(); look(); slow()
    }
    func changed(from o: WallPrefs) { Sight.shared.changed(); if o.id != p.id { build(); if p.id.isEmpty || !p.still { putBack() } else { paint() } } else if o.still != p.still { p.still ? paint() : putBack() }; if o.saves != p.saves { pace() }; if o.folder != p.folder { look() } }

    /// A film an older version saved at 60 pictures a second is made again once, at 30, while the old one keeps playing.
    private func slow() {
        let id = p.id; guard Self.has(id) else { return }
        Task.detached(priority: .utility) {
            guard let t = try? await AVURLAsset(url: Self.film(id)).loadTracks(withMediaType: .video).first, let f = try? await t.load(.nominalFrameRate), f > 31 else { return }
            let d = Self.bench.appendingPathComponent(UUID().uuidString, isDirectory: true), to = d.appendingPathComponent("a.mov"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
            let ok = await FilmLoop.make(Self.film(id), from: nil, to: nil, to)
            await MainActor.run {
                defer { try? FileManager.default.removeItem(at: d) }; guard ok, self.p.id == id, self.veils.isEmpty, (try? FileManager.default.replaceItemAt(Self.film(id), withItemAt: to)) != nil else { return }
                self.parking?.cancel(); self.parking = nil; self.parked = nil; self.playing = ""; self.build()
            }
        }
    }

    // MARK: On the desktop

    private func load() {
        guard Self.has(p.id) else { player?.pause(); looper?.disableLooping(); looper = nil; player = nil; playing = ""; return }
        guard playing != p.id || player == nil else { return }; if playing != p.id { parked = nil }; looper?.disableLooping(); player?.pause()
        let q = AVQueuePlayer(); q.isMuted = true; q.volume = 0; q.preventsDisplaySleepDuringVideoPlayback = false; q.allowsExternalPlayback = false; let i = AVPlayerItem(url: Self.film(p.id)); i.preferredForwardBufferDuration = 1; looper = AVPlayerLooper(player: q, templateItem: i); player = q; playing = p.id; if let t = parked { q.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero); parked = nil }
    }
    static func window(_ r: NSRect, _ player: AVPlayer?) -> NSWindow {
        let w = NSWindow(contentRect: r, styleMask: .borderless, backing: .buffered, defer: false), v = FilmView(frame: NSRect(origin: .zero, size: r.size)); w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.ignoresMouseEvents = true; w.animationBehavior = .none; w.isExcludedFromWindowsMenu = true
        // Over the picture macOS draws, under the falling effects and the icons.
        w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow))); w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]; v.player = player; w.contentView = v; w.setFrame(r, display: false); return w
    }
    private func build() {
        guard started || KeyTap.quiet else { return }; load(); let old = back; back = []
        if let q = player, !KeyTap.quiet { let i = NSImage(contentsOf: Self.still(p.id))?.cgImage(forProposedRect: nil, context: nil, hints: nil); back = NSScreen.screens.map { s in let w = Self.window(s.frame, q); if let v = w.contentView as? FilmView { v.calm(Self.room(s), i, scale: s.backingScaleFactor); if v.room != nil { w.isOpaque = true; w.backgroundColor = .black } }; return w }; back.forEach { $0.orderFrontRegardless() } }
        old.forEach { $0.orderOut(nil); ($0.contentView as? FilmView)?.player = nil; $0.contentView = nil }; pace(); if !KeyTap.quiet { Depth.ready(p.id); WallWords.shared.picture(); WallWords.shared.refresh(); Vista.shared.changed() }
    }
    /// The part of a display between the Dock and the menu bar. A bar that hides itself takes nothing.
    static func room(_ s: NSScreen) -> CGRect { room(s.frame, s.visibleFrame) }
    static func room(_ f: CGRect, _ v: CGRect) -> CGRect {
        func some(_ x: CGFloat) -> CGFloat { x > 12 ? x : 0 }; let l = some(v.minX - f.minX), r = some(f.maxX - v.maxX), b = some(v.minY - f.minY), t = some(f.maxY - v.maxY)
        return CGRect(x: l, y: b, width: f.width - l - r, height: f.height - b - t)
    }
    /// It plays only while someone can see it.
    static func plays(seen: Bool, away: Bool, low: Bool, battery: Bool, saves: Bool) -> Bool { seen && !away && !low && !(battery && saves) }
    func rest(_ v: Bool, _ why: String = "game") { if v { away.insert(why) } else { away.remove(why) }; pace() }
    private func pace() {
        guard player != nil || parked != nil else { return }; let b = Battery.shared
        let go = Self.plays(seen: KeyTap.quiet || !veils.isEmpty || back.contains { $0.occlusionState.contains(.visible) }, away: !away.subtracting(veils.isEmpty ? [] : ["covered"]).isEmpty, low: ProcessInfo.processInfo.isLowPowerModeEnabled, battery: b.present && !b.plugged, saves: p.saves)
        if go {
            parking?.cancel(); parking = nil; if player == nil { load(); back.forEach { ($0.contentView as? FilmView)?.player = player } }
            if let q = player, q.rate != 1 { q.play() }
        } else if let q = player {
            if q.rate != 0 { q.pause() }
            if parking == nil, !KeyTap.quiet { let w = DispatchWorkItem { [weak self] in self?.park() }; parking = w; DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: w) }
        }
    }
    /// Puts a film nobody has watched for a while away, with the program that decodes it, and leaves the picture it stopped at.
    private func park() {
        guard let q = player, q.rate == 0, veils.isEmpty, let a = q.currentItem?.asset else { parking = nil; return }
        let t = q.currentTime(), g = AVAssetImageGenerator(asset: a); g.appliesPreferredTrackTransform = true; g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 30)
        g.generateCGImageAsynchronously(for: t) { [weak self] i, _, _ in DispatchQueue.main.async {
            guard let self, self.parking != nil, self.player === q, q.rate == 0, self.veils.isEmpty, let i else { self?.parking = nil; return }
            self.parking = nil; self.back.forEach { let v = $0.contentView as? FilmView; v?.hold(i); v?.player = nil }
            self.looper?.disableLooping(); self.looper = nil; q.removeAllItems(); self.player = nil; self.parked = t
        } }
    }

    // MARK: On the Lock Screen

    /// The part of the Lock Screen where the film moves: under the small icons at the top and above the password field, so those stay macOS's own.
    static func band(_ s: CGSize) -> CGRect { let k = LockPlan.scale(s.height), top = max(30, 34 * k), low = s.height * (1 - LockPlan.reach) + 30 * k; return CGRect(x: 0, y: low, width: s.width, height: s.height - top - low) }
    /// The same film over the picture macOS draws, and every click goes through.
    /// It plays in a plain rectangle, and the still picture fades it out at the top and the bottom. Cutting a hole into the moving film itself looked the same and kept the graphics chip at 43%.
    @MainActor static func veil(_ r: NSRect, _ player: AVPlayer?, _ id: String, picture: CGImage? = nil, mask: CGImage? = nil) -> NSWindow {
        let b = band(r.size), w = window(b.offsetBy(dx: r.minX, dy: r.minY), player); w.level = .mainMenu; w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        guard let v = w.contentView as? FilmView else { return w }; v.whole = CGRect(x: 0, y: -b.minY, width: r.width, height: r.height)
        if let picture { v.hold(picture) }
        if let i = picture ?? NSImage(contentsOf: still(id))?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let k = LockPlan.scale(r.height), top = 30 * k, low = 90 * k, z = NSScreen.main?.backingScaleFactor ?? 2
            for (f, from, to) in [(CGRect(x: 0, y: b.maxY - top, width: r.width, height: top), CGPoint(x: 0, y: b.maxY), CGPoint(x: 0, y: b.maxY - top)), (CGRect(x: 0, y: b.minY, width: r.width, height: low), CGPoint(x: 0, y: b.minY), CGPoint(x: 0, y: b.minY + low))] {
                guard let c = FilmView.edge(i, r.size, f, from, to, z) else { continue }; let l = CALayer(); l.contents = c; l.frame = f.offsetBy(dx: 0, dy: -b.minY); v.layer?.addSublayer(l)
            }
        }
        let c = Depth.clock(r.size, id, mask: mask); c.frame.origin.y -= b.minY; v.addSubview(c); return w
    }
    /// Where the film shows: everywhere but the password field at the bottom and the icons at the top right, with soft edges.
    static func gap(_ s: CGSize) -> CGImage? {
        let q: CGFloat = 4, w = Int(s.width / q), h = Int(s.height / q); guard w > 8, h > 8, let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.setFillColor(CGColor(gray: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); c.setBlendMode(.destinationOut); let g = CGGradient(colorsSpace: nil, colors: [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)] as CFArray, locations: [0, 0.7, 1])!
        // From the top left, in points.
        for o in open(s) { c.saveGState(); c.translateBy(x: o.midX / q, y: CGFloat(h) - o.midY / q); c.scaleBy(x: o.width / 2 / q, y: o.height / 2 / q); c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: []); c.restoreGState() }
        return c.makeImage()
    }
    static func open(_ s: CGSize) -> [CGRect] { let k = LockPlan.scale(s.height), top = s.height * LockPlan.reach; return [CGRect(x: s.width / 2 - 330 * k, y: top - 30 * k, width: 660 * k, height: (s.height - top) * 2 + 60 * k), CGRect(x: s.width - 330 * k, y: -50 * k, width: 480 * k, height: 130 * k)] }
    @MainActor private func lock() {
        away.insert("lock"); if p.lock, p.still, parked != nil { load(); back.forEach { ($0.contentView as? FilmView)?.player = player } }
        if p.lock, p.still, let q = player, veils.isEmpty {
            let l = NSScreen.screens.map { Self.veil($0.frame, q, p.id) }; l.forEach { $0.orderFrontRegardless() }
            if l.allSatisfy({ onset_raise_above_lock(Int32($0.windowNumber)) }) { veils = l; away.remove("lock") } else { l.forEach(Self.shut) }
        } else if p.id.isEmpty, Tools.shared.text.on, Tools.shared.text.lock, veils.isEmpty {
            // Your own picture, standing still, with the words in place of the clock of macOS.
            let m = Tools.shared.text.depth ? WallWords.mask() : nil, l = NSScreen.screens.compactMap { s in Wallpaper.place(s).flatMap { Wallpaper.read($0, most: 3840) }.map { Self.veil(s.frame, nil, "", picture: $0, mask: m) } }; l.forEach { $0.orderFrontRegardless() }
            if l.allSatisfy({ onset_raise_above_lock(Int32($0.windowNumber)) }) { veils = l } else { l.forEach(Self.shut) }
        }; pace()
    }
    private func unlock() {
        away.remove("lock"); let l = veils; veils = []; pace()
        NSAnimationContext.runAnimationGroup({ c in c.duration = 0.28; l.forEach { $0.animator().alphaValue = 0 } }, completionHandler: { l.forEach(Self.shut) })
    }
    private static func shut(_ w: NSWindow) { w.orderOut(nil); (w.contentView as? FilmView)?.player = nil; w.contentView = nil }

    // MARK: Looking before choosing

    /// Plays a card while the pointer rests on it. A film from the gallery streams, one of yours is read where it is, and nothing is saved.
    func peek(_ c: Clip?) {
        tasteSoon?.cancel(); if let o = tasteEnd { NotificationCenter.default.removeObserver(o); tasteEnd = nil }; taste?.pause(); taste?.replaceCurrentItem(with: nil); taste = nil; near = nil
        guard let c, let u = URL(string: c.url), c.own && u.isFileURL || ClipShelf.safe(u) else { return }
        let g = DispatchWorkItem { [weak self] in
            guard let self else { return }; let i = AVPlayerItem(url: u), q = AVPlayer(playerItem: i), from = CMTime(seconds: c.from ?? 0, preferredTimescale: 600); i.preferredForwardBufferDuration = 2
            q.isMuted = true; q.volume = 0; q.preventsDisplaySleepDuringVideoPlayback = false; q.allowsExternalPlayback = false; if c.from != nil { q.seek(to: from) }
            self.tasteEnd = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: i, queue: .main) { [weak q] _ in q?.seek(to: from); q?.play() }
            self.taste = q; self.near = c.id; q.play()
        }; tasteSoon = g; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: g)
    }

    // MARK: A folder of your own

    func pickFolder() { let o = NSOpenPanel(); o.canChooseFiles = false; o.canChooseDirectories = true; o.message = "Choose a folder of videos. They stay where they are."; o.prompt = "Show"; if o.runModal() == .OK, let u = o.url { Tools.shared.wall.folder = u.path } }
    func look() {
        guard let d = p.folder else { found = []; return }
        Task.detached(priority: .utility) { let l = Self.list(URL(fileURLWithPath: d)); await MainActor.run { if self.p.folder == d { self.found = l } }; for c in l { await Self.snap(c) }; await MainActor.run { self.objectWillChange.send() } }
    }
    static func list(_ d: URL) -> [Clip] {
        let all = ((try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles])) ?? []).filter { film(at: $0) }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        var seen = Set<String>(); return all.prefix(500).compactMap { u in
            let n = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0; guard let h = try? FileHandle(forReadingFrom: u) else { return nil }; defer { try? h.close() }; try? h.seek(toOffset: UInt64(n / 2)); let mark = "\(n)-" + ((try? h.read(upToCount: 4096)) ?? Data()).base64EncodedString()
            guard seen.insert(mark).inserted else { return nil } // the same film twice
            let id = SHA256.hash(data: Data(u.path.utf8)).prefix(6).map { String(format: "%02x", $0) }.joined(); return Clip(id: "mine-f" + id, title: title(u), group: "Yours", url: u.absoluteString, mb: Double(n) / 1e6)
        }
    }
    /// "dark-knight-live-wallpaper-4k-site-com" reads as "Dark knight".
    static func title(_ u: URL) -> String {
        var n = u.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "[-_]?[a-z0-9]+-(com|net|org)\\b", with: "", options: .regularExpression).replacingOccurrences(of: "\\.\\d+x\\d+", with: "", options: .regularExpression)
        n = n.replacingOccurrences(of: "[-_]+(live|animated|wallpaper|loop|4k|8k|hd)(?=[-_ ]|$)", with: "", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: "[-_]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        if n.lowercased().hasSuffix(" copy") { n = String(n.dropLast(5)) }; if n.isEmpty || n.range(of: "^[\\d ]+$", options: .regularExpression) != nil { return "Untitled video" }; return n.prefix(1).uppercased() + n.dropFirst()
    }
    /// A small picture for the card, a few dozen KB.
    private static func snap(_ c: Clip) async {
        let to = folder.appendingPathComponent("Previews/\(c.id).jpg"); guard !FileManager.default.fileExists(atPath: to.path), let u = URL(string: c.url) else { return }; try? FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: u)); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 640, height: 640)
        if let i = try? await g.image(at: CMTime(seconds: 1, preferredTimescale: 600)).image, let j = NSBitmapImageRep(cgImage: i).representation(using: .jpeg, properties: [.compressionFactor: 0.72]) { try? j.write(to: to) }
    }

    // MARK: Choosing

    func choose(_ c: Clip) {
        peek(nil); problem = nil; if coming?.id == c.id { return }; cancel(); if Self.has(c.id) { wear(c); return }
        guard let u = URL(string: c.url) else { problem = "That address doesn't work."; return }
        if c.own, u.isFileURL { coming = c; prepare(u, c); return }
        guard ClipShelf.safe(u) else { problem = "That address doesn't work."; return }
        coming = c; share = 0; word = "Downloading"; let t = web.downloadTask(with: u); task = t; t.resume()
    }
    func cancel() { turn += 1; task?.cancel(); task = nil; coming = nil; share = 0; word = "" }
    private func stop(_ why: String) { cancel(); problem = why }
    func urlSession(_ s: URLSession, task t: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest n: URLRequest, completionHandler f: @escaping (URLRequest?) -> Void) { f(n.url.map(ClipShelf.safe) == true ? n : nil) }
    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData _: Int64, totalBytesWritten n: Int64, totalBytesExpectedToWrite all: Int64) {
        guard t === task, let c = coming else { return }; let k = min(0.99, Double(n) / max(1, all > 0 ? Double(all) : c.mb * 1e6)) * 0.86; if k - share > 0.004 { share = k }; if n > 600_000_000 { stop("That video is too large.") }
    }
    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo u: URL) {
        guard t === task, let c = coming else { return }; let r = t.response as? HTTPURLResponse
        guard r?.statusCode == 200, r?.mimeType?.hasPrefix("video") == true || r?.mimeType == "application/octet-stream" else { stop(r?.statusCode == 429 ? "The site is busy. Try again in a minute." : "That one isn't available right now."); return }
        let to = Self.bench.appendingPathComponent(UUID().uuidString + ".mp4"); do { try FileManager.default.createDirectory(at: Self.bench, withIntermediateDirectories: true); try FileManager.default.moveItem(at: u, to: to) } catch { stop("There's no room to save it."); return }
        task = nil; prepare(to, c)
    }
    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError e: Error?) { guard t === task, let e = e as NSError?, e.code != NSURLErrorCancelled else { return }; stop(e.code == NSURLErrorNotConnectedToInternet ? "This Mac is offline." : "The download stopped. Try again.") }
    /// Makes it loop without a jump. Only a finished one moves in, so a half-finished one is never on the desktop.
    private func prepare(_ u: URL, _ c: Clip) {
        word = "Making it loop"; share = 0.88; let mark = turn, mine = c.own
        Task.detached(priority: .userInitiated) {
            let out = Self.bench.appendingPathComponent(UUID().uuidString, isDirectory: true), film = out.appendingPathComponent("a.mov"), still = out.appendingPathComponent("a.jpg"); try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
            let small = out.appendingPathComponent("s.mov"), src = await FilmLoop.shrink(u, to: small) ? small : u; var ok = await FilmLoop.make(src, from: c.from, to: c.to, film); if ok { ok = await FilmLoop.first(film, still) }; if !mine { try? FileManager.default.removeItem(at: u) }
            let good = ok; await MainActor.run {
                defer { try? FileManager.default.removeItem(at: out) }; guard mark == self.turn else { return }; guard good else { self.stop("macOS can't play that video. MP4 and MOV work best."); return }
                let f = FileManager.default; for (a, b) in [(film, Self.film(c.id)), (still, Self.still(c.id))] { try? f.removeItem(at: b); try? f.moveItem(at: a, to: b) }
                self.cancel(); if Self.has(c.id) { self.wear(c) } else { self.problem = "There's no room to save it." }
            }
        }
    }
    private func wear(_ c: Clip) { Tools.shared.wall.id = c.id; tidy(); Haptic.tap(.levelChange) }
    func remove() { cancel(); Tools.shared.wall.id = ""; tidy() }
    /// Only the one in use stays, so wallpapers never fill the disk.
    private func tidy() { let keep = p.id; for u in (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? [] where ["mov", "jpg", "png"].contains(u.pathExtension) && u.lastPathComponent.prefix(while: { $0 != "." }) != keep { try? FileManager.default.removeItem(at: u) } }

    // MARK: Your own

    func pick() { let o = NSOpenPanel(); o.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie]; o.message = "Choose a video for your desktop. Up to its first minute is used."; o.prompt = "Use"; if o.runModal() == .OK, let u = o.url { add(u) } }
    /// Whether a file starts the way MP4 and MOV files do. A program or an archive with a video's name doesn't.
    static func film(at u: URL) -> Bool {
        guard ["mp4", "mov", "m4v"].contains(u.pathExtension.lowercased()), let h = try? FileHandle(forReadingFrom: u), let d = try? h.read(upToCount: 12), d.count == 12 else { return false }; try? h.close()
        return ["ftyp", "moov", "mdat", "wide", "free", "skip"].contains(String(decoding: d[4..<8], as: UTF8.self))
    }
    func add(_ u: URL) {
        guard Self.film(at: u) else { problem = "That isn't a real MP4 or MOV video, so Onset didn't open it."; return }
        problem = nil; let id = "mine-" + UUID().uuidString.prefix(8).lowercased()
        Task.detached(priority: .userInitiated) {
            let g = AVAssetImageGenerator(asset: AVURLAsset(url: u)); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 900, height: 900)
            guard let i = try? await g.image(at: CMTime(seconds: 0.2, preferredTimescale: 600)).image, let j = NSBitmapImageRep(cgImage: i).representation(using: .jpeg, properties: [.compressionFactor: 0.75]) else { await MainActor.run { self.problem = "macOS can't play that video. MP4 and MOV work best." }; return }
            let to = Self.folder.appendingPathComponent("Previews", isDirectory: true); try? FileManager.default.createDirectory(at: to, withIntermediateDirectories: true); try? j.write(to: to.appendingPathComponent(id + ".jpg"))
            await MainActor.run { let c = Clip(id: id, title: u.deletingPathExtension().lastPathComponent, group: "Yours", url: u.absoluteString); Tools.shared.wall.mine.insert(c, at: 0); self.choose(c) }
        }
    }
    func forget(_ c: Clip) { if p.id == c.id { remove() }; Tools.shared.wall.mine.removeAll { $0.id == c.id }; try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent("Previews/\(c.id).jpg")) }

    // MARK: The still picture

    private static func key(_ s: NSScreen) -> String { "\((s.deviceDescription[.init("NSScreenNumber")] as? NSNumber)?.intValue ?? 0)" }
    /// The first moment becomes the picture macOS draws, so the Lock Screen, the menu bar and a resting video all match.
    private func paint() {
        guard !KeyTap.quiet, started, p.still, Self.has(p.id) else { return }; let u = Self.still(p.id), ws = NSWorkspace.shared; var was = p.before
        for s in NSScreen.screens { let old = ws.desktopImageURL(for: s); if old == u { continue }; if let o = old, !o.path.hasPrefix(Self.folder.path) { was[Self.key(s)] = o.path }; try? ws.setDesktopImageURL(u, for: s, options: [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue, .allowClipping: true]) }
        if was != p.before { Tools.shared.wall.before = was }
    }
    private func putBack() {
        guard !KeyTap.quiet, started else { return }; let ws = NSWorkspace.shared
        for s in NSScreen.screens where ws.desktopImageURL(for: s)?.path.hasPrefix(Self.folder.path) == true { if let o = p.before[Self.key(s)], FileManager.default.fileExists(atPath: o) { try? ws.setDesktopImageURL(URL(fileURLWithPath: o), for: s, options: [:]) } }
    }
}

/// Cuts a quiet stretch out of a video and blends its end into its start, so it runs on without a jump. No sound.
enum FilmLoop {
    static let fade = 1.4
    /// At most 30 pictures a second. Each one makes macOS draw the display again, so a film at 60 costs the graphics chip far more. Exactly 30 lands evenly on every display.
    static func pace(_ fps: Float) -> Float { fps > 31 ? 30 : max(24, fps) }
    /// A quick film doesn't lose every second picture. Each new one holds that moment and the one a sixtieth of a second later, the way a film camera's open shutter does, so movement flows instead of stepping. It is done once, while the film is saved.
    static let shutter = CMTime(value: 100, timescale: 6000)
    static func make(_ from: URL, from a: Double?, to b: Double?, _ to: URL) async -> Bool {
        let v = AVURLAsset(url: from, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]); guard let t = try? await v.loadTracks(withMediaType: .video).first, let d = try? await v.load(.duration).seconds, let turned = try? await t.load(.preferredTransform), let s0 = try? await t.load(.naturalSize), let fps = try? await t.load(.nominalFrameRate), d > 1 else { return false }
        let whole = a == nil && b == nil && d <= 75, loops = whole ? await closes(v, d, fps) : false, a = max(0, a ?? 0), b = loops ? d : min(d - 0.05, b ?? min(d, 60)); guard b - a > 1 else { return false }; let f = loops ? 0 : min(fade, (b - a) / 4), quick = fps > 31, long = quick ? ((b - a - f) * 30).rounded(.down) / 30 : b - a - f; func at(_ s: Double) -> CMTime { CMTime(seconds: s, preferredTimescale: 6000) }
        let c = AVMutableComposition(); guard let one = c.addMutableTrack(withMediaType: .video, preferredTrackID: 1), let two = c.addMutableTrack(withMediaType: .video, preferredTrackID: 2) else { return false }
        do { try one.insertTimeRange(CMTimeRange(start: at(a + f), end: at(b)), of: t, at: .zero); if f > 0 { try two.insertTimeRange(CMTimeRange(start: at(a), end: at(a + f)), of: t, at: at(long - f)) } } catch { return false }
        // The same two again, a moment later. A film that already loops borrows that last moment from its start.
        var late: [AVMutableCompositionTrack] = []; if quick, let x = c.addMutableTrack(withMediaType: .video, preferredTrackID: 3), let y = c.addMutableTrack(withMediaType: .video, preferredTrackID: 4) {
            do { let end = min(at(b) + shutter, at(d)), from = at(a + f) + shutter; try x.insertTimeRange(CMTimeRange(start: from, end: end), of: t, at: .zero); if end - from < at(long) { try x.insertTimeRange(CMTimeRange(start: loops ? .zero : end - shutter, duration: shutter), of: t, at: end - from) }; if f > 0 { try y.insertTimeRange(CMTimeRange(start: at(a) + shutter, end: at(a + f) + shutter), of: t, at: at(long - f)) }; late = [x, y] } catch { return false }
        }
        let box = CGRect(origin: .zero, size: s0).applying(turned), size = CGSize(width: abs(box.width), height: abs(box.height)), k = min(1, 2560 / size.width), out = CGSize(width: (size.width * k / 2).rounded() * 2, height: (size.height * k / 2).rounded() * 2), place = turned.concatenating(CGAffineTransform(translationX: -box.minX, y: -box.minY)).concatenating(CGAffineTransform(scaleX: k, y: k))
        let plan = AVMutableVideoComposition(); plan.renderSize = out; plan.frameDuration = CMTime(value: 100, timescale: CMTimeScale((pace(fps) * 100).rounded()))
        let first = AVMutableVideoCompositionLayerInstruction(assetTrack: one), second = AVMutableVideoCompositionLayerInstruction(assetTrack: two); first.setTransform(place, at: .zero); second.setTransform(place, at: .zero); if f > 0 { first.setOpacityRamp(fromStartOpacity: 1, toEndOpacity: 0, timeRange: CMTimeRange(start: at(long - f), end: at(long))) }
        let i = AVMutableVideoCompositionInstruction(); i.timeRange = CMTimeRange(start: .zero, duration: at(long)); i.layerInstructions = f > 0 ? [first, second] : [first]
        if late.count == 2 {
            let x = AVMutableVideoCompositionLayerInstruction(assetTrack: late[0]), y = AVMutableVideoCompositionLayerInstruction(assetTrack: late[1]), m = AVMutableVideoCompositionLayerInstruction(assetTrack: one); [x, y, m].forEach { $0.setTransform(place, at: .zero) }
            // Half of each pair, with the end fading into the start: the shares of the four pictures always add up to one.
            x.setOpacity(0.5, at: .zero); y.setOpacity(0.5, at: .zero); if f > 0 { let n = 12; for k in 0..<n { func share(_ q: Int) -> Float { let v = 1 - Float(q) / Float(n); return v / (2 - v) }; let r = CMTimeRange(start: at(long - f + f * Double(k) / Double(n)), end: at(long - f + f * Double(k + 1) / Double(n))); m.setOpacityRamp(fromStartOpacity: share(k), toEndOpacity: share(k + 1), timeRange: r); x.setOpacityRamp(fromStartOpacity: (1 - Float(k) / Float(n)) / 2, toEndOpacity: (1 - Float(k + 1) / Float(n)) / 2, timeRange: r) } }
            i.layerInstructions = f > 0 ? [x, m, y, second] : [x, m]
        }
        plan.instructions = [i]
        for preset in [AVAssetExportPresetHEVCHighestQuality, AVAssetExportPresetHighestQuality] {
            guard let e = AVAssetExportSession(asset: c, presetName: preset) else { continue }; try? FileManager.default.removeItem(at: to); e.outputURL = to; e.outputFileType = .mov; e.videoComposition = plan; e.timeRange = CMTimeRange(start: .zero, duration: at(long)); e.fileLengthLimit = Int64(long * 2_200_000); e.shouldOptimizeForNetworkUse = false
            await e.export(); if e.status == .completed { return true }
        }
        return false
    }
    /// Anything larger than 4K is made smaller first, one picture at a time, so a huge film never fills the memory. False when that isn't needed.
    static func shrink(_ u: URL, to: URL) async -> Bool {
        let v = AVURLAsset(url: u); guard let t = try? await v.loadTracks(withMediaType: .video).first, let s = try? await t.load(.naturalSize), let turned = try? await t.load(.preferredTransform), s.width > 4100 || s.height > 4100, let r = try? AVAssetReader(asset: v), let w = try? AVAssetWriter(outputURL: to, fileType: .mov) else { return false }
        let k = 2560 / max(s.width, s.height), x = Int(s.width * k / 2) * 2, y = Int(s.height * k / 2) * 2, i = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: x, AVVideoHeightKey: y, AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 30_000_000]]); i.transform = turned
        let o = AVAssetReaderTrackOutput(track: t, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferWidthKey as String: x, kCVPixelBufferHeightKey as String: y]); o.alwaysCopiesSampleData = false; r.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: 76, preferredTimescale: 600))
        guard r.canAdd(o), w.canAdd(i) else { return false }; r.add(o); w.add(i); guard r.startReading(), w.startWriting() else { return false }; w.startSession(atSourceTime: .zero)
        while r.status == .reading { if Task.isCancelled { r.cancelReading(); w.cancelWriting(); return false }; if !i.isReadyForMoreMediaData { try? await Task.sleep(nanoseconds: 2_000_000); continue }; let more = autoreleasepool { () -> Bool in guard let b = o.copyNextSampleBuffer() else { return false }; return i.append(b) }; if !more { break } }
        i.markAsFinished(); await w.finishWriting(); return r.status == .completed && w.status == .completed
    }
    /// Whether the last moment already runs into the first one, so nothing has to be blended.
    static func closes(_ v: AVAsset, _ d: Double, _ fps: Float) async -> Bool {
        let g = AVAssetImageGenerator(asset: v); g.maximumSize = CGSize(width: 96, height: 96); g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero; let s = 1 / Double(max(fps, 1))
        func look(_ t: Double) async -> [UInt8]? { guard let i = try? await g.image(at: CMTime(seconds: max(0, t), preferredTimescale: 6000)).image else { return nil }; var b = [UInt8](repeating: 0, count: 64 * 40); CGContext(data: &b, width: 64, height: 40, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)?.draw(i, in: CGRect(x: 0, y: 0, width: 64, height: 40)); return b }
        func gap(_ a: [UInt8], _ b: [UInt8]) -> Double { Double(zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Double(a.count) }
        guard let a = await look(0), let n = await look(s * 1.5), let z = await look(d - s * 1.5) else { return false }; return gap(z, a) < max(1.6, gap(a, n) * 3)
    }
    static func first(_ film: URL, _ to: URL) async -> Bool {
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: film)); g.appliesPreferredTrackTransform = true; g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
        guard let c = try? await g.image(at: .zero).image, let j = NSBitmapImageRep(cgImage: c).representation(using: .jpeg, properties: [.compressionFactor: 0.9]) else { return false }; return (try? j.write(to: to)) != nil
    }
}


// MARK: The gallery

struct WallpaperPage: View {
    @ObservedObject var t = Tools.shared
    @ObservedObject var w = LiveWall.shared
    @State private var shelf = "All"
    @State private var over = false
    private var mine: [Clip] { t.wall.mine + w.found }
    private var list: [Clip] { shelf == "All" ? mine + ClipShelf.all : shelf == "Favorites" ? (mine + ClipShelf.all).filter { t.wall.hearts.contains($0.id) } : shelf == "Yours" ? mine : ClipShelf.all.filter { $0.group == shelf } }
    var body: some View {
        let now = ClipShelf.find(t.wall.id)
        Scroll {
            hero(now)
            if let e = w.problem { Label(e, systemImage: "exclamationmark.triangle").font(.system(size: 12.5)).foregroundStyle(Theme.ember) }
            WordsEditor()
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 10) {
                chip("All", nil, mine.count + ClipShelf.all.count); chip("Favorites", "heart.fill", t.wall.hearts.count); chip("Yours", nil, mine.count)
                ForEach(ClipShelf.groups, id: \.self) { g in chip(g, nil, ClipShelf.all.filter { $0.group == g }.count) }
            } }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 360), spacing: 14)], spacing: 14) {
                ForEach(list) { c in ClipCard(c: c, on: t.wall.id == c.id, share: w.coming?.id == c.id ? w.share : nil, film: w.near == c.id ? w.taste : nil) }
                if shelf == "Yours" || shelf == "All" { Button { w.pick() } label: { VStack(spacing: 8) { Image(systemName: "plus").font(.system(size: 20, weight: .semibold)); Text("Add a video").font(.system(size: 13.5, weight: .bold)) }.frame(maxWidth: .infinity, minHeight: 132, maxHeight: .infinity).card(26) }.buttonStyle(Press()) }
            }
            Panel {
                HStack { label("A folder of videos", t.wall.folder.map { "\(w.found.count) from \(($0 as NSString).lastPathComponent). They stay where they are" } ?? "Shows every video in it here, without copying them"); Spacer(); if t.wall.folder != nil { Button("Remove") { t.wall.folder = nil } }; Button(t.wall.folder == nil ? "Choose" : "Change") { w.pickFolder() } }
                Toggle(isOn: $t.wall.still) { label("Match the still picture", "The Lock Screen and the menu bar show the first moment of the video. Off puts your own picture back") }
                if t.wall.still { Toggle(isOn: $t.wall.lock) { label("Move on the Lock Screen", "The video plays there too. Your password field stays as macOS draws it") } }
                Toggle(isOn: $t.wall.saves) { label("Rest on battery", "It always rests in Low Power Mode, behind full screens and while the display sleeps") }
                HStack { label("Snow, rain and more", "Effects that fall over any wallpaper"); Spacer(); Button("Choose") { MainWindow.shared.nav.part = .desktop; MainWindow.shared.nav.page = .appearance } }
            }.toggleStyle(Trailing())
        }.onDrop(of: [.fileURL], isTargeted: $over) { l in Shelf.each(l) { u in if UTType(filenameExtension: u.pathExtension)?.conforms(to: .movie) == true { w.add(u) } } }.onDisappear { w.peek(nil) }
    }
    private func chip(_ n: String, _ s: String?, _ k: Int) -> some View { PageChip(title: n, symbol: s, badge: "\(k)", on: shelf == n) { withAnimation(Island.calm ? nil : .easeOut(duration: 0.18)) { shelf = n } } }
    /// The one in use, moving, as large as the page.
    private func hero(_ now: Clip?) -> some View {
        ZStack(alignment: .bottomLeading) {
            if now != nil { FilmStage(player: w.stage) } else { PeakPhoto() }
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom).allowsHitTesting(false)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) { Text(now?.title ?? "Your desktop, moving").font(.system(size: 25, weight: .bold)); Text(now.map { $0.by.isEmpty ? "Your own video" : "By \($0.by), \($0.licence)" } ?? "Choose one below, or drop a video here").font(.system(size: 12.5, weight: .medium)).opacity(0.85) }
                Spacer()
                if let c = w.coming { HStack(spacing: 9) { Text("\(w.word) \(c.title)").lineLimit(1); ProgressView(value: w.share).frame(width: 80).tint(.white); Button { w.cancel() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }.buttonStyle(.plain).accessibilityLabel("Cancel") }.font(.system(size: 12, weight: .semibold)).padding(.horizontal, 14).frame(height: 34).background { GlassSheet(corner: 17, pool: 0.35) } }
                else if now != nil { Button { w.remove() } label: { Text("Turn off").font(.system(size: 13, weight: .semibold)).padding(.horizontal, 16).frame(height: 34).background { GlassSheet(corner: 17, pool: 0.35) }.contentShape(Capsule()) }.buttonStyle(Press()) }
            }.foregroundStyle(.white).padding(20)
        }.frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous)).overlay { Rim(corner: 32, strength: over ? 2 : 1) }
    }
}
/// A large rounded picture with a bright rim and its name at the bottom left.
private struct ClipCard: View {
    let c: Clip, on: Bool, share: Double?, film: AVPlayer?
    @ObservedObject private var t = Tools.shared
    @State private var near = false
    var body: some View {
        let loved = t.wall.hearts.contains(c.id)
        Button { LiveWall.shared.choose(c) } label: {
            ZStack(alignment: .bottomLeading) {
                Color(white: 0.2); if let i = ClipShelf.picture(c) { Image(nsImage: i).resizable().interpolation(.high).scaledToFill().frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity) }
                if let film { FilmStage(player: film).allowsHitTesting(false) }
                LinearGradient(colors: [.clear, .black.opacity(0.62)], startPoint: .center, endPoint: .bottom)
                HStack(alignment: .bottom) { VStack(alignment: .leading, spacing: 1) { Text(c.title).font(.system(size: 14.5, weight: .bold)).lineLimit(1); if near || on { Text(on ? "On your desktop" : c.own ? "Your video" : "\(c.by), \(Int(c.mb.rounded())) MB").font(.system(size: 11, weight: .medium)).opacity(0.85).lineLimit(1) } }; Spacer(); if on { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.black).frame(width: 24, height: 24).background(.white, in: Circle()) } }.padding(14)
                if let s = share { ZStack { Color.black.opacity(0.45); Circle().trim(from: 0, to: max(0.03, s)).stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 40, height: 40) } }
            }.foregroundStyle(.white).aspectRatio(1.6, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous)).overlay { Rim(corner: 26, strength: near || on ? 1.8 : 1) }.contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }.buttonStyle(Press()).accessibilityLabel(c.title).accessibilityAddTraits(on ? .isSelected : [])
            .overlay(alignment: .topTrailing) { if near || loved { Button { if loved { t.wall.hearts.removeAll { $0 == c.id } } else { t.wall.hearts.append(c.id) } } label: { Image(systemName: loved ? "heart.fill" : "heart").font(.system(size: 12, weight: .bold)).foregroundStyle(loved ? Color(red: 0.45, green: 0.45, blue: 0.45) : .white).frame(width: 28, height: 28).background(.black.opacity(0.4), in: Circle()) }.buttonStyle(Press()).padding(10).accessibilityLabel(loved ? "Remove from favorites" : "Add to favorites") } }
            .onHover { near = $0; if !on { LiveWall.shared.peek($0 ? c : nil) } }.contextMenu { if let u = URL(string: c.page), !c.page.isEmpty { Button("About this video") { NSWorkspace.shared.open(u) } }; if c.own, !c.id.hasPrefix("mine-f") { Button("Remove from the gallery") { LiveWall.shared.forget(c) } } }
    }
}
