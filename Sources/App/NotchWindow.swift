import AppKit
import SwiftUI

final class NotchModel: ObservableObject {
    enum Tab: String, CaseIterable {
        /// From the most useful to the least, which is also their order in the island.
        case now, inbox, calendar, shelf, timer, weather, convert, tools, mixer, activity, power
        var symbol: String { ["weather": "cloud.sun", "mixer": "slider.vertical.3", "now": "play.circle", "calendar": "calendar", "convert": "arrow.triangle.2.circlepath", "inbox": "bell", "shelf": "tray", "timer": "timer", "activity": "waveform.path.ecg", "power": "gauge.with.dots.needle.50percent", "tools": "wrench.and.screwdriver"][rawValue]! }
        var title: String { ["weather": "Weather", "mixer": "Mixer", "now": "Now", "calendar": "Calendar", "convert": "Convert", "inbox": "Inbox", "shelf": "Shelf", "timer": "Timer", "activity": "Activity", "power": "Power", "tools": "Tools"][rawValue]! }
        /// Where it is in the app.
        var page: Page { switch self { case .convert: return .convert; case .activity: return .activity; case .power: return .performance; default: return .today } }
        /// These appear only while their feature is on.
        var feat: Feat? { switch self { case .mixer: return .mixer; case .weather: return .weather; default: return nil } }
        /// The notch holds the player and the shelf, each on its own tab. All the others are on the Today page of the app.
        static let inside: [Tab] = [.now, .shelf]
        /// The tabs there are now: no player for those who switched music off.
        static var shown: [Tab] { Prefs.shared.showMedia ? inside : [.shelf] } }
    @Published var open = false
    /// The page is built and waiting, just before the island opens and until it has closed.
    @Published var warm = false
    @Published var tab: Tab = .now
    /// The tab in front, which is the shelf when there is no player.
    var front: Tab { Tab.shown.contains(tab) ? tab : .shelf }
    private var picked = Date.distantPast
    /// Turns to a tab because someone asked for it.
    func pick(_ t: Tab) { picked = Date(); guard Tab.shown.contains(t), t != front else { return }; withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { tab = t } }
    /// The tab to open on: the one asked for, or else the player, which comes first. A tab chosen a moment ago stays.
    func settle(_ t: Tab? = nil) {
        let want = t ?? (Date().timeIntervalSince(picked) > 20 ? .now : tab)
        if t != nil { picked = Date() }; guard want != tab else { return }
        var a = Transaction(); a.disablesAnimations = true; withTransaction(a) { tab = want }
    }
    /// The pointer rests on the closed notch, which swells a little to say so.
    @Published var near = false
    /// Whether what lies behind the glass is bright enough for dark words. It takes a clear change to switch, so it never flickers.
    @Published private(set) var bright = false
    func lit(_ v: Double) { let b = Self.bright(v, was: bright); if b != bright { withAnimation(.easeInOut(duration: 0.25)) { bright = b } } }
    static func bright(_ v: Double, was: Bool) -> Bool { v > (was ? 0.50 : 0.64) }
    /// How far two fingers are pulling before the notch lets go and opens or closes.
    @Published var pull: CGFloat = 0
    /// The size at rest, whether that is a real camera notch, and whether the island touches the edge of the screen.
    let notch: CGSize, real: Bool, hangs: Bool
    /// Current visible shape, used to decide which clicks belong to Onset.
    var shape: CGSize = .zero
    init(notch: CGSize, real: Bool, hangs: Bool? = nil) { self.notch = notch; self.real = real; self.hangs = hangs ?? real }
    /// Space above the island. One that is a notch touches the edge.
    var top: CGFloat { hangs ? 0 : Island.gap }
    /// The corners at rest, in proportion to the notch: round below, and a small curve outward where it meets the edge.
    var round: CGFloat { hangs ? (notch.height * 0.36).rounded() : notch.height / 2 }
    var lip: CGFloat { hangs ? max(3, (notch.height * 0.12).rounded()) : 0 }
    /// How tall the open island is right now. Below a real notch the contents start under the camera.
    var openHeight: CGFloat { height(Island.page(front)) }
    func height(_ content: CGFloat, bar: Bool = true) -> CGFloat { Island.open(content, bar: bar) + (real ? notch.height - Island.head + 6 : 0) }
}

final class NotchPanel: NSPanel {
    // macOS grows a panel from nine tenths of its size as it appears. For something that belongs to the edge of the screen, that is a jump.
    override var animationBehavior: NSWindow.AnimationBehavior { get { .none } set {} }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r }
}
final class NotchHost<V: View>: NSHostingView<V> {
    // The panel decides its own size. Measuring the island for one would work everything out again at every step.
    required init(rootView: V) { super.init(rootView: rootView); sizingOptions = [] }
    @MainActor @preconcurrency required dynamic init?(coder: NSCoder) { nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// The menu for a right click where nothing else has one.
    var usual: (() -> NSMenu?)?
    override func menu(for event: NSEvent) -> NSMenu? { super.menu(for: event) ?? usual?() }
    override var safeAreaInsets: NSEdgeInsets { NSEdgeInsets() }
}

final class NotchController: NSObject, NSMenuDelegate {
    /// Replaced only by the live check, so it never moves the real pointer.
    static var showEverywhere = false
    static var pointer: () -> NSPoint = { NSEvent.mouseLocation }
    /// How far off the open notch the pointer still counts as on it.
    static let edge: CGFloat = 10
    let model: NotchModel, panel: NotchPanel, screen: NSScreen
    private var openWork: DispatchWorkItem?, closeWork: DispatchWorkItem?, cool: DispatchWorkItem?
    private var drag = CGSize.zero, spent = false, listing = false
    /// Opened from a menu or a shortcut, so it waits for the pointer instead of closing at once.
    private var waiting = false

    init(screen: NSScreen) {
        self.screen = screen
        let place = Island.place(screen), size = place.size
        model = NotchModel(notch: size, real: place.camera, hangs: place.hangs)
        let f = screen.frame, c = CGSize(width: min(f.width, max(Island.openWidth, size.width + 300) + 90), height: max(Island.tall, Island.tall * Island.scale) + size.height + 70)
        panel = NotchPanel(contentRect: NSRect(x: f.midX - c.width / 2, y: f.maxY - c.height, width: c.width, height: c.height),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.collectionBehavior.insert(Prefs.shared.hideFullscreen && !Self.showEverywhere ? .fullScreenNone : .fullScreenAuxiliary)
        panel.isMovable = false; panel.hidesOnDeactivate = false; panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false; panel.ignoresMouseEvents = true; panel.acceptsMouseMovedEvents = true; super.init()
        let host = NotchHost(rootView: NotchView(model: model, close: { [weak self] in self?.setOpen(false) })); host.usual = { [weak self] in self?.menu() }; panel.contentView = host
        panel.setFrame(NSRect(x: f.midX - c.width / 2, y: f.maxY - c.height, width: c.width, height: c.height), display: true)
        panel.orderFrontRegardless()
    }
    func close() { openWork?.cancel(); closeWork?.cancel(); panel.orderOut(nil); panel.close() }

    // MARK: Right click

    /// The way into the app, and out of it.
    func menu() -> NSMenu? {
        guard !Activities.shared.locked, Tour.shared.step == nil else { return nil }
        let m = NSMenu(); m.delegate = self
        for (t, s, a) in [("Open Onset", "macwindow", #selector(openApp)), ("Quit Onset", "power", #selector(quitApp))] { let i = NSMenuItem(title: t, action: a, keyEquivalent: ""); i.target = self; i.image = NSImage(systemSymbolName: s, accessibilityDescription: nil); m.addItem(i) }
        return m
    }
    @objc func openApp() { setOpen(false); MainWindow.shared.show() }
    @objc private func quitApp() { NSApp.terminate(nil) }
    func menuWillOpen(_ m: NSMenu) { openWork?.cancel(); openWork = nil; closeWork?.cancel(); closeWork = nil }
    func menuDidClose(_ m: NSMenu) { DispatchQueue.main.async { [weak self] in self?.mouseMoved() } }

    private func hot(_ p: NSPoint, slack: CGFloat) -> Bool {
        let s = model.shape, f = screen.frame
        let h = s.height + model.top; return NSRect(x: f.midX - s.width / 2 - slack, y: f.maxY - h - slack, width: s.width + slack * 2, height: h + slack + 2).contains(p)
    }
    /// Dragging files onto the notch opens the shelf.
    func fileDragged() {
        guard Tour.shared.step == nil, !Activities.shared.locked, hot(Self.pointer(), slack: model.open ? 0 : 24) else { return }
        if model.open { model.pick(.shelf); return }
        openWork?.cancel(); openWork = nil; setOpen(true, .shelf)
    }
    func mouseMoved() {
        let p = Self.pointer(), inside = hot(p, slack: model.open ? Self.edge : 0)
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        // A card waits for a click, and stays while the pointer is on it.
        let says = Herald.shared.card != nil && !model.open; if says { Herald.shared.hold(self, inside) }
        let near = inside && !model.open && !says && Tour.shared.step == nil && !Activities.shared.locked
        if near, !model.near { prepare() } else if !near, model.near, !model.open { cooling() }
        if near != model.near { withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) { model.near = near } }
        if inside {
            waiting = false; closeWork?.cancel(); closeWork = nil
            if says { openWork?.cancel(); openWork = nil }
            if !model.open, !says, Tour.shared.step == nil, openWork == nil, Prefs.shared.openOnHover, NSEvent.pressedMouseButtons == 0 {
                let w = DispatchWorkItem { [weak self] in
                    guard let self else { return }; self.openWork = nil; let p = Self.pointer()
                    if self.hot(p, slack: 0) { self.setOpen(true) }
                }
                openWork = w; DispatchQueue.main.asyncAfter(deadline: .now() + min(1.5, max(0.03, Prefs.shared.look.hoverDelay)), execute: w)
            }
        } else {
            openWork?.cancel(); openWork = nil
            if model.open, !waiting, closeWork == nil {
                let w = DispatchWorkItem { [weak self] in
                    guard let self else { return }; self.closeWork = nil
                    if !self.hot(Self.pointer(), slack: Self.edge) && NSEvent.pressedMouseButtons == 0 { self.setOpen(false) }
                }
                // At once. The few points around it are enough for a hand that slips.
                closeWork = w; DispatchQueue.main.async(execute: w)
            }
        }
    }
    /// Opens from a menu or a shortcut, and stays until the pointer has visited or something else is clicked.
    func open(_ t: NotchModel.Tab? = nil) { if let t, !NotchModel.Tab.inside.contains(t) { if model.open { setOpen(false) }; MainWindow.shared.show(t.page) } else if !model.open { setOpen(true, t) } else if let t { model.pick(t) }; waiting = model.open }
    func clickedAway() { if model.open, waiting, !hot(Self.pointer(), slack: Self.edge) { setOpen(false) } }
    /// Builds the page out of sight. It happens as the pointer arrives, so a click has nothing left to wait for.
    func prepare() { warmUp() }
    /// The first time it is drawn takes longer than a frame. So it is drawn once, out of sight, while nobody is near the notch.
    func rehearse() { guard !model.open, !model.warm, Tour.shared.step == nil, !Activities.shared.locked else { return }; warmUp(); cooling() }
    private func warmUp() { cool?.cancel(); cool = nil; guard !model.warm else { return }; model.settle(); model.warm = true; panel.contentView?.layoutSubtreeIfNeeded(); CATransaction.flush() }
    private func cooling() { cool?.cancel(); let w = DispatchWorkItem { [weak self] in guard let self, !self.model.open else { return }; self.model.warm = false }; cool = w; DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: w) }
    /// Opens on the player or the shelf. Any other page is in the app.
    func setOpen(_ on: Bool, _ tab: NotchModel.Tab? = nil) {
        guard on != model.open, !(on && (Activities.shared.locked || Tour.shared.step != nil)) else { return }
        if let t = tab, !NotchModel.Tab.inside.contains(t) { MainWindow.shared.show(t.page); return }
        waiting = false
        if on {
            Haptic.tap(.levelChange)
        }
        if on { Herald.shared.away(); model.settle(tab) }
        // Building a page takes longer than one frame, so it is done first, out of sight. Turning back halfway then finds it still there.
        if on { prepare() }
        withAnimation(on ? Theme.spring : Theme.away) { model.open = on; model.pull = 0; model.near = false }
        if on { cool?.cancel(); cool = nil } else { cooling(); Herald.shared.closed() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.mouseMoved() }
    }
    /// A list under the pointer that has somewhere to go, which should get the fingers instead of the notch.
    private func list(under e: NSEvent) -> Bool {
        var v = panel.contentView?.hitTest(e.locationInWindow)
        while let x = v { if let s = x as? NSScrollView, let d = s.documentView, d.frame.height - s.contentSize.height > 1 || d.frame.width - s.contentSize.width > 1 { return true }; v = x.superview }
        return false
    }
    /// Two fingers: down opens, up closes. The notch gives under the fingers until it is sure.
    func scrolled(_ e: NSEvent) -> Bool {
        guard e.window === panel, e.hasPreciseScrollingDeltas, !Activities.shared.locked else { return false }
        if let s = Tour.shared.step { return guided(e, s) }
        if e.phase == .began { drag = .zero; spent = false; listing = model.open && list(under: e) }
        if e.phase == .ended || e.phase == .cancelled, model.pull != 0 { withAnimation(Theme.spring) { model.pull = 0 } }
        if listing { return false }
        guard e.momentumPhase == [] else { return true }
        drag.width += e.scrollingDeltaX; drag.height += e.scrollingDeltaY * (e.isDirectionInvertedFromDevice ? 1 : -1)
        guard !spent else { return true }
        let across = abs(drag.width) > abs(drag.height) * 1.6
        if drag.height < -26, !model.open, Herald.shared.card != nil { spent = true; Herald.shared.away() }
        else if drag.height > 26, !model.open { spent = true; if Prefs.shared.openOnHover { setOpen(true) } }
        else if drag.height < -26, model.open { spent = true; setOpen(false) }
        else if across, model.open, abs(drag.width) > 60 { spent = true; let l = NotchModel.Tab.shown, i = (l.firstIndex(of: model.front) ?? 0) + (drag.width < 0 ? 1 : -1); if l.indices.contains(i) { Haptic.tap(); model.pick(l[i]) } }
        else if !across { model.pull = Self.give(drag.height, open: model.open) }
        return true
    }
    /// The same swipes while the tour asks for them.
    private func guided(_ e: NSEvent, _ s: Tour.Step) -> Bool {
        guard s == .swipe else { return false }
        if e.phase == .began { drag = .zero; spent = false }
        if e.phase == .ended || e.phase == .cancelled, model.pull != 0 { withAnimation(Theme.spring) { model.pull = 0 } }
        guard e.momentumPhase == [], !spent else { return true }
        drag.width += e.scrollingDeltaX; drag.height += e.scrollingDeltaY * (e.isDirectionInvertedFromDevice ? 1 : -1)
        if drag.height < -26, abs(drag.height) > abs(drag.width) { spent = Tour.shared.did(.up); model.pull = 0 } else { model.pull = Self.give(drag.height, open: true) }
        return true
    }
    /// How far the edge follows the fingers. It resists more the further it is pulled.
    static func give(_ y: CGFloat, open: Bool) -> CGFloat { let d = open ? min(0, y) : max(0, y); return d == 0 ? 0 : (d < 0 ? -1 : 1) * 22 * (1 - 1 / (abs(d) / 30 + 1)) }
    func clicked(_ e: NSEvent) {
        guard e.window === panel, !model.open, !e.modifierFlags.contains(.control) else { return } // a Control click is a right click
        if Tour.shared.step != nil { _ = Tour.shared.did(.click) } else if Herald.shared.card != nil { Herald.shared.tap() } else { setOpen(true) }
    }
}

final class NotchManager {
    static let shared = NotchManager()
    private(set) var controllers: [NotchController] = []
    private var monitors: [Any] = [], started = false, dragCount = NSPasteboard(name: .drag).changeCount

    private var soon: DispatchWorkItem?
    /// Waits for a slider to settle before making new windows.
    func rebuildSoon() { soon?.cancel(); let w = DispatchWorkItem { [weak self] in self?.rebuild() }; soon = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: w) }
    /// Takes the notch off the screen and stops following the pointer while a game is in front.
    private(set) var resting = false
    var listening: Bool { !monitors.isEmpty }
    /// A resting notch that somebody could see. In full screen, in a game, on the Lock Screen and while it is open there is none.
    var seen: Bool { started && !resting && !Activities.shared.locked && Tour.shared.step == nil && controllers.contains { !$0.model.open && $0.panel.isVisible && $0.panel.occlusionState.contains(.visible) } }
    var takes: Bool { started && !resting && !Activities.shared.locked && Tour.shared.step == nil && controllers.contains { $0.panel.isVisible && $0.panel.occlusionState.contains(.visible) } }
    func rest(_ v: Bool) {
        guard started, v != resting else { return }; resting = v
        if v { controllers.forEach { $0.setOpen(false); $0.panel.orderOut(nil) }; monitors.forEach(NSEvent.removeMonitor); monitors = [] } else { listen(); controllers.forEach { $0.panel.orderFrontRegardless() } }
    }
    func start() {
        started = true; rebuild(); listen(); DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in if !KeyTap.quiet { self?.controllers.first?.rehearse() } }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.changed() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.stay() }
        let d = DistributedNotificationCenter.default()
        d.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in self?.locked() }
        d.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.unlocked() }
    }
    private func listen() {
        guard monitors.isEmpty else { return }
        let move: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: move) { [weak self] _ in self?.controllers.forEach { $0.mouseMoved() } } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: move) { [weak self] e in self?.controllers.forEach { $0.mouseMoved() }; return e } as Any)
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .leftMouseDragged]) { [weak self] e in
            let b = NSPasteboard(name: .drag)
            guard e.type == .leftMouseDragged else {
                self?.dragCount = b.changeCount
                // Give the drop a moment to arrive before the wheel goes away.
                if e.type == .leftMouseDown { Wheel.shared.reset(); self?.controllers.forEach { $0.clickedAway() } } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if NSEvent.pressedMouseButtons == 0 { Wheel.shared.reset(); AirDesk.shared.released() } } }
                return
            }
            if let self, b.changeCount != self.dragCount, b.types?.contains(.fileURL) == true { Wheel.shared.dragged(e.modifierFlags); if !Wheel.shared.visible { self.controllers.forEach { $0.fileDragged() }; AirDesk.shared.dragged(NSEvent.mouseLocation) } }
        } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            (self?.controllers.contains { $0.scrolled(e) } ?? false) ? nil : e } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] e in self?.controllers.forEach { $0.clicked(e) }; return e } as Any)
    }
    /// The displays as they were when the notches were made.
    private var stood: [CGRect] = []
    private static func stand() -> [CGRect] { NSScreen.screens.flatMap { [$0.frame, CGRect(origin: .zero, size: Island.place($0).size)] } }
    /// macOS also says this when the Dock moves or a color profile changes. New windows are made only when a display really changed, or the notch would blink.
    private func changed() { if stood == Self.stand() { stay() } else { rebuild() } }
    /// On every desktop, full screen ones too, it is there and in front.
    private func stay() { guard started, !resting, !Activities.shared.locked else { return }; controllers.forEach { $0.panel.orderFrontRegardless() } }
    func rebuild() {
        guard started else { return }; stood = Self.stand()
        controllers.forEach { $0.close() }
        let builtIn = NSScreen.screens.first { s in (s.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID).map { CGDisplayIsBuiltin($0) != 0 } ?? false }
        controllers = (Prefs.shared.allDisplays ? NSScreen.screens : [builtIn ?? NSScreen.main].compactMap { $0 }).map(NotchController.init); if resting { controllers.forEach { $0.panel.orderOut(nil) } }
        if Activities.shared.locked { raise() }
    }
    private func raise() { controllers.forEach { _ = onset_raise_above_lock(Int32($0.panel.windowNumber)) } }
    func locked() {
        Playing.shared.set(false)
        Wheel.shared.hide(); Launcher.shared.hide(); AirDesk.shared.hide()
        controllers.forEach { $0.setOpen(false) }; Herald.shared.away()
        Activities.shared.locked = true
        guard Prefs.shared.lockScreen else { return }
        raise(); Activities.shared.present(.lock(true), for: 2); LockCards.shared.show()
    }
    func unlocked() {
        Activities.shared.locked = false; LockCards.shared.hide();
        rebuild() // fresh panels return to the normal desktop layer
        if Prefs.shared.lockScreen { Activities.shared.present(.lock(false), for: 1.6) }; Playing.shared.look()
    }
    func toggle() { if let c = controllers.first { if c.model.open { c.setOpen(false) } else { c.open() } } }
    func open(_ t: NotchModel.Tab) { controllers.first?.open(t) }
}
