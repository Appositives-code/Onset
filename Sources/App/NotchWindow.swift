import AppKit
import SwiftUI

final class NotchModel: ObservableObject {
    enum Tab: String, CaseIterable {
        /// From the most useful to the least, which is also their order in the island.
        case now, inbox, calendar, shelf, timer, weather, convert, tools, mixer, activity, power, notes, agents, camera
        var symbol: String { ["weather": "cloud.sun", "agents": "brain", "notes": "note.text", "mixer": "slider.vertical.3", "camera": "web.camera", "now": "play.circle", "calendar": "calendar", "convert": "arrow.triangle.2.circlepath", "inbox": "bell", "shelf": "tray", "timer": "timer", "activity": "waveform.path.ecg", "power": "gauge.with.dots.needle.50percent", "tools": "wrench.and.screwdriver"][rawValue]! }
        var title: String { ["weather": "Weather", "agents": "Agents", "notes": "Notes", "mixer": "Mixer", "camera": "Camera", "now": "Now", "calendar": "Calendar", "convert": "Convert", "inbox": "Inbox", "shelf": "Shelf", "timer": "Timer", "activity": "Activity", "power": "Power", "tools": "Tools"][rawValue]! }
        /// These appear only while their feature is on.
        var feat: Feat? { switch self { case .agents: return .agents; case .notes: return .scratchpad; case .mixer: return .mixer; case .camera: return .camera; case .weather: return .weather; default: return nil } }
        /// The tabs to show, in the chosen order. At least one always stays.
        static func shown(_ l: NotchLook) -> [Tab] {
            let first = l.tabOrder.compactMap(Tab.init(rawValue:)), all = first + allCases.filter { !first.contains($0) }, keep = all.filter { $0.feat.map(Tools.shared.has) ?? true }.filter { !l.hiddenTabs.contains($0.rawValue) }
            return keep.isEmpty ? [.now] : keep
        } }
    @Published var open = false
    /// The page is built and waiting, just before the island opens and until it has closed.
    @Published var warm = false
    @Published var tab: Tab = .now
    /// The page someone is about to choose, built out of sight. Building one takes longer than a frame, so the choice itself then only has to show it.
    @Published private(set) var next: Tab?
    /// The page just left. It fades and is taken apart once the new one has arrived, because that too takes longer than a frame.
    @Published private(set) var last: Tab?
    private var sweep: DispatchWorkItem?
    /// Every page that exists right now, the chosen one first.
    var pages: [Tab] { var l = [tab]; for t in [last, next] { if let t, !l.contains(t) { l.append(t) } }; return l }
    private var aim: DispatchWorkItem?
    /// The pointer rests on a page's icon, or fingers begin to swipe toward it. Never the camera, which would switch on.
    func ready(_ t: Tab?, after wait: Double = 0.03) {
        aim?.cancel(); guard let t else { let w = DispatchWorkItem { [weak self] in self?.next = nil }; aim = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: w); return }
        guard open, t != .camera, t != tab, t != next else { return }
        let w = DispatchWorkItem { [weak self] in guard let self, self.open, t != self.tab else { return }; self.next = t }; aim = w; DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: w)
    }
    func beside(_ n: Int) -> Tab? { let l = Tab.shown(Prefs.shared.look); guard let i = l.firstIndex(of: tab), l.indices.contains(i + n) else { return nil }; return l[i + n] }
    /// The pointer rests on the closed notch, which swells a little to say so.
    @Published var near = false
    /// Whether what lies behind the glass is bright enough for dark words. It takes a clear change to switch, so it never flickers.
    @Published private(set) var bright = false
    func lit(_ v: Double) { let b = Self.bright(v, was: bright); if b != bright { withAnimation(.easeInOut(duration: 0.25)) { bright = b } } }
    static func bright(_ v: Double, was: Bool) -> Bool { v > (was ? 0.50 : 0.64) }
    /// How far two fingers are pulling before the notch lets go and opens or closes.
    @Published var pull: CGFloat = 0
    /// The side the next page comes in from: 1 for the right, -1 for the left.
    @Published var way: CGFloat = 1
    /// When a page was last chosen by hand, so the notch doesn't choose another one straight after.
    var picked = Date.distantPast
    /// The activity in the drop beside the notch, and the width it takes.
    var second: Live?, side: CGFloat = 0
    /// The size at rest, whether that is a real camera notch, and whether the island touches the edge of the screen.
    let notch: CGSize, real: Bool, hangs: Bool
    /// Current visible shape, used to decide which clicks belong to Onset.
    var shape: CGSize = .zero
    init(notch: CGSize, real: Bool, hangs: Bool? = nil) { self.notch = notch; self.real = real; self.hangs = hangs ?? real }
    func pick(_ t: Tab) {
        let l = Tab.shown(Prefs.shared.look); picked = Date(); guard t != tab else { return }
        way = (l.firstIndex(of: t) ?? 0) >= (l.firstIndex(of: tab) ?? 0) ? 1 : -1; aim?.cancel(); sweep?.cancel(); let old = tab
        withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { tab = t; next = nil; last = old == .camera ? nil : old }
        let w = DispatchWorkItem { [weak self] in self?.last = nil }; sweep = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
    }
    /// Goes to a neighboring page. Returns false at either end.
    @discardableResult func turn(_ n: Int) -> Bool {
        guard let t = beside(n) else { return false }; pick(t); return true
    }
    /// Space above the island. One that is a notch touches the edge.
    var top: CGFloat { hangs ? 0 : Island.gap }
    /// The corners at rest, in proportion to the notch: round below, and a small curve outward where it meets the edge.
    var round: CGFloat { hangs ? (notch.height * 0.36).rounded() : notch.height / 2 }
    var lip: CGFloat { hangs ? max(3, (notch.height * 0.12).rounded()) : 0 }
    /// How tall the open island is on this page. Below a real notch the contents start under the camera.
    /// How tall the open island is right now.
    var openHeight: CGFloat { height(Island.page(tab)) }
    func height(_ content: CGFloat, bar: Bool = true) -> CGFloat { Island.open(content, bar: bar) + (real ? notch.height - Island.head + 6 : 0) }
}

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r }
}
final class NotchHost<V: View>: NSHostingView<V> {
    // The panel decides its own size. Measuring the island for one would work everything out again at every step.
    required init(rootView: V) { super.init(rootView: rootView); sizingOptions = [] }
    @MainActor @preconcurrency required dynamic init?(coder: NSCoder) { nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var safeAreaInsets: NSEdgeInsets { NSEdgeInsets() }
}

final class NotchController {
    /// Replaced only by the live check, so it never moves the real pointer.
    static var showEverywhere = false
    static var pointer: () -> NSPoint = { NSEvent.mouseLocation }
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
        panel.isReleasedWhenClosed = false; panel.ignoresMouseEvents = true; panel.acceptsMouseMovedEvents = true
        panel.contentView = NotchHost(rootView: NotchView(model: model, close: { [weak self] in self?.setOpen(false) }))
        panel.setFrame(NSRect(x: f.midX - c.width / 2, y: f.maxY - c.height, width: c.width, height: c.height), display: true)
        panel.orderFrontRegardless()
    }
    func close() { if model.open { Stats.shared.watchers -= 1 }; openWork?.cancel(); closeWork?.cancel(); panel.orderOut(nil); panel.close() }

    private func hot(_ p: NSPoint, slack: CGFloat) -> Bool {
        let s = model.shape, f = screen.frame
        let h = s.height + model.top; return NSRect(x: f.midX - s.width / 2 - slack, y: f.maxY - h - slack, width: s.width + slack * 2 + model.side, height: h + slack + 2).contains(p)
    }
    /// Whether a point is on the drop rather than the notch.
    private func onDrop(_ p: NSPoint) -> Bool { model.side > 0 && !model.open && p.x > screen.frame.midX + model.shape.width / 2 - 6 }
    private var showingMessage: Bool { switch Activities.shared.current { case .message, .update: return true; default: return false } }
    /// Dragging files onto the notch opens the shelf.
    func fileDragged() {
        guard !model.open, Tour.shared.step == nil, !Activities.shared.locked, hot(Self.pointer(), slack: 24) else { return }
        openWork?.cancel(); openWork = nil; setOpen(true, model.tab == .convert ? .convert : .shelf)
    }
    func mouseMoved() {
        let p = Self.pointer(), inside = hot(p, slack: model.open ? 14 : 0)
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        let near = inside && !model.open && Tour.shared.step == nil && !Activities.shared.locked
        if near, !model.near { prepare() } else if !near, model.near, !model.open { cooling() }
        if near != model.near { withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) { model.near = near } }
        if inside {
            waiting = false; closeWork?.cancel(); closeWork = nil
            if !model.open, Tour.shared.step == nil, !showingMessage, openWork == nil, Prefs.shared.openOnHover, NSEvent.pressedMouseButtons == 0 {
                let w = DispatchWorkItem { [weak self] in
                    guard let self else { return }; self.openWork = nil; let p = Self.pointer()
                    if self.hot(p, slack: 0) { self.setOpen(true, self.onDrop(p) ? self.model.second?.tab : nil) }
                }
                openWork = w; DispatchQueue.main.asyncAfter(deadline: .now() + min(1.5, max(0.03, Prefs.shared.look.hoverDelay)), execute: w)
            }
        } else {
            openWork?.cancel(); openWork = nil
            if model.open, !waiting, closeWork == nil {
                let w = DispatchWorkItem { [weak self] in
                    guard let self else { return }; self.closeWork = nil
                    if !self.hot(Self.pointer(), slack: 14) && NSEvent.pressedMouseButtons == 0 { self.setOpen(false) }
                }
                closeWork = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: w)
            }
        }
    }
    /// Opens from a menu or a shortcut, and stays until the pointer has visited or something else is clicked.
    func open(_ t: NotchModel.Tab? = nil) { if model.open { if let t { model.pick(t) } } else { setOpen(true, t) }; waiting = model.open }
    func clickedAway() { if model.open, waiting, !hot(Self.pointer(), slack: 14) { setOpen(false) } }
    /// Builds the page out of sight. It happens as the pointer arrives, so a click has nothing left to wait for.
    func prepare() { settle(); warmUp() }
    /// The first time a page is drawn takes longer than a frame. So each is drawn once, out of sight, while nobody is near the notch.
    private var home: NotchModel.Tab?
    func rehearse() { guard home == nil, !model.open, !model.warm else { return }; home = model.tab; rehearse(NotchModel.Tab.shown(Prefs.shared.look).filter { $0 != .camera }[...]) }
    private func rehearse(_ l: ArraySlice<NotchModel.Tab>) {
        guard home != nil else { return }; guard let t = l.first, !model.open, !model.near, Tour.shared.step == nil, !Activities.shared.locked else { settle(); return }
        turnUnseen(t); if model.warm { panel.contentView?.layoutSubtreeIfNeeded(); CATransaction.flush() } else { warmUp() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.rehearse(l.dropFirst()) }
    }
    /// Back to the page it was on.
    private func settle() { guard let h = home else { return }; home = nil; turnUnseen(h); cooling() }
    /// To another page while nobody sees it. Without this, the marker in the row of icons glides there and the whole notch is drawn again at every step.
    private func turnUnseen(_ t: NotchModel.Tab) { var a = Transaction(); a.disablesAnimations = true; withTransaction(a) { model.tab = t } }
    private func warmUp() { cool?.cancel(); cool = nil; guard !model.warm else { return }; model.warm = true; panel.contentView?.layoutSubtreeIfNeeded(); CATransaction.flush() }
    private func cooling() { cool?.cancel(); let w = DispatchWorkItem { [weak self] in guard let self, !self.model.open else { return }; self.model.warm = false }; cool = w; DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: w) }
    /// Opens on the page asked for. Otherwise on the one that goes with what the notch is showing, unless a page was just chosen by hand.
    func setOpen(_ on: Bool, _ tab: NotchModel.Tab? = nil) {
        guard on != model.open, !(on && (Activities.shared.locked || Tour.shared.step != nil)) else { return }
        settle(); Stats.shared.watchers += on ? 1 : -1; waiting = false
        if on {
            let shown = NotchModel.Tab.shown(Prefs.shared.look)
            if let t = tab { model.tab = t; model.picked = Date() } else if Date().timeIntervalSince(model.picked) > 20, let t = Live.now.first?.tab, shown.contains(t) { model.tab = t }
            Haptic.tap(.levelChange)
        }
        // Building a page takes longer than one frame, so it is done first, out of sight. Turning back halfway then finds it still there.
        if on { prepare() }
        withAnimation(Theme.spring) { model.open = on; model.pull = 0; model.near = false }; if !on { model.ready(nil) }
        if on { cool?.cancel(); cool = nil } else { cooling() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.mouseMoved() }
    }
    /// A list under the pointer that has somewhere to go, which should get the fingers instead of the notch.
    private func list(under e: NSEvent) -> Bool {
        var v = panel.contentView?.hitTest(e.locationInWindow)
        while let x = v { if let s = x as? NSScrollView, let d = s.documentView, d.frame.height - s.contentSize.height > 1 || d.frame.width - s.contentSize.width > 1 { return true }; v = x.superview }
        return false
    }
    /// Two fingers: down opens, up closes, across changes track or page. The notch gives under the fingers until it is sure.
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
        if across, model.open, abs(drag.width) > 8, abs(drag.width) <= 60 { model.ready(model.beside(drag.width < 0 ? 1 : -1), after: 0) }
        if across, abs(drag.width) > 60 { spent = true; swiped(drag.width < 0 ? 1 : -1) }
        else if drag.height < -22, !model.open, Activities.shared.current != nil { spent = true; Activities.shared.dismiss() }
        else if drag.height > 26, !model.open { spent = true; if Prefs.shared.openOnHover { setOpen(true) } }
        else if drag.height < -26, model.open { spent = true; setOpen(false) }
        else if !across { model.pull = Self.give(drag.height, open: model.open) }
        return true
    }
    /// The same swipes while the tour asks for them.
    private func guided(_ e: NSEvent, _ s: Tour.Step) -> Bool {
        guard s == .swipe || s == .pages else { return false }
        if e.phase == .began { drag = .zero; spent = false }
        if e.phase == .ended || e.phase == .cancelled, model.pull != 0 { withAnimation(Theme.spring) { model.pull = 0 } }
        guard e.momentumPhase == [], !spent else { return true }
        drag.width += e.scrollingDeltaX; drag.height += e.scrollingDeltaY * (e.isDirectionInvertedFromDevice ? 1 : -1)
        if s == .pages { if abs(drag.width) > 60, abs(drag.width) > abs(drag.height) * 1.6 { spent = Tour.shared.did(.side) } }
        else if drag.height < -26, abs(drag.height) > abs(drag.width) { spent = Tour.shared.did(.up); model.pull = 0 } else { model.pull = Self.give(drag.height, open: true) }
        return true
    }
    /// How far the edge follows the fingers. It resists more the further it is pulled.
    static func give(_ y: CGFloat, open: Bool) -> CGFloat { let d = open ? min(0, y) : max(0, y); return d == 0 ? 0 : (d < 0 ? -1 : 1) * 22 * (1 - 1 / (abs(d) / 30 + 1)) }
    private func swiped(_ n: Int) {
        if model.open, Prefs.shared.look.swipePages || model.tab != .now { if model.turn(n) { Haptic.tap() } }
        else if Media.shared.track != nil { Media.shared.send(n > 0 ? .next : .previous); Haptic.tap() }
    }
    func clicked(_ e: NSEvent) {
        guard e.window === panel, !model.open else { return }
        if Tour.shared.step != nil { _ = Tour.shared.did(.click); return }
        let a = Activities.shared
        switch a.current {
        case .message(let n): Inbox.shared.open(n); a.dismiss()
        case .update: a.dismiss(); MainWindow.shared.nav.tab = .about; MainWindow.shared.show(.settings)
        case .event(let t, _): if let u = CalendarStore.shared.items.first(where: { $0.title == t })?.link { a.dismiss(); NSWorkspace.shared.open(u) } else { setOpen(true) }
        case .converted: a.dismiss(); setOpen(true, .convert)
        case .timerDone: a.dismiss()
        default: setOpen(true, onDrop(Self.pointer()) ? model.second?.tab : nil)
        }
    }
}

final class NotchManager {
    static let shared = NotchManager()
    private(set) var controllers: [NotchController] = []
    private var monitors: [Any] = [], started = false, dragCount = NSPasteboard(name: .drag).changeCount

    private var soon: DispatchWorkItem?
    /// Waits for a slider to settle before making new windows.
    func rebuildSoon() { soon?.cancel(); let w = DispatchWorkItem { [weak self] in self?.rebuild() }; soon = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: w) }
    func start() {
        started = true; rebuild(); DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in if !KeyTap.quiet { self?.controllers.first?.rehearse() } }
        let move: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: move) { [weak self] _ in self?.controllers.forEach { $0.mouseMoved() }; Launcher.shared.pointer(NSEvent.mouseLocation) } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: move) { [weak self] e in self?.controllers.forEach { $0.mouseMoved() }; Launcher.shared.pointer(NSEvent.mouseLocation); return e } as Any)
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
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.rebuild() }
        let d = DistributedNotificationCenter.default()
        d.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in self?.locked() }
        d.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.unlocked() }
    }
    func rebuild() {
        guard started else { return }
        controllers.forEach { $0.close() }
        let builtIn = NSScreen.screens.first { s in (s.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID).map { CGDisplayIsBuiltin($0) != 0 } ?? false }
        controllers = (Prefs.shared.allDisplays ? NSScreen.screens : [builtIn ?? NSScreen.main].compactMap { $0 }).map(NotchController.init)
        if Activities.shared.locked { raise() }
    }
    private func raise() { controllers.forEach { _ = onset_raise_above_lock(Int32($0.panel.windowNumber)) } }
    func locked() {
        Wheel.shared.hide(); Launcher.shared.hide(); AirDesk.shared.hide()
        controllers.forEach { $0.setOpen(false) }
        Activities.shared.locked = true; FaceLock.shared.locked()
        if FaceLock.shared.on { raise() }; guard Prefs.shared.lockScreen else { return }
        raise(); Activities.shared.present(.lock(true), for: 2); LockCards.shared.show()
    }
    func unlocked() {
        Activities.shared.locked = false; FaceLock.shared.unlocked(); LockCards.shared.hide();
        rebuild() // fresh panels return to the normal desktop layer
        if Prefs.shared.lockScreen { Activities.shared.present(.lock(false), for: 1.6) }
    }
    func toggle() { if let c = controllers.first { if c.model.open { c.setOpen(false) } else { c.open() } } }
    func open(_ t: NotchModel.Tab) { controllers.first?.open(t) }
}
