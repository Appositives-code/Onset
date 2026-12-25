import AppKit
import SwiftUI

struct AirPrefs: Codable, Equatable { var edge = true, left = false, reach = 70.0, splash = true, arrive = true }

/// Someone near enough for AirDrop.
struct AirPerson: Identifiable, Equatable {
    let id: String, name: String, device: String
    var initials: String { let l = name.split(separator: " ").filter { $0.first?.isLetter == true }; return String([l.first, l.count > 1 ? l.last : nil].compactMap { $0?.first }).uppercased() }
    /// A person has a name and a device. A device by itself gets a picture of what it is.
    var symbol: String? {
        let n = name.lowercased(); for (k, s) in [("iphone", "iphone"), ("ipad", "ipad"), ("macbook", "laptopcomputer"), ("imac", "desktopcomputer"), ("mac", "macbook"), ("vision", "visionpro")] where n.contains(k) { return s }
        return initials.isEmpty ? "person.fill" : nil
    }
    /// Short enough for one line under the circle.
    var short: String { symbol == nil ? name.split(separator: " ").first.map(String.init) ?? name : name }
}

/// One whole side of the screen. Files dragged there bring it out, and each person nearby is a place to let go.
final class AirDesk: ObservableObject {
    static let shared = AirDesk()
    enum Spot: Hashable { case person(String), more, hold }
    enum Trip: Equatable { case asking, moving(Double), done, failed }
    /// Files on their way from the hand to where they were let go, counted from the top left of the side's window.
    struct Flight: Equatable { let id: Int, files: [URL], from: CGPoint, to: CGPoint }
    @Published private(set) var out = false
    @Published private(set) var people: [AirPerson] = []
    @Published private(set) var over: Spot?
    /// What was let go on the side itself, waiting for someone to be chosen.
    @Published private(set) var held: [URL] = []
    @Published private(set) var trips: [String: Trip] = [:]
    /// How many files are over the side right now.
    @Published private(set) var carried = 0
    /// What just arrived from someone else.
    @Published private(set) var came: [URL] = []
    @Published private(set) var flight: Flight?
    @Published private(set) var tall: CGFloat = 900
    private var panel: NSPanel?, gone: DispatchWorkItem?, last: (NSPoint, TimeInterval)?, watch: [Any] = [], count = 0, leave: DispatchWorkItem?

    private var air: AirPrefs { Tools.shared.air }
    var left: Bool { air.left }
    var shown: [AirPerson] { Array(people.prefix(AirLayout.most(tall))) }

    // MARK: Coming out and going away

    /// Close enough to the side, or on the way there fast enough that it is plainly where the hand is going.
    static func near(_ at: NSPoint, _ f: NSRect, left: Bool, reach: Double, speed: CGFloat = 0) -> Bool {
        let d = left ? at.x - f.minX : f.maxX - at.x, v = left ? -speed : speed
        return d < CGFloat(reach) || (v > 900 && d < CGFloat(reach) + min(380, v * 0.16))
    }
    func dragged(_ at: NSPoint) {
        guard air.edge, let s = NSScreen.screens.first(where: { $0.frame.contains(at) }) else { return }
        let now = CACurrentMediaTime(), v = last.map { p, t in now - t > 0.004 ? (at.x - p.x) / CGFloat(now - t) : 0 } ?? 0; if last.map({ now - $0.1 > 0.004 }) ?? true { last = (at, now) }
        let f = s.frame, away = left ? at.x - f.minX : f.maxX - at.x
        if out { if held.isEmpty, came.isEmpty { AirLight.shared.follow(f.maxY - at.y) } } else { light(f, away, f.maxY - at.y) }
        if !out { if away < f.width * 0.45 { ready(f) }; if Self.near(at, f, left: left, reach: air.reach, speed: v) { show(f, from: f.maxY - at.y) } }
        else if held.isEmpty, away > AirLayout.width + 150, v * (left ? 1 : -1) >= 0 { hide() }
    }
    /// The closer the file, the more light waits for it at the edge.
    private func light(_ f: NSRect, _ away: CGFloat, _ y: CGFloat) {
        guard air.splash else { return }; let v = min(1, max(0, 1 - (away - CGFloat(air.reach)) / 420)); if v > 0 { AirLight.shared.ready(f, left: left) }; AirLight.shared.near(v, y)
    }
    /// The mouse was let go somewhere. The drop has already arrived by then, if there was one.
    func released() { last = nil; if out { if held.isEmpty && trips.isEmpty && came.isEmpty { hide() } } else { AirLight.shared.shut(); rest() } }
    /// Built and looking around before it is needed, so it comes out at once with people already in it.
    private func ready(_ f: NSRect, looks: Bool = true) {
        gone?.cancel(); gone = nil; let r = NSRect(x: left ? f.minX : f.maxX - AirLayout.room, y: f.minY, width: AirLayout.room, height: f.height); if tall != f.height { tall = f.height }
        if let p = panel { if p.frame != r { p.setFrame(r, display: false) }; return }
        let w = NotchPanel(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.level = .statusBar; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]; w.becomesKeyOnlyIfNeeded = true
        w.ignoresMouseEvents = true; w.contentView = AirHost(rootView: AirSide()); w.orderFrontRegardless(); w.contentView?.layoutSubtreeIfNeeded(); panel = w; if looks { look() }
    }
    private func look() {
        guard Prefs.shared.look.airList, onset_air_ready() else { return }
        onset_air_look { [weak self] l in
            let n = l.compactMap { d in d["id"].map { AirPerson(id: $0, name: d["name"] ?? "", device: d["device"] ?? "") } }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            // Whoever is being sent to stays, even when their device goes quiet for a moment.
            guard let self else { return }; let kept = self.people.filter { p in self.trips[p.id] != nil && !n.contains(p) }; withAnimation(AirLayout.spring) { self.people = n + kept }
        }
    }
    /// `from` is how far down the hand came in, which is where the light opens.
    func show(_ f: NSRect? = nil, from y: CGFloat? = nil) {
        guard let f = f ?? NSScreen.main?.frame else { return }; ready(f); guard !out else { return }
        come(); let h = y ?? f.height * 0.45; if air.splash { AirLight.shared.ready(f, left: left); AirLight.shared.open(h, brief: y == nil) }
    }
    private func come() {
        panel?.ignoresMouseEvents = false; panel?.orderFrontRegardless(); Haptic.tap(.levelChange); withAnimation(AirLayout.spring) { out = true }
        watch = [NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in if self?.busy == false { self?.hide() } } as Any,
                 NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in if e.keyCode == 53, self?.out == true { self?.hide(); return nil }; return e } as Any]
    }
    private func ripple(_ y: CGFloat, strong: Bool) { guard air.splash, let f = panel?.screen?.frame else { return }; AirLight.shared.ready(f, left: left); AirLight.shared.take(y, strong: strong) }
    private var busy: Bool { trips.values.contains { if case .moving = $0 { return true }; return $0 == .asking } }
    func hide() {
        guard out else { rest(); return }; leave?.cancel(); leave = nil
        panel?.ignoresMouseEvents = true; AirLight.shared.shut(); withAnimation(AirLayout.spring) { out = false; over = nil; carried = 0 }; watch.forEach(NSEvent.removeMonitor); watch = []; rest(); AirCatch.shared.used()
    }
    /// Nothing stays behind once it has been out of use for a moment.
    private func rest() {
        gone?.cancel(); guard panel != nil else { return }
        let w = DispatchWorkItem { [weak self] in guard let self, !self.out else { return }; if self.busy { self.rest(); return }; onset_air_look(nil); self.panel?.orderOut(nil); self.panel?.contentView = nil; self.panel = nil; self.held = []; self.trips = [:]; self.people = []; self.came = []; self.flight = nil }
        gone = w; DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: w)
    }

    // MARK: Dropping

    func hover(_ s: Spot?, _ n: Int) { if s != over { if s != nil, s != .hold { Haptic.tap() }; withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) { over = s } }; if n != carried { carried = n } }
    func drop(_ u: [URL], on s: Spot, at p: CGPoint? = nil) {
        guard !u.isEmpty else { return }; hover(nil, 0); Haptic.tap(.levelChange)
        if let p, s != .more { count += 1; var to = CGPoint(x: left ? AirLayout.width / 2 : AirLayout.room - AirLayout.width / 2, y: 60); if case .person(let id) = s { to = spot(of: id) }; flight = Flight(id: count, files: u, from: p, to: to) }
        if s == .hold { ripple(p?.y ?? tall * 0.45, strong: true) }
        if s == .hold { withAnimation(AirLayout.spring) { held = u } } else { choose(s, u) }
    }
    func choose(_ s: Spot, _ files: [URL]? = nil) {
        let u = files ?? held
        switch s {
        case .person(let id): guard !u.isEmpty else { return }; send(u, to: id)
        case .more: if u.isEmpty { hide(); return }; apple(u); hide()
        case .hold: break
        }
    }
    /// AirDrop's own window, which is always there.
    private func apple(_ u: [URL]) { NSApp.activate(ignoringOtherApps: true); NSSharingService(named: .sendViaAirDrop)?.perform(withItems: u) }
    private func spot(of id: String) -> CGPoint { let i = shown.firstIndex { $0.id == id } ?? 0; return CGPoint(x: (left ? 0 : AirLayout.room - AirLayout.width) + 65, y: AirLayout.head + (CGFloat(i) + 0.5) * AirLayout.row) }
    private func send(_ u: [URL], to id: String) {
        guard trips[id] == nil || trips[id] == .failed else { return }
        withAnimation(AirLayout.spring) { trips[id] = .asking }
        let ok = onset_air_send(id, u) { [weak self] s, share in
            guard let self else { return }; let t: Trip = s == 0 ? .asking : s == 1 ? .moving(share) : s == 2 ? .done : .failed, was = self.trips[id]
            withAnimation(.easeOut(duration: 0.25)) { self.trips[id] = t }
            if t == .done, was != .done { Haptic.tap(.levelChange); self.ripple(self.spot(of: id).y, strong: false); DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation(AirLayout.spring) { self.trips[id] = nil }; if !self.busy { self.hide() } } }
            // The files stay, to try again or to use AirDrop's own window.
            if t == .failed { withAnimation(AirLayout.spring) { self.held = u } }
        }
        if ok { ripple(spot(of: id).y, strong: true) } else { trips[id] = nil; apple(u); hide() }
    }

    // MARK: Arriving

    /// The same side and the same light, for something that came in.
    func arrived(_ u: [URL]) {
        guard !u.isEmpty, !Activities.shared.locked, let f = NSScreen.main?.frame else { return }
        // Someone in the middle of sending isn't interrupted.
        if out, came.isEmpty { return }; ready(f, looks: false); withAnimation(AirLayout.spring) { came = u }; if !out { come() }; if air.splash { AirLight.shared.ready(f, left: left); AirLight.shared.open(tall * 0.45, brief: true) }
        leave?.cancel(); let w = DispatchWorkItem { [weak self] in self?.hide() }; leave = w; DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: w)
    }
    func reveal() { NSWorkspace.shared.activateFileViewerSelecting(came); hide() }
    func shelve() { Shelf.shared.add(came); hide() }
    /// Sample people for pictures and checks. Nothing is looked for or sent.
    func pose(_ l: [AirPerson], held h: [URL] = [], trips t: [String: Trip] = [:], over o: Spot? = nil, came c: [URL] = [], tall z: CGFloat = 900, out v: Bool = true) { people = l; held = h; trips = t; over = o; came = c; tall = z; carried = o == nil ? 0 : 1; out = v }
}

/// Notices what AirDrop puts in Downloads, by the mark macOS leaves on it. It is told when the folder changes and never has to keep looking.
final class AirCatch {
    static let shared = AirCatch()
    private var source: DispatchSourceFileSystemObject?, known: Set<String> = [], soon: DispatchWorkItem?
    private let q = DispatchQueue(label: "onset.airdrop", qos: .utility)
    static var folder: URL { FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0] }
    /// Whether AirDrop brought this file.
    static func came(_ u: URL) -> Bool { ((try? u.resourceValues(forKeys: [.quarantinePropertiesKey]))?.quarantineProperties?[kLSQuarantineAgentNameKey as String] as? String)?.lowercased().contains("sharingd") == true }
    private static func names(_ d: URL) -> Set<String> { Set(((try? FileManager.default.contentsOfDirectory(atPath: d.path)) ?? []).filter { !$0.hasPrefix(".") }) }
    /// macOS asks before an app may look in Downloads. That waits until AirDrop at the edge has been used once, so the question makes sense when it comes.
    func used() { guard !KeyTap.quiet, Tools.shared.air.arrive, !UserDefaults.standard.bool(forKey: "air.used") else { return }; UserDefaults.standard.set(true, forKey: "air.used"); refresh() }
    func refresh() {
        let want = Tools.shared.air.arrive && !KeyTap.quiet && (UserDefaults.standard.bool(forKey: "air.used") || Tools.shared.has(.downloads) || SettingsPage.fullDisk)
        if want, source == nil { start(Self.folder) } else if !want { stop() }
    }
    func stop() { source?.cancel(); source = nil }
    func start(_ d: URL, _ tell: @escaping ([URL]) -> Void = { AirDesk.shared.arrived($0) }) {
        q.async { [self] in
            known = Self.names(d); let f = open(d.path, O_EVTONLY); guard f >= 0 else { return }
            let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: f, eventMask: .write, queue: q); s.setCancelHandler { close(f) }
            s.setEventHandler { [weak self] in
                guard let self else { return }; self.soon?.cancel()
                // Several files at once are one arrival.
                let w = DispatchWorkItem { let now = Self.names(d), new = now.subtracting(self.known).sorted().map { d.appendingPathComponent($0) }.filter(Self.came); self.known = now; if !new.isEmpty { DispatchQueue.main.async { tell(new) } } }; self.soon = w; self.q.asyncAfter(deadline: .now() + 0.5, execute: w)
            }
            s.resume(); DispatchQueue.main.async { self.source = s }
        }
    }
}

/// Where everything is, so the drawing and the dropping always agree.
enum AirLayout {
    /// The side itself, and its window, which leaves a little room for the shadow.
    static let width: CGFloat = 300, room: CGFloat = 360, row: CGFloat = 112, head: CGFloat = 168, foot: CGFloat = 96
    static var spring: Animation { Island.calm ? .easeOut(duration: 0.15) : .spring(response: 0.4, dampingFraction: 0.86) }
    static func most(_ tall: CGFloat) -> Int { max(1, Int((tall - head - foot) / row)) }
    /// What is at a height, counted down from the top of the screen.
    static func spot(_ y: CGFloat, _ people: [AirPerson], tall: CGFloat) -> AirDesk.Spot {
        if y >= tall - foot { return .more }; guard y >= head else { return .hold }
        let i = Int((y - head) / row); return i < people.count ? .person(people[i].id) : .hold
    }
}

/// Takes the files straight from the drag, so nothing has to be waited for when they are let go.
private final class AirHost: NSHostingView<AirSide> {
    required init(rootView: AirSide) { super.init(rootView: rootView); sizingOptions = []; registerForDraggedTypes([.fileURL]) }
    @MainActor @preconcurrency required dynamic init?(coder: NSCoder) { nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var safeAreaInsets: NSEdgeInsets { NSEdgeInsets() }
    private func files(_ i: NSDraggingInfo) -> [URL] { i.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? [] }
    private func spot(_ i: NSDraggingInfo) -> AirDesk.Spot? {
        let d = AirDesk.shared, p = convert(i.draggingLocation, from: nil), y = isFlipped ? p.y : bounds.height - p.y, x = d.left ? p.x : bounds.width - p.x
        return d.out && x < AirLayout.width + 14 ? AirLayout.spot(y, d.shown, tall: bounds.height) : nil
    }
    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation { draggingUpdated(s) }
    override func draggingUpdated(_ s: NSDraggingInfo) -> NSDragOperation { let t = spot(s); AirDesk.shared.hover(t, t == nil ? 0 : s.numberOfValidItemsForDrop); return t == nil ? [] : .copy }
    override func draggingExited(_ s: NSDraggingInfo?) { AirDesk.shared.hover(nil, 0) }
    override func prepareForDragOperation(_ s: NSDraggingInfo) -> Bool { spot(s) != nil }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool { guard let t = spot(s) else { return false }; let p = convert(s.draggingLocation, from: nil); AirDesk.shared.drop(files(s), on: t, at: CGPoint(x: p.x, y: isFlipped ? p.y : bounds.height - p.y)); return true }
}

// MARK: The light

/// The light a file goes into. A haze of color as it gets near, a bright half circle with a rainbow rim at the edge while the screen dims, and a ripple across the screen once it is let go.
/// Every part is drawn once and moved by the graphics chip alone.
final class LightView: NSView {
    private let dim = CALayer(), haze = CALayer(), clip = CALayer(), glow = CAGradientLayer(), lens = CAGradientLayer(), ring = CAGradientLayer()
    private var left = false, spread: CGFloat = 0
    /// Half the width and half the height of the light when it is open.
    static let half = CGSize(width: 150, height: 330)
    override init(frame f: NSRect) { super.init(frame: f); layer = CALayer(); wantsLayer = true; build() }
    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override func hitTest(_ p: NSPoint) -> NSView? { nil }
    /// Whether anything can be seen.
    var lit: Bool { [dim, haze, glow, lens, ring].contains { $0.opacity > 0.001 } }
    var height: CGFloat { lens.position.y }

    private static func tone(_ h: Int, _ a: CGFloat) -> CGColor { RGB(hex: h).ns.cgColor.copy(alpha: a)! }
    private static func paint(_ g: CAGradientLayer, _ s: CGSize, _ stops: [(Double, Int, CGFloat)]) {
        g.type = .radial; g.startPoint = CGPoint(x: 0.5, y: 0.5); g.endPoint = CGPoint(x: 1, y: 1); g.bounds = CGRect(x: 0, y: 0, width: s.width * 2, height: s.height * 2)
        g.colors = stops.map { tone($0.1, $0.2) }; g.locations = stops.map { NSNumber(value: $0.0) }; g.opacity = 0
    }
    private func build() {
        let h = Self.half; dim.backgroundColor = CGColor(gray: 0, alpha: 1); dim.opacity = 0; haze.opacity = 0; clip.masksToBounds = true
        Self.paint(glow, CGSize(width: h.width * 2.9, height: h.height * 1.7), [(0, 0x5fa8ff, 0.62), (0.4, 0x4f93ff, 0.34), (0.72, 0x3f7dff, 0.10), (1, 0x3f7dff, 0)])
        Self.paint(lens, h, [(0, 0xffffff, 1), (0.60, 0xffffff, 1), (0.70, 0xf4fbff, 0.94), (0.76, 0xbfeaff, 0.8), (0.81, 0xc9ffd9, 0.66), (0.85, 0xfff2b8, 0.58), (0.89, 0xffb3c4, 0.5), (0.94, 0xff8fc4, 0.22), (1, 0xc77dff, 0)])
        Self.paint(ring, CGSize(width: 520, height: 900), [(0, 0xffffff, 0), (0.74, 0xffffff, 0), (0.79, 0x9fe8ff, 0.20), (0.83, 0xc8ffe0, 0.34), (0.865, 0xffffff, 0.62), (0.89, 0x8fb4ff, 0.66), (0.92, 0xb98cff, 0.5), (0.955, 0xff9ad0, 0.2), (1, 0xff9ad0, 0)])
        for (i, c) in [0xffe08a, 0x9ff0b4, 0x7fe3f2, 0x86b4ff, 0xc49bff, 0xff9fc6].enumerated() {
            let g = CAGradientLayer(); Self.paint(g, CGSize(width: 190, height: 460), [(0, c, 0.42), (0.5, c, 0.2), (1, c, 0)]); g.opacity = 1; g.position = CGPoint(x: CGFloat(i) * 92 - 230, y: 0); haze.addSublayer(g)
        }
        layer?.addSublayer(dim); layer?.addSublayer(haze); layer?.addSublayer(clip); [glow, ring, lens].forEach(clip.addSublayer)
    }
    func fit(left l: Bool) {
        guard dim.bounds.size != bounds.size || l != left else { return }; left = l
        Self.still { dim.frame = bounds; clip.frame = bounds; clip.setAffineTransform(.identity); spread = 0; put(bounds.height * 0.45) }
    }
    private static func still(_ f: () -> Void) { CATransaction.begin(); CATransaction.setDisableActions(true); f(); CATransaction.commit() }
    private func put(_ y: CGFloat) { let x = left ? 0 : bounds.width; lens.position = CGPoint(x: x, y: y); glow.position = lens.position; ring.position = lens.position }
    /// Moves one value from wherever it is right now.
    private func go(_ l: CALayer, _ k: String, _ v: Double, _ a: CAPropertyAnimation & CAMediaTiming, late: Double = 0) {
        let from = l.presentation()?.value(forKeyPath: k) ?? l.value(forKeyPath: k); Self.still { l.setValue(v, forKeyPath: k) }
        if let s = a as? CABasicAnimation { s.fromValue = from; s.toValue = v }; if late > 0 { a.beginTime = CACurrentMediaTime() + late; a.fillMode = .backwards }; l.add(a, forKey: k)
    }
    private func ease(_ t: Double, _ k: String) -> CABasicAnimation { let a = CABasicAnimation(keyPath: k); a.duration = t; a.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 0.8, 0.3, 1); return a }
    /// The same spring the side moves with, so the light stays at its rim.
    private func spring(_ k: String, _ response: Double = 0.4, _ damp: Double = 0.86) -> CABasicAnimation {
        if Island.calm { return ease(0.15, k) }
        let a = CASpringAnimation(keyPath: k), w = 2 * Double.pi / response; a.mass = 1; a.stiffness = w * w; a.damping = 2 * damp * w; a.duration = a.settlingDuration; return a
    }
    private func fade(_ l: CALayer, _ v: Double, _ t: Double, late: Double = 0) { go(l, "opacity", v, ease(t, "opacity"), late: late) }
    private func size(_ x: Double, _ y: Double, _ a: (String) -> CABasicAnimation) { go(lens, "transform.scale.x", x, a("transform.scale.x")); go(lens, "transform.scale.y", y, a("transform.scale.y")) }

    /// From 0, far away, to 1, about to go in.
    func near(_ v: CGFloat, _ y: CGFloat) {
        if v <= 0 { if lit { shut() }; return }
        let x = bounds.width - (160 + 420 * (1 - v)); Self.still { put(y); haze.position = CGPoint(x: left ? bounds.width - x : x, y: y) }
        fade(haze, Double(v) * 0.9, 0.12); fade(lens, 1, 0.12); fade(glow, Double(v) * 0.5, 0.12); size(0.05 + 0.22 * Double(v), 0.3 + 0.35 * Double(v)) { ease(0.12, $0) }
    }
    /// The side comes out, and the light opens at its rim.
    func open(_ y: CGFloat) {
        if lens.opacity < 0.01 { Self.still { put(y); lens.setAffineTransform(CGAffineTransform(scaleX: 0.02, y: 0.3)) } } else { follow(y) }
        slide(true); fade(dim, 0.42, 0.3); fade(haze, 0, 0.25); fade(lens, 1, 0.08); fade(glow, 1, 0.25); size(1, 1) { spring($0, 0.42, 0.72) }
    }
    private func slide(_ on: Bool) { spread = on ? AirLayout.width : 0; go(clip, "transform.translation.x", Double(left ? spread : -spread), spring("transform.translation.x")) }
    func follow(_ y: CGFloat) { Self.still { put(y) } }
    /// Something went in, or came out: the light swells and closes, and a ripple runs across the screen.
    func take(_ y: CGFloat, strong: Bool) {
        Self.still { put(y) }; fade(haze, 0, 0.2); fade(dim, 0, 0.55, late: 0.12); fade(glow, 0, 0.6)
        if Island.calm { fade(lens, 0, 0.4); return }
        let k = strong ? 1.0 : 0.6
        func frames(_ l: CALayer, _ key: String, _ v: [Double], _ t: [NSNumber], _ d: Double, _ end: Double) { let a = CAKeyframeAnimation(keyPath: key); a.values = v; a.keyTimes = t; a.duration = d; a.timingFunctions = (1..<v.count).map { _ in CAMediaTimingFunction(controlPoints: 0.2, 0.75, 0.35, 1) }; Self.still { l.setValue(end, forKeyPath: key) }; l.add(a, forKey: key) }
        let sx = (lens.presentation()?.value(forKeyPath: "transform.scale.x") as? Double) ?? 0.02, sy = (lens.presentation()?.value(forKeyPath: "transform.scale.y") as? Double) ?? 0.3, o = Double(lens.presentation()?.opacity ?? lens.opacity)
        frames(lens, "transform.scale.x", [sx, 1.12 * k, 0.02], [0, 0.26, 1], 0.62, 0.02); frames(lens, "transform.scale.y", [sy, 1.45 * k, 1.05 * k], [0, 0.26, 1], 0.62, 0.3); frames(lens, "opacity", [o, 1, 0.9, 0], [0, 0.12, 0.6, 1], 0.62, 0)
        let far = max(1.6, Double(bounds.width) / 620) * k
        frames(ring, "transform.scale", [0.22, far], [0, 1], 1.05, 0.2); frames(ring, "opacity", [0, strong ? 1 : 0.7, 0.5, 0], [0, 0.1, 0.45, 1], 1.05, 0)
    }
    /// Everything goes dark and the side leaves.
    func shut() { fade(dim, 0, 0.3); fade(haze, 0, 0.2); fade(glow, 0, 0.25); fade(lens, 0, 0.28); size(0.02, 0.4) { ease(0.28, $0) }; slide(false) }
}
/// The window that light is in. It covers the display, lets every click and drag through, and is gone when the light is.
final class AirLight {
    static let shared = AirLight()
    private var panel: NSPanel?, view: LightView?, gone: DispatchWorkItem?, close: DispatchWorkItem?
    var on: Bool { panel != nil }
    func ready(_ f: NSRect, left: Bool) {
        gone?.cancel(); gone = nil
        if let p = panel, let v = view { if p.frame != f { p.setFrame(f, display: false) }; v.fit(left: left); return }
        let w = NotchPanel(contentRect: f, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false), v = LightView(frame: NSRect(origin: .zero, size: f.size))
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.ignoresMouseEvents = true; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        // Just under the side, which comes out over it.
        w.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1); w.contentView = v; v.fit(left: left); w.orderFrontRegardless(); panel = w; view = v
    }
    func near(_ v: CGFloat, _ y: CGFloat) { guard panel != nil else { return }; view?.near(v, y); if v <= 0 { rest() } }
    func follow(_ y: CGFloat) { view?.follow(y) }
    /// `brief` is for when no file is being held there: it opens, ripples and closes by itself.
    func open(_ y: CGFloat, brief: Bool) {
        close?.cancel(); view?.open(y); guard brief else { return }
        let w = DispatchWorkItem { [weak self] in self?.view?.take(y, strong: true) }; close = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: w)
    }
    func take(_ y: CGFloat, strong: Bool) { close?.cancel(); view?.take(y, strong: strong) }
    func shut() { close?.cancel(); view?.shut(); rest() }
    private func rest() { guard panel != nil, gone == nil else { return }; let w = DispatchWorkItem { [weak self] in guard let self else { return }; self.panel?.orderOut(nil); self.panel?.contentView = nil; self.panel = nil; self.view = nil; self.gone = nil }; gone = w; DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: w) }
}
/// The files themselves, shrinking into whoever they were let go on.
private struct Going: View {
    let f: AirDesk.Flight
    @State private var there = false
    var body: some View {
        ZStack { ForEach(Array(f.files.prefix(3).enumerated().reversed()), id: \.offset) { i, u in Image(nsImage: NSWorkspace.shared.icon(forFile: u.path)).resizable().frame(width: 72, height: 72).rotationEffect(.degrees(Double(i) * 7)).offset(x: CGFloat(i) * 6) } }
            .scaleEffect(there ? 0.12 : 1).opacity(there ? 0 : 1).position(there ? f.to : f.from).allowsHitTesting(false).accessibilityHidden(true)
            .onAppear { withAnimation(Island.calm ? .easeOut(duration: 0.12) : .timingCurve(0.5, 0, 0.3, 1, duration: 0.38)) { there = true } }
    }
}

// MARK: How it looks

struct AirSide: View {
    @ObservedObject var d = AirDesk.shared
    var body: some View {
        let l = d.shown, side: CGFloat = d.left ? -1 : 1, s = UnevenRoundedRectangle(topLeadingRadius: d.left ? 0 : 40, bottomLeadingRadius: d.left ? 0 : 40, bottomTrailingRadius: d.left ? 40 : 0, topTrailingRadius: d.left ? 40 : 0, style: .continuous)
        ZStack(alignment: d.left ? .leading : .trailing) {
            Color.clear
            Group { if d.came.isEmpty { sending(l) } else { arrival } }.frame(width: AirLayout.width).frame(maxHeight: .infinity)
                .liquid(s, tint: 0.34).contentShape(s).offset(x: d.out ? 0 : side * (AirLayout.width + 30))
            if let g = d.flight { Going(f: g).id(g.id) }
        }.frame(width: AirLayout.room, height: d.tall).foregroundStyle(.white).environment(\.colorScheme, .dark)
    }
    private func sending(_ l: [AirPerson]) -> some View {
        VStack(spacing: 0) {
            head.frame(height: AirLayout.head)
            if l.isEmpty { Spacer(minLength: 0); Nobody(on: d.out).transition(.opacity); Spacer(minLength: 0) }
            else { ForEach(l) { p in Face(p: p, over: d.over == .person(p.id), trip: d.trips[p.id], armed: !d.held.isEmpty).frame(height: AirLayout.row).transition(.scale(scale: 0.6).combined(with: .opacity)) }; Spacer(minLength: 0) }
            let on = d.over == .more
            Button { d.choose(.more) } label: { Text(d.held.isEmpty && d.carried == 0 ? "Close" : "Open AirDrop").font(.system(size: 13.5, weight: .semibold)).padding(.horizontal, 22).frame(height: 38).background(.white.opacity(on ? 0.34 : 0.16), in: Capsule()).scaleEffect(on ? 1.06 : 1).contentShape(Capsule()) }
                .buttonStyle(Press()).help("Opens AirDrop's own window").frame(height: AirLayout.foot)
        }
    }
    private var head: some View {
        let n = max(d.carried, d.held.count)
        return VStack(spacing: 6) {
            ZStack { if d.held.isEmpty { Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 30, weight: .medium)) } else { ForEach(Array(d.held.prefix(3).enumerated().reversed()), id: \.offset) { i, u in Image(nsImage: NSWorkspace.shared.icon(forFile: u.path)).resizable().frame(width: 50, height: 50).rotationEffect(.degrees(Double(i) * 8)).offset(x: CGFloat(i) * 7) } } }.frame(height: 52)
            Text(d.held.isEmpty ? "AirDrop" : "Send to").font(.system(size: 21, weight: .bold))
            Text(n == 0 ? "Let go on someone" : n == 1 ? d.held.first?.lastPathComponent ?? "1 item" : "\(n) items").font(.system(size: 12.5)).opacity(0.72).lineLimit(1).truncationMode(.middle).contentTransition(.opacity)
        }.padding(.horizontal, 26).padding(.top, 34)
    }
    private var arrival: some View {
        VStack(spacing: 12) {
            Spacer()
            Landing(url: d.came[0]).id(d.came[0])
            Text(d.came.count > 1 ? "\(d.came.count) items arrived" : d.came[0].lastPathComponent).font(.system(size: 17, weight: .semibold)).lineLimit(2).truncationMode(.middle).multilineTextAlignment(.center)
            Text("From AirDrop, in Downloads").font(.system(size: 12.5)).opacity(0.72)
            HStack(spacing: 10) { word("Show in Finder") { d.reveal() }; word("Keep on shelf") { d.shelve() } }.padding(.top, 10)
            Spacer()
        }.padding(.horizontal, 22)
    }
    private func word(_ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Text(t).font(.system(size: 12.5, weight: .semibold)).padding(.horizontal, 14).frame(height: 34).background(.white.opacity(0.17), in: Capsule()).contentShape(Capsule()) }.buttonStyle(Press()) }
}
/// What arrived comes out of the light.
private struct Landing: View {
    let url: URL
    @State private var here = Island.calm
    var body: some View {
        let pic = Net.thumb(url)
        Group { if let p = pic { Image(nsImage: p).resizable().aspectRatio(contentMode: .fill).frame(width: 150, height: 150).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous)) } else { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 128, height: 128) } }
            .scaleEffect(here ? 1 : 0.3).opacity(here ? 1 : 0).onAppear { withAnimation(.spring(response: 0.55, dampingFraction: 0.68).delay(0.16)) { here = true } }.accessibilityHidden(true)
    }
}
/// One person: a circle to let go on, and a ring that fills while the files are on their way.
private struct Face: View {
    let p: AirPerson, over: Bool, trip: AirDesk.Trip?, armed: Bool
    @State private var hover = false
    var body: some View {
        let on = over || hover && armed
        Button { AirDesk.shared.choose(.person(p.id)) } label: {
            HStack(spacing: 18) {
                ZStack {
                    Circle().fill(.white.opacity(on ? 0.34 : 0.2))
                    switch trip {
                    case .done: Image(systemName: "checkmark").font(.system(size: 28, weight: .semibold)).transition(.scale(scale: 0.4).combined(with: .opacity))
                    case .failed: Image(systemName: "arrow.clockwise").font(.system(size: 24, weight: .semibold)).transition(.opacity)
                    default: if let s = p.symbol { Image(systemName: s).font(.system(size: 29)) } else { Text(p.initials).font(.system(size: 26, weight: .medium, design: .rounded)) }
                    }
                    ring
                }.frame(width: 74, height: 74).scaleEffect(on ? 1.1 : 1)
                VStack(alignment: .leading, spacing: 2) { Text(p.short).font(.system(size: 16, weight: .semibold)).lineLimit(1).truncationMode(.middle); let w = words; if !w.isEmpty { Text(w).font(.system(size: 12.5)).opacity(0.72).lineLimit(1).truncationMode(.middle) } }
                Spacer(minLength: 0)
            }.padding(.horizontal, 28).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { h in withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) { hover = h } }.accessibilityLabel("Send to \(p.name)")
    }
    private var words: String { switch trip { case .asking: return "Waiting…"; case .moving(let v): return "Sending, \(Int(v * 100))%"; case .done: return "Sent"; case .failed: return "Try again"; case nil: return over || hover && armed ? "Send" : p.symbol == nil ? p.device : "" } }
    @ViewBuilder private var ring: some View {
        switch trip {
        case .asking: Pulse().padding(-6)
        case .moving(let v): Circle().stroke(.white.opacity(0.2), lineWidth: 4).padding(-6); Circle().trim(from: 0, to: max(0.02, v)).stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90)).padding(-6)
        case .done: Circle().stroke(.white, lineWidth: 4).padding(-6)
        case .failed: EmptyView()
        case nil: Circle().stroke(.white, lineWidth: 3).padding(-6).opacity(over || hover && armed ? 1 : 0)
        }
    }
}
/// While they decide. The graphics chip turns it by itself.
private struct Pulse: View {
    @State private var go = false
    var body: some View { Circle().trim(from: 0, to: 0.28).stroke(.white.opacity(0.95), style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(go ? 360 : 0)).onAppear { if !Island.calm { withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { go = true } } } }
}
/// Nobody yet: rings going out, and what would help.
private struct Nobody: View {
    let on: Bool
    var body: some View {
        VStack(spacing: 16) {
            ZStack { if on, !Island.calm { ForEach(0..<2, id: \.self) { Ripple(late: Double($0) * 0.9) } }; Image(systemName: "person.2").font(.system(size: 30)) }.frame(width: 130, height: 130)
            Text("Looking for people nearby").font(.system(size: 14, weight: .semibold)); Text("Their AirDrop has to be on, and set to Contacts or Everyone.").font(.system(size: 12)).opacity(0.7).multilineTextAlignment(.center)
        }.padding(.horizontal, 30)
    }
    private struct Ripple: View {
        let late: Double; @State private var go = false
        var body: some View { Circle().stroke(.white.opacity(go ? 0 : 0.5), lineWidth: 1.5).scaleEffect(go ? 1 : 0.4).onAppear { withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false).delay(late)) { go = true } } }
    }
}

// MARK: Settings

struct AirPage: View {
    @ObservedObject var t = Tools.shared
    @ObservedObject var look = Prefs.shared
    var body: some View {
        Scroll {
            Head(t: "AirDrop", d: "Drag a file to the side of the screen and let go on someone") { Button("Show it") { AirDesk.shared.show() } }
            Panel {
                Toggle(isOn: $t.air.edge) { label("AirDrop at the edge", "The whole side of the screen opens as a file gets there") }
                if t.air.edge {
                    HStack { Text("Side"); Spacer(); Picker("Side", selection: $t.air.left) { Text("Left").tag(true); Text("Right").tag(false) }.pickerStyle(.segmented).labelsHidden().fixedSize() }.font(.system(size: 13))
                    slide("Comes out within", $t.air.reach, 20...200, "\(Int(t.air.reach)) pt")
                    if onset_air_ready() { Toggle(isOn: $look.look.airList) { label("Show people nearby", "Uses parts of AirDrop that Apple hasn't opened to apps. Off, this side opens AirDrop's own window") } }
                }
            }.toggleStyle(Trailing())
            Panel {
                Toggle(isOn: $t.air.splash) { label("Light at the edge", "Opens for the file, and ripples across the screen when you send and when something arrives") }
                Toggle(isOn: Binding(get: { t.air.arrive }, set: { t.air.arrive = $0; if $0 { UserDefaults.standard.set(true, forKey: "air.used") }; AirCatch.shared.refresh() })) { label("Show what others send you", "Looks for AirDrop's own mark on new files in Downloads. macOS may ask you to allow that folder") }
            }.toggleStyle(Trailing())
        }
    }
}
