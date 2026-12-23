import AppKit
import SwiftUI

final class NotchModel: ObservableObject {
    enum Tab: String, CaseIterable { case now, calendar, inbox, shelf, convert, timer, activity, power, tools, agents, notes, mixer, camera
        var symbol: String { ["agents": "brain", "notes": "note.text", "mixer": "slider.vertical.3", "camera": "web.camera", "now": "play.circle", "calendar": "calendar", "convert": "arrow.triangle.2.circlepath", "inbox": "bell", "shelf": "tray", "timer": "timer", "activity": "waveform.path.ecg", "power": "gauge.with.dots.needle.50percent", "tools": "wrench.and.screwdriver"][rawValue]! }
        var title: String { ["agents": "Agents", "notes": "Notes", "mixer": "Mixer", "camera": "Camera", "now": "Now", "calendar": "Calendar", "convert": "Convert", "inbox": "Inbox", "shelf": "Shelf", "timer": "Timer", "activity": "Activity", "power": "Power", "tools": "Tools"][rawValue]! }
        /// These appear only while their feature is on.
        var feat: Feat? { switch self { case .agents: return .agents; case .notes: return .scratchpad; case .mixer: return .mixer; case .camera: return .camera; default: return nil } }
        /// The tabs to show, in the chosen order. At least one always stays.
        static func shown(_ l: NotchLook) -> [Tab] {
            let first = l.tabOrder.compactMap(Tab.init(rawValue:)), all = first + allCases.filter { !first.contains($0) }, keep = all.filter { $0.feat.map(Tools.shared.has) ?? true }.filter { !l.hiddenTabs.contains($0.rawValue) }
            return keep.isEmpty ? [.now] : keep
        } }
    @Published var open = false
    @Published var tab: Tab = .now
    let notch: CGSize, real: Bool
    /// Current visible shape, used to decide which clicks belong to Onset.
    var shape: CGSize = .zero
    init(notch: CGSize, real: Bool) { self.notch = notch; self.real = real }
    static var openSize: CGSize { let l = Prefs.shared.look; return CGSize(width: l.safeWidth, height: l.safeHeight) }
}

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r }
}
final class NotchHost<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var safeAreaInsets: NSEdgeInsets { NSEdgeInsets() }
}

final class NotchController {
    /// Replaced only by the live check, so it never moves the real pointer.
    static var showEverywhere = false
    static var pointer: () -> NSPoint = { NSEvent.mouseLocation }
    let model: NotchModel, panel: NotchPanel, screen: NSScreen
    private var openWork: DispatchWorkItem?, closeWork: DispatchWorkItem?
    private var drag = CGSize.zero, spent = false

    init(screen: NSScreen) {
        self.screen = screen
        let look = Prefs.shared.look
        var size = CGSize(width: min(320, max(120, look.simulatedWidth)), height: max(24, screen.frame.maxY - screen.visibleFrame.maxY)), real = false
        if screen.safeAreaInsets.top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            size = CGSize(width: screen.frame.width - l.width - r.width + 4, height: screen.safeAreaInsets.top); real = true
        }
        if size.height > 60 { size.height = 32 }
        // A real notch can only be covered, never made smaller.
        size.width += CGFloat(min(160, max(0, look.extraWidth))); size.height += CGFloat(min(24, max(0, look.extraHeight)))
        model = NotchModel(notch: size, real: real)
        let f = screen.frame, c = CGSize(width: min(f.width, max(NotchModel.openSize.width, size.width + 320) + 100), height: NotchModel.openSize.height + size.height + 60)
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
        return NSRect(x: f.midX - s.width / 2 - slack, y: f.maxY - s.height - slack, width: s.width + slack * 2, height: s.height + slack + 2).contains(p)
    }
    private var showingMessage: Bool { switch Activities.shared.current { case .message, .update: return true; default: return false } }
    /// Dragging files onto the notch opens the shelf.
    func fileDragged() {
        guard !model.open, !Activities.shared.locked, hot(Self.pointer(), slack: 24) else { return }
        openWork?.cancel(); openWork = nil; if model.tab != .convert { model.tab = .shelf }; setOpen(true)
    }
    func mouseMoved() {
        let p = Self.pointer(), inside = hot(p, slack: model.open ? 14 : 0)
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        if inside {
            closeWork?.cancel(); closeWork = nil
            if !model.open, !showingMessage, openWork == nil, Prefs.shared.openOnHover, NSEvent.pressedMouseButtons == 0 {
                let w = DispatchWorkItem { [weak self] in
                    guard let self else { return }; self.openWork = nil
                    if self.hot(Self.pointer(), slack: 0) { self.setOpen(true) }
                }
                openWork = w; DispatchQueue.main.asyncAfter(deadline: .now() + min(1.5, max(0.05, Prefs.shared.look.hoverDelay)), execute: w)
            }
        } else {
            openWork?.cancel(); openWork = nil
            if model.open, closeWork == nil {
                let w = DispatchWorkItem { [weak self] in
                    guard let self else { return }; self.closeWork = nil
                    if !self.hot(Self.pointer(), slack: 14) && NSEvent.pressedMouseButtons == 0 { self.setOpen(false) }
                }
                closeWork = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: w)
            }
        }
    }
    func setOpen(_ on: Bool) {
        guard on != model.open, !(on && Activities.shared.locked) else { return }
        Stats.shared.watchers += on ? 1 : -1
        if on, Prefs.shared.look.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
        withAnimation(Theme.spring) { model.open = on }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.mouseMoved() }
    }
    /// Two-finger gestures: down opens, up closes, sideways changes track.
    func scrolled(_ e: NSEvent) -> Bool {
        guard e.window === panel, e.hasPreciseScrollingDeltas, !Activities.shared.locked else { return false }
        if e.phase == .began { drag = .zero; spent = false }
        guard e.momentumPhase == [] else { return true }
        drag.width += e.scrollingDeltaX; drag.height += e.scrollingDeltaY * (e.isDirectionInvertedFromDevice ? 1 : -1)
        guard !spent else { return true }
        if abs(drag.width) > 60, abs(drag.width) > abs(drag.height) * 1.6, Media.shared.track != nil, !model.open || model.tab == .now {
            spent = true; Media.shared.send(drag.width < 0 ? .next : .previous)
        } else if drag.height < -22, !model.open, Activities.shared.current != nil { spent = true; Activities.shared.dismiss() }
        else if drag.height > 26, !model.open { spent = true; setOpen(true) }
        else if drag.height < -26, model.open { spent = true; setOpen(false) }
        return true
    }
    func clicked(_ e: NSEvent) {
        guard e.window === panel, !model.open else { return }
        if case .message(let n) = Activities.shared.current { Inbox.shared.open(n); Activities.shared.dismiss() }
        else if case .update = Activities.shared.current { Activities.shared.dismiss(); MainWindow.shared.show(.settings) }
        else if case .event(let t, _) = Activities.shared.current, let u = CalendarStore.shared.items.first(where: { $0.title == t })?.link { Activities.shared.dismiss(); NSWorkspace.shared.open(u) }
        else if case .converted = Activities.shared.current { Activities.shared.dismiss(); model.tab = .convert; setOpen(true) } else { setOpen(true) }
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
        started = true; rebuild()
        let move: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: move) { [weak self] _ in self?.controllers.forEach { $0.mouseMoved() }; Launcher.shared.pointer(NSEvent.mouseLocation) } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: move) { [weak self] e in self?.controllers.forEach { $0.mouseMoved() }; Launcher.shared.pointer(NSEvent.mouseLocation); return e } as Any)
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .leftMouseDragged]) { [weak self] e in
            let b = NSPasteboard(name: .drag)
            guard e.type == .leftMouseDragged else {
                self?.dragCount = b.changeCount
                // Give the drop a moment to arrive before the wheel goes away.
                if e.type == .leftMouseDown { Wheel.shared.reset() } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if NSEvent.pressedMouseButtons == 0 { Wheel.shared.reset() } } }
                return
            }
            if let self, b.changeCount != self.dragCount, b.types?.contains(.fileURL) == true { Wheel.shared.dragged(e.modifierFlags); if !Wheel.shared.visible { self.controllers.forEach { $0.fileDragged() } } }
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
        Wheel.shared.hide(); Launcher.shared.hide()
        controllers.forEach { $0.setOpen(false) }
        Activities.shared.locked = true
        guard Prefs.shared.lockScreen else { return }
        raise(); Activities.shared.present(.lock(true), for: 2); LockCards.shared.show()
    }
    func unlocked() {
        Activities.shared.locked = false; LockCards.shared.hide()
        rebuild() // fresh panels return to the normal desktop layer
        if Prefs.shared.lockScreen { Activities.shared.present(.lock(false), for: 1.6) }
    }
    func toggle() { if let c = controllers.first { c.setOpen(!c.model.open) } }
}
