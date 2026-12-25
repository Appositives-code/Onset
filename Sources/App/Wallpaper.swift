import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// A video of your own behind the desktop icons and on the Lock Screen, and weather that falls over the desktop.

struct WallPrefs: Codable, Equatable {
    var on = false, file = "", name = "", lock = true, still = true, saves = false
    var fall = Fall.none, amount = 0.5, wind = 0.15, front = false, fallLock = true
    /// The pictures that were there before, by display, to put back later.
    var before: [String: String] = [:]
    /// Without what only means something on this Mac, for a settings file.
    var shared: WallPrefs { var w = self; w.on = false; w.file = ""; w.name = ""; w.before = [:]; return w }
}

/// What falls, floats or drifts over the desktop. Every piece is drawn here, and the graphics chip moves them all by itself.
enum Fall: String, Codable, CaseIterable, Identifiable {
    case none, snow, rain, storm, leaves, petals, fireflies, bubbles, confetti
    var id: String { rawValue }
    var title: String { ["none": "Nothing", "snow": "Snow", "rain": "Rain", "storm": "Storm", "leaves": "Autumn", "petals": "Blossom", "fireflies": "Fireflies", "bubbles": "Bubbles", "confetti": "Confetti"][rawValue]! }
    var symbol: String { ["none": "circle.slash", "snow": "snowflake", "rain": "cloud.rain", "storm": "cloud.bolt.rain", "leaves": "leaf", "petals": "camera.macro", "fireflies": "sparkles", "bubbles": "bubbles.and.sparkles", "confetti": "party.popper"][rawValue]! }

    private static func draw(_ w: CGFloat, _ h: CGFloat, _ f: (CGContext, CGRect) -> Void) -> CGImage? {
        guard let c = CGContext(data: nil, width: Int(w * 2), height: Int(h * 2), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.scaleBy(x: 2, y: 2); f(c, CGRect(x: 0, y: 0, width: w, height: h)); return c.makeImage()
    }
    private static func glow(_ z: CGFloat, _ core: CGFloat) -> CGImage? {
        draw(z, z) { c, r in
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [CGColor(red: 1, green: 1, blue: 1, alpha: 1), CGColor(red: 1, green: 1, blue: 1, alpha: 0.85), CGColor(red: 1, green: 1, blue: 1, alpha: 0)] as CFArray, locations: [0, core, 1])!
            let m = CGPoint(x: r.midX, y: r.midY); c.drawRadialGradient(g, startCenter: m, startRadius: 0, endCenter: m, endRadius: z / 2, options: [])
        }
    }
    static let flake = glow(16, 0.35), spark = glow(28, 0.12)
    static let drop = draw(3, 34) { c, r in
        c.addPath(CGPath(roundedRect: r.insetBy(dx: 0.8, dy: 0), cornerWidth: 0.7, cornerHeight: 0.7, transform: nil)); c.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [CGColor(red: 1, green: 1, blue: 1, alpha: 0.9), CGColor(red: 1, green: 1, blue: 1, alpha: 0)] as CFArray, locations: [0, 1])!
        c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: r.height), options: [])
    }
    static let leaf = draw(26, 26) { c, r in
        c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); c.move(to: CGPoint(x: 3, y: 3)); c.addCurve(to: CGPoint(x: 23, y: 23), control1: CGPoint(x: 2, y: 17), control2: CGPoint(x: 12, y: 24)); c.addCurve(to: CGPoint(x: 3, y: 3), control1: CGPoint(x: 24, y: 12), control2: CGPoint(x: 17, y: 2)); c.fillPath()
        c.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.22)); c.setLineWidth(1); c.move(to: CGPoint(x: 1, y: 1)); c.addLine(to: CGPoint(x: 19, y: 19)); c.strokePath()
    }
    static let petal = draw(18, 18) { c, r in
        c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); c.move(to: CGPoint(x: 9, y: 1)); c.addCurve(to: CGPoint(x: 11, y: 17), control1: CGPoint(x: 19, y: 6), control2: CGPoint(x: 17, y: 16)); c.addLine(to: CGPoint(x: 9, y: 14.5)); c.addLine(to: CGPoint(x: 7, y: 17)); c.addCurve(to: CGPoint(x: 9, y: 1), control1: CGPoint(x: 1, y: 16), control2: CGPoint(x: -1, y: 6)); c.fillPath()
    }
    static let bubble = draw(40, 40) { c, r in
        c.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.7)); c.setLineWidth(1.4); c.strokeEllipse(in: r.insetBy(dx: 1.5, dy: 1.5)); c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.1)); c.fillEllipse(in: r.insetBy(dx: 2, dy: 2))
        c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.75)); c.fillEllipse(in: CGRect(x: 11, y: 25, width: 7, height: 5))
    }
    static let paper = draw(8, 13) { c, r in c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); c.fill(r) }

    private func cell(_ i: CGImage?, _ birth: Double, _ life: Double, _ speed: Double, _ scale: Double, _ color: Int = 0xffffff, alpha: Double = 1) -> CAEmitterCell {
        let c = CAEmitterCell(); c.contents = i; c.contentsScale = 2; c.birthRate = Float(birth); c.lifetime = Float(life); c.lifetimeRange = Float(life * 0.15); c.velocity = speed; c.velocityRange = speed * 0.25; c.scale = scale; c.scaleRange = scale * 0.35
        c.color = RGB(hex: color).ns.withAlphaComponent(alpha).cgColor; return c
    }
    /// The moving layer for a display of this size. Nothing gives nothing.
    func layer(_ s: CGSize, amount: Double, wind: Double) -> CALayer? {
        guard self != .none, s.width > 0, s.height > 0 else { return nil }
        let box = CALayer(), e = CAEmitterLayer(), n = Double(s.width) / 1500 * (0.25 + amount * 1.5), down = -Double.pi / 2, tall = Double(s.height), lean = wind * 0.7
        box.frame = CGRect(origin: .zero, size: s); box.masksToBounds = true; e.frame = box.bounds
        e.emitterShape = .line; e.emitterMode = .surface; e.emitterPosition = CGPoint(x: s.width * (0.5 - wind * 0.35), y: s.height + 30); e.emitterSize = CGSize(width: s.width * (1.25 + abs(wind) * 0.8), height: 1); e.seed = 7; var ahead = 12.0
        switch self {
        case .none: return nil
        case .snow:
            e.emitterCells = [(26.0, 34.0, 0.24, 0.55), (13, 58, 0.42, 0.8), (4, 92, 0.8, 0.95)].map { birth, speed, scale, a in
                let c = cell(Self.flake, birth * n, tall / speed * 1.25, speed, scale, alpha: a); c.emissionLongitude = down + lean; c.emissionRange = 0.5; c.xAcceleration = wind * 5; return c }; ahead = 30
        case .rain, .storm:
            let hard = self == .storm ? 1.6 : 1
            e.emitterCells = [(150.0, 900.0, 0.55, 0.28), (90, 1250, 0.9, 0.42)].map { birth, speed, scale, a in
                let c = cell(Self.drop, birth * n * hard, tall / speed * 1.3, speed, scale, 0xd6e6ff, alpha: a); c.scaleRange = 0.15; c.velocityRange = speed * 0.08; c.emissionLongitude = down + lean * 0.5; c.spin = 0; return c }; ahead = 3
            // The streaks lean with the wind, so the whole sheet of rain is turned a little.
            for c in e.emitterCells ?? [] { c.emissionLongitude = down }; e.setAffineTransform(CGAffineTransform(rotationAngle: lean * 0.5)); e.emitterSize.width = s.width * 1.7; e.emitterPosition = CGPoint(x: s.width / 2, y: s.height * 1.12)
            if self == .storm, !Island.calm {
                let f = CALayer(); f.frame = box.bounds; f.backgroundColor = CGColor(red: 0.86, green: 0.91, blue: 1, alpha: 1); f.opacity = 0; box.addSublayer(f)
                // Two soft flashes now and then, never bright or fast enough to be unpleasant.
                let a = CAKeyframeAnimation(keyPath: "opacity"); a.values = [0, 0, 0.20, 0.03, 0.13, 0, 0, 0.16, 0, 0]; a.keyTimes = [0, 0.30, 0.306, 0.325, 0.334, 0.375, 0.78, 0.788, 0.83, 1]; a.duration = 19; a.repeatCount = .infinity; a.isRemovedOnCompletion = false; f.add(a, forKey: "flash")
            }
        case .leaves:
            e.emitterCells = [0xd9722e, 0xb8432f, 0xe0a63a, 0x9a5b2c].map { let c = cell(Self.leaf, 1.3 * n, tall / 62 * 1.3, 62, 0.7, $0, alpha: 0.95); c.spin = 0.8; c.spinRange = 2.2; c.emissionLongitude = down + lean; c.emissionRange = 0.9; c.xAcceleration = wind * 9; return c }; ahead = 24
        case .petals:
            e.emitterCells = [0xffd3e0, 0xffb7cd, 0xffe9ef].map { let c = cell(Self.petal, 3.4 * n, tall / 52 * 1.3, 52, 0.62, $0, alpha: 0.92); c.spin = 0.6; c.spinRange = 2.6; c.emissionLongitude = down + lean; c.emissionRange = 1; c.xAcceleration = wind * 10; return c }; ahead = 26
        case .fireflies:
            e.emitterShape = .rectangle; e.emitterPosition = CGPoint(x: s.width / 2, y: s.height * 0.36); e.emitterSize = CGSize(width: s.width, height: s.height * 0.7); e.renderMode = .additive
            e.emitterCells = [0xf6ff8a, 0xffe08a].map { let c = cell(Self.spark, 5 * n, 6, 13, 0.4, $0, alpha: 0.95); c.emissionRange = .pi * 2; c.alphaSpeed = -0.17; c.velocityRange = 12; c.xAcceleration = wind * 3; c.yAcceleration = 1.5; return c }; ahead = 6
        case .bubbles:
            e.emitterPosition.y = -30; e.emitterPosition.x = s.width / 2
            e.emitterCells = [(3.0, 46.0, 0.5), (1.4, 64, 0.95)].map { birth, speed, scale in let c = cell(Self.bubble, birth * n, tall / speed * 1.25, speed, scale, alpha: 0.75); c.emissionLongitude = -down - lean * 0.6; c.emissionRange = 0.4; c.xAcceleration = wind * 4; return c }; ahead = 24
        case .confetti:
            e.emitterCells = [0xff5d73, 0xffc145, 0x4cc9a4, 0x5aa9ff, 0xb18cff].map { let c = cell(Self.paper, 5 * n, tall / 130 * 1.3, 130, 0.8, $0); c.spin = 2; c.spinRange = 5; c.emissionLongitude = down + lean; c.emissionRange = 0.6; c.xAcceleration = wind * 14; return c }; ahead = 12
        }
        // Begun a while ago, so the sky is already full when it appears.
        e.beginTime = CACurrentMediaTime() - ahead; box.addSublayer(e); return box
    }
}

/// A video, weather, or both, filling whatever it is put in.
final class WallSheet: NSView {
    private let film = AVPlayerLayer(); private var sky: CALayer?, made: (Fall, Double, Double, CGSize)?
    var fall = Fall.none, amount = 0.5, wind = 0.0
    override init(frame f: NSRect) { super.init(frame: f); let l = CALayer(); l.masksToBounds = true; layer = l; wantsLayer = true; film.videoGravity = .resizeAspectFill; film.actions = ["bounds": NSNull(), "position": NSNull()]; l.addSublayer(film) }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ p: NSPoint) -> NSView? { nil }
    var player: AVPlayer? { get { film.player } set { if film.player !== newValue { film.player = newValue }; film.isHidden = newValue == nil } }
    override func layout() { super.layout(); CATransaction.begin(); CATransaction.setDisableActions(true); film.frame = bounds; CATransaction.commit(); weather() }
    func weather() {
        let now = (fall, amount, wind, bounds.size); if let m = made, m == now { return }; made = now
        let old = sky; sky = fall.layer(bounds.size, amount: amount, wind: wind); if let s = sky { layer?.addSublayer(s) }; old?.removeFromSuperlayer()
    }
    /// Fades out toward the bottom, for the Lock Screen, where the password field is left alone.
    func fades() {
        let m = CAGradientLayer(); m.frame = bounds; m.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]; m.colors = [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 1)]; m.locations = [0, 0.16, 1]; m.startPoint = CGPoint(x: 0.5, y: 0); m.endPoint = CGPoint(x: 0.5, y: 1); layer?.mask = m
    }
}

final class LiveWall: ObservableObject {
    static let shared = LiveWall()
    @Published private(set) var problem: String?
    @Published private(set) var busy = false
    private var player: AVQueuePlayer?, looper: AVPlayerLooper?, playing: String?
    private var back: [NSWindow] = [], front: [NSWindow] = [], over: NSPanel?, asleep = false, started = false, tokens: [NSObjectProtocol] = []
    static var folder: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Onset/Wallpaper", isDirectory: true) }
    private var p: WallPrefs { Prefs.shared.wall }
    /// The video in use, if it is still there.
    var film: URL? { let u = Self.folder.appendingPathComponent(p.file); return !p.file.isEmpty && FileManager.default.fileExists(atPath: u.path) ? u : nil }
    var shows: Bool { p.on && film != nil }
    static let kinds: [UTType] = [.mpeg4Movie, .quickTimeMovie, .movie]

    func start() {
        guard !started else { return }; started = true; let c = NSWorkspace.shared.notificationCenter
        for (n, v) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.screensDidWakeNotification, false), (NSWorkspace.sessionDidResignActiveNotification, true), (NSWorkspace.sessionDidBecomeActiveNotification, false)] { tokens.append(c.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.asleep = v; self?.pace() }) }
        for n in [NSApplication.didChangeScreenParametersNotification] { tokens.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.build() }) }
        for n in [NSWindow.didChangeOcclusionStateNotification, .NSProcessInfoPowerStateDidChange] { tokens.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.pace() }) }
        build()
    }
    /// After any change in Settings.
    func changed(from o: WallPrefs) {
        guard started, o != p else { return }
        if o.on != p.on || o.file != p.file || o.front != p.front || (o.fall == .none) != (p.fall == .none) { build() } else { for v in (back + front).compactMap({ $0.contentView as? WallSheet }) { dress(v) }; pace() }
        if o.on, !p.on || !p.still { putBack() } else if p.on, p.still, !o.on || !o.still || o.file != p.file { paint() }
    }
    private func dress(_ v: WallSheet) { v.fall = p.fall; v.amount = p.amount; v.wind = p.wind; v.weather() }
    private func load() {
        guard shows, let u = film else { player?.pause(); looper?.disableLooping(); looper = nil; player = nil; playing = nil; return }
        guard playing != p.file else { return }; looper?.disableLooping(); let q = AVQueuePlayer(); q.isMuted = true; q.volume = 0; q.preventsDisplaySleepDuringVideoPlayback = false; q.allowsExternalPlayback = false
        looper = AVPlayerLooper(player: q, templateItem: AVPlayerItem(url: u)); player = q; playing = p.file
    }
    private func window(_ r: NSRect, _ level: Int) -> NSWindow {
        let w = NSWindow(contentRect: r, styleMask: .borderless, backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.ignoresMouseEvents = true; w.level = NSWindow.Level(rawValue: level)
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]; w.isExcludedFromWindowsMenu = true; w.contentView = WallSheet(frame: NSRect(origin: .zero, size: r.size)); w.setFrame(r, display: false); w.orderFrontRegardless(); return w
    }
    private func build() {
        load(); (back + front).forEach { $0.orderOut(nil); $0.close() }; back = []; front = []
        let falls = p.fall != .none, desk = Int(CGWindowLevelForKey(.desktopWindow)) + 1
        for s in NSScreen.screens {
            // Behind the icons, above the picture macOS draws.
            if shows || falls && !p.front { let w = window(s.frame, desk), v = w.contentView as! WallSheet; v.player = player; if !p.front { dress(v) }; back.append(w) }
            if falls, p.front { let w = window(s.frame, NSWindow.Level.mainMenu.rawValue - 1), v = w.contentView as! WallSheet; v.player = nil; dress(v); front.append(w) }
        }
        pace()
    }
    /// Plays only while someone can see it.
    private func pace() {
        let seen = over != nil || back.contains { $0.occlusionState.contains(.visible) }, b = Battery.shared, low = ProcessInfo.processInfo.isLowPowerModeEnabled || p.saves && b.present && !b.plugged
        let go = seen && !asleep && !low; if go { if player?.rate == 0 { player?.play() } } else if player?.rate != 0 { player?.pause() }
        for w in back + front { let hide = asleep || low; w.contentView?.layer?.speed = hide ? 0 : 1 }
    }

    // MARK: The Lock Screen

    /// The video, the weather, or both over the picture on the Lock Screen, down to where the password field begins. Returns whether it hides the clock macOS draws there.
    func locked() {
        guard Prefs.shared.lockScreen, let s = NSScreen.main else { return }; let video = shows && p.lock, falls = p.fall != .none && p.fallLock; guard video || falls else { return }
        let tall = s.frame.height * LockPlan.reach, r = NSRect(x: s.frame.minX, y: s.frame.maxY - tall, width: s.frame.width, height: tall)
        let w = NotchPanel(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false), v = WallSheet(frame: NSRect(origin: .zero, size: r.size))
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.ignoresMouseEvents = true; w.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1); w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        v.player = video ? player : nil; if falls { dress(v) }; v.fades(); v.autoresizingMask = [.width, .height]
        let box = NSView(frame: v.frame); box.addSubview(v)
        // The video lies over the clock macOS draws, so Onset draws one on it. The whole cover brings its own.
        if video { let k = LockPlan.scale(s.frame.height), h = NSHostingView(rootView: WallClock(k: k).padding(.top, LockPlan.clock * k).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).environment(\.colorScheme, .dark)); h.sizingOptions = []; h.frame = box.bounds; h.autoresizingMask = [.width, .height]; box.addSubview(h) }
        w.contentView = box; w.setFrame(r, display: true); w.orderFrontRegardless()
        guard onset_raise_above_lock(Int32(w.windowNumber)) || NotchController.showEverywhere else { w.close(); return }; over = w; pace()
    }
    func unlocked() {
        guard let w = over else { return }; over = nil; NSAnimationContext.runAnimationGroup({ c in c.duration = 0.28; w.animator().alphaValue = 0 }, completionHandler: { w.orderOut(nil); w.close() }); pace()
    }

    // MARK: Choosing

    func choose() { let o = NSOpenPanel(); o.allowedContentTypes = Self.kinds; o.message = "Choose a video for your desktop. MP4 and MOV work best."; o.prompt = "Use"; if o.runModal() == .OK, let u = o.url { use(u) } }
    /// Keeps a copy of its own, and lets the one before go, so only one video ever takes up space.
    func use(_ u: URL, name: String? = nil) {
        problem = nil; busy = true
        Task.detached(priority: .userInitiated) {
            let id = UUID().uuidString, ext = u.pathExtension.isEmpty ? "mp4" : u.pathExtension.lowercased(), to = Self.folder.appendingPathComponent(id + "." + ext); var fault: String?
            do {
                try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true); let a = AVURLAsset(url: u)
                if try await a.loadTracks(withMediaType: .video).isEmpty { fault = "There's no picture in that file." } else if try await !a.load(.isPlayable) { fault = "macOS can't play that video. Convert it to MP4 first." }
                if fault == nil {
                    try FileManager.default.copyItem(at: u, to: to); let g = AVAssetImageGenerator(asset: AVURLAsset(url: to)); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 3840, height: 3840)
                    if let c = try? await g.image(at: .zero).image, let j = NSBitmapImageRep(cgImage: c).representation(using: .jpeg, properties: [.compressionFactor: 0.88]) { try? j.write(to: Self.folder.appendingPathComponent(id + ".jpg")) }
                }
            } catch { fault = "That video couldn't be read." }
            let bad = fault; await MainActor.run {
                self.busy = false; self.problem = bad; guard bad == nil else { try? FileManager.default.removeItem(at: to); return }
                Prefs.shared.wall.name = name ?? u.deletingPathExtension().lastPathComponent; var n = self.p; n.file = to.lastPathComponent; n.on = true; Prefs.shared.wall = n; self.tidy()
            }
        }
    }
    /// Forgets the video and frees its space.
    func remove() { var n = p; n.on = false; Prefs.shared.wall = n; n = p; n.file = ""; n.name = ""; Prefs.shared.wall = n; tidy() }
    /// Only Onset's own copies are here. All but the one in use go.
    private func tidy() { let keep = (p.file as NSString).deletingPathExtension; for u in (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? [] where keep.isEmpty || u.deletingPathExtension().lastPathComponent != keep { try? FileManager.default.removeItem(at: u) } }

    // MARK: The still picture

    private static func key(_ s: NSScreen) -> String { "\((s.deviceDescription[.init("NSScreenNumber")] as? NSNumber)?.intValue ?? 0)" }
    /// The video's first picture becomes the wallpaper, so the Lock Screen, the menu bar and a paused video all match.
    private func paint() {
        guard let f = film else { return }; let u = f.deletingPathExtension().appendingPathExtension("jpg"), ws = NSWorkspace.shared; guard FileManager.default.fileExists(atPath: u.path) else { return }; var was = p.before
        for s in NSScreen.screens { if let old = ws.desktopImageURL(for: s), !old.path.hasPrefix(Self.folder.path) { was[Self.key(s)] = old.path }; try? ws.setDesktopImageURL(u, for: s, options: [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue, .allowClipping: true]) }
        if was != p.before { Prefs.shared.wall.before = was }
    }
    private func putBack() {
        let ws = NSWorkspace.shared; for s in NSScreen.screens { if ws.desktopImageURL(for: s)?.path.hasPrefix(Self.folder.path) == true, let o = p.before[Self.key(s)], FileManager.default.fileExists(atPath: o) { try? ws.setDesktopImageURL(URL(fileURLWithPath: o), for: s, options: [:]) } }
    }
    /// For the checks: what is on screen now.
    var windows: (back: [NSWindow], front: [NSWindow], lock: NSWindow?) { (back, front, over) }
    var rate: Float { player?.rate ?? 0 }
}

// MARK: Settings

private struct WallPreview: NSViewRepresentable {
    let film: URL?, wall: WallPrefs
    final class Box { var url: URL?, player: AVQueuePlayer?, looper: AVPlayerLooper? }
    func makeCoordinator() -> Box { Box() }
    func makeNSView(context: Context) -> WallSheet { WallSheet() }
    func updateNSView(_ v: WallSheet, context: Context) {
        let b = context.coordinator; if b.url != film { b.url = film; b.looper?.disableLooping(); b.looper = nil; b.player = nil; if let f = film { let q = AVQueuePlayer(); q.isMuted = true; q.preventsDisplaySleepDuringVideoPlayback = false; b.looper = AVPlayerLooper(player: q, templateItem: AVPlayerItem(url: f)); b.player = q; q.play() } }
        v.player = b.player; v.fall = wall.fall; v.amount = wall.amount; v.wind = wall.wind; v.weather()
    }
    static func dismantleNSView(_ v: WallSheet, coordinator: Box) { coordinator.player?.pause(); coordinator.looper?.disableLooping(); v.player = nil }
}
struct WallpaperPage: View {
    @ObservedObject var p = Prefs.shared
    @ObservedObject var w = LiveWall.shared
    @State private var over = false
    var body: some View {
        Scroll {
            Head(t: "Wallpaper", d: "A video of your own behind the desktop, and weather that falls over it")
            ZStack {
                if w.film == nil { Sky() }
                WallPreview(film: p.wall.on ? w.film : nil, wall: p.wall)
                if w.film == nil { VStack(spacing: 10) {
                    Image(systemName: "film").font(.system(size: 26)); Text("Drop a video here").font(.system(size: 15, weight: .semibold)); Text("MP4 or MOV, from anywhere on your Mac").font(.system(size: 12)).opacity(0.8)
                    Button("Choose a video…") { w.choose() }.controlSize(.large)
                }.foregroundStyle(.white).shadow(color: .black.opacity(0.4), radius: 8) }
                if w.busy { ProgressView().controlSize(.large).tint(.white) }
            }.frame(height: 250).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(over ? Theme.accentDeep : .primary.opacity(0.1), lineWidth: over ? 3 : 1) }
                .onDrop(of: [.fileURL], isTargeted: $over) { l in Shelf.each(l) { u in if UTType(filenameExtension: u.pathExtension)?.conforms(to: .movie) == true { w.use(u) } } }
            if let e = w.problem { Label(e, systemImage: "exclamationmark.triangle").font(.system(size: 12.5)).foregroundStyle(Theme.ember) }
            if w.film != nil { Panel {
                HStack { label(p.wall.name.isEmpty ? "Your video" : p.wall.name, "Onset keeps one copy. The one before it is removed when you pick another."); Spacer(); Button("Remove") { w.remove() }.controlSize(.small); Button("Choose another…") { w.choose() }.controlSize(.small) }
                Divider(); Toggle(isOn: $p.wall.on) { label("Live wallpaper", "Plays without sound, and stops while windows cover it or the screen is off") }
                if p.wall.on {
                    Toggle(isOn: $p.wall.lock) { label("On the Lock Screen too", "Down to the password field, which stays as macOS draws it") }
                    Toggle(isOn: $p.wall.still) { label("Match the still wallpaper", "Uses the video's first picture, so nothing jumps. Turning this off puts your own picture back") }
                    Toggle("Pause on battery", isOn: $p.wall.saves)
                }
            }.toggleStyle(Trailing()) }
            Panel {
                Group2("On the desktop")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) { ForEach(Fall.allCases) { f in
                    let on = p.wall.fall == f
                    Button { withAnimation(.easeOut(duration: 0.15)) { p.wall.fall = f } } label: { VStack(spacing: 7) { Image(systemName: f.symbol).font(.system(size: 19)).frame(height: 24); Text(f.title).font(.system(size: 12, weight: on ? .semibold : .regular)) }.foregroundStyle(on ? .primary : .secondary).frame(maxWidth: .infinity).frame(height: 70).card(14, on: on) }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                } }
                if p.wall.fall != .none {
                    slide("How much", $p.wall.amount, 0...1, "\(Int(p.wall.amount * 100))%"); slide("Wind", $p.wall.wind, -1...1, p.wall.wind == 0 ? "None" : "\(Int(abs(p.wall.wind) * 100))% \(p.wall.wind < 0 ? "left" : "right")")
                    Toggle(isOn: $p.wall.front) { label("In front of windows", "Otherwise it stays behind them, on the desktop") }; Toggle("On the Lock Screen too", isOn: $p.wall.fallLock)
                }
            }.toggleStyle(Trailing())
        }
    }
}

/// The time over a moving wallpaper, because the video covers the one macOS draws. The scene has its own when the cover fills it.
struct WallClock: View {
    let k: CGFloat
    @ObservedObject var p = Prefs.shared
    @ObservedObject var m = Media.shared
    var body: some View { LockClock(k: k).opacity(p.lock.on && p.lock.fill && m.art != nil && m.playing ? 0 : 1) }
}
