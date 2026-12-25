import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ScreenCaptureKit
import SwiftUI

/// Reads and moves other apps' windows. Positions here have their origin at the top left of the main screen.
enum AX {
    static func value(_ e: AXUIElement, _ a: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
    static func string(_ e: AXUIElement, _ a: String) -> String? { value(e, a) as? String }
    static func bool(_ e: AXUIElement, _ a: String) -> Bool { value(e, a) as? Bool ?? false }
    static func element(_ e: AXUIElement, _ a: String) -> AXUIElement? { guard let v = value(e, a), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }; return (v as! AXUIElement) }
    static func elements(_ e: AXUIElement, _ a: String) -> [AXUIElement] { value(e, a) as? [AXUIElement] ?? [] }
    static func at(_ p: CGPoint) -> AXUIElement? { let s = AXUIElementCreateSystemWide(); AXUIElementSetMessagingTimeout(s, 0.15); var e: AXUIElement?; return AXUIElementCopyElementAtPosition(s, Float(p.x), Float(p.y), &e) == .success ? e : nil }
    static func window(at p: CGPoint) -> AXWin? {
        guard var e = at(p) else { return nil }
        if string(e, kAXRoleAttribute) != kAXWindowRole { guard let w = element(e, kAXWindowAttribute) else { return nil }; e = w }
        return AXWin(e)
    }
    static func focused() -> AXWin? {
        guard let a = NSWorkspace.shared.frontmostApplication, a.processIdentifier != getpid() else { return nil }
        let e = AXUIElementCreateApplication(a.processIdentifier); AXUIElementSetMessagingTimeout(e, 0.5)
        return (element(e, kAXFocusedWindowAttribute) ?? element(e, kAXMainWindowAttribute)).flatMap(AXWin.init)
    }
    static func windows(_ pid: pid_t) -> [AXWin] {
        let e = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(e, 0.3)
        return elements(e, kAXWindowsAttribute).compactMap(AXWin.init).filter { let s = string($0.element, kAXSubroleAttribute); return s == kAXStandardWindowSubrole || s == kAXDialogSubrole || $0.minimized }
    }
    /// Turns a screen rectangle measured from the bottom left into one measured from the top left. Works both ways.
    static func flip(_ r: CGRect) -> CGRect { let h = NSScreen.screens.first?.frame.maxY ?? 0; return CGRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height) }
}
struct AXWin {
    let element: AXUIElement, pid: pid_t
    init?(_ e: AXUIElement) { var p: pid_t = 0; guard AXUIElementGetPid(e, &p) == .success else { return nil }; element = e; pid = p }
    var id: CGWindowID { onset_window_id(element) }
    var title: String { AX.string(element, kAXTitleAttribute) ?? "" }
    var bundle: String { NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "" }
    var minimized: Bool { get { AX.bool(element, kAXMinimizedAttribute) } nonmutating set { AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, newValue as CFBoolean) } }
    var fullScreen: Bool { get { AX.bool(element, "AXFullScreen") } nonmutating set { AXUIElementSetAttributeValue(element, "AXFullScreen" as CFString, newValue as CFBoolean) } }
    var frame: CGRect? {
        var p = CGPoint.zero, s = CGSize.zero
        guard let a = AX.value(element, kAXPositionAttribute), let b = AX.value(element, kAXSizeAttribute), CFGetTypeID(a) == AXValueGetTypeID(), CFGetTypeID(b) == AXValueGetTypeID(), AXValueGetValue(a as! AXValue, .cgPoint, &p), AXValueGetValue(b as! AXValue, .cgSize, &s) else { return nil }
        return CGRect(origin: p, size: s)
    }
    func move(_ p: CGPoint) { var p = p; if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, v) } }
    func size(_ s: CGSize) { var s = s; if let v = AXValueCreate(.cgSize, &s) { AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, v) } }
    /// Some apps slide their windows while an assistive feature is on, which makes them land in the wrong place, so it is paused.
    func set(_ r: CGRect) {
        let a = AXUIElementCreateApplication(pid), k = "AXEnhancedUserInterface" as CFString, was = AX.bool(a, "AXEnhancedUserInterface")
        if was { AXUIElementSetAttributeValue(a, k, kCFBooleanFalse) }
        size(r.size); move(r.origin); size(r.size)
        if was { AXUIElementSetAttributeValue(a, k, kCFBooleanTrue) }
    }
    func raise() { AXUIElementPerformAction(element, kAXRaiseAction as CFString) }
    func focus() { if minimized { minimized = false }; AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue); raise(); let a = NSRunningApplication(processIdentifier: pid); if a?.isHidden == true { a?.unhide() }; a?.activate() }
    func close() { if let b = AX.element(element, kAXCloseButtonAttribute) { AXUIElementPerformAction(b, kAXPressAction as CFString) } }
}

// MARK: Layouts

final class Layouts {
    static let shared = Layouts()
    private var before: [CGWindowID: CGRect] = [:], last: (id: CGWindowID, snap: Snap, frame: CGRect, times: Int)?
    static func screens() -> [(full: CGRect, usable: CGRect)] { NSScreen.screens.map { (AX.flip($0.frame), AX.flip($0.visibleFrame)) } }
    /// The screen holding most of a window.
    static func index(_ f: CGRect, _ s: [CGRect]) -> Int { s.indices.max { a, b in func area(_ i: Int) -> CGFloat { let x = s[i].intersection(f); return x.isNull ? 0 : x.width * x.height }; return area(a) < area(b) } ?? 0 }
    func apply(_ s: Snap, to window: AXWin? = nil, repeats: Bool = true) {
        guard AXIsProcessTrusted() else { KeyTap.ask(); return }
        let p = Tools.shared.windows; guard let w = window ?? AX.focused(), !p.skip.contains(w.bundle), let f = w.frame else { Chime.refuse(); return }
        if s == .fullScreen { w.fullScreen.toggle(); return }; if w.fullScreen { w.fullScreen = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { self.apply(s, to: w, repeats: repeats) }; return }
        let id = w.id, scr = Self.screens(), i = Self.index(f, scr.map(\.full)); guard scr.indices.contains(i) else { return }
        if s == .restore { if let b = before[id] { w.set(b); before[id] = nil; last = nil }; return }
        if s == .nextDisplay || s == .previousDisplay {
            guard scr.count > 1 else { return }
            let order = scr.indices.sorted { (scr[$0].full.minX, scr[$0].full.minY) < (scr[$1].full.minX, scr[$1].full.minY) }, n = order.firstIndex(of: i)! + (s == .nextDisplay ? 1 : -1), j = order[(n + order.count) % order.count]
            w.set(Snap.carry(f, from: scr[i].usable, to: scr[j].usable)); return
        }
        var times = 0; if repeats, p.cycle, let l = last, l.id == id, l.snap == s, near(l.frame, f) { times = l.times + 1 }
        guard let r = s.next(times).frame(in: scr[i].usable, window: f, gap: p.gap, edge: p.edge, almost: p.almost) else { return }
        if before[id] == nil || last?.id != id { before[id] = last?.id == id ? before[id] : before[id].flatMap { near(f, $0) ? nil : $0 } ?? f }
        w.set(r)
        // Windows with a smallest size may stick out of the screen, so pull them back in.
        if let n = w.frame, n.maxX > scr[i].usable.maxX + 1 || n.maxY > scr[i].usable.maxY + 1 { w.move(CGPoint(x: max(scr[i].usable.minX, min(n.minX, scr[i].usable.maxX - n.width)), y: max(scr[i].usable.minY, min(n.minY, scr[i].usable.maxY - n.height)))) }
        last = (id, s, w.frame ?? r, times); if before.count > 200 { before = before.filter { $0.key == id } }
    }
    private func near(_ a: CGRect, _ b: CGRect) -> Bool { abs(a.minX - b.minX) < 6 && abs(a.minY - b.minY) < 6 && abs(a.width - b.width) < 6 && abs(a.height - b.height) < 6 }
    /// The size a window had before it was arranged, for pulling it off an edge.
    func original(_ id: CGWindowID) -> CGRect? { before[id] }
    func forget(_ id: CGWindowID) { before[id] = nil; if last?.id == id { last = nil } }
    func movePointer() {
        let s = NSScreen.screens.sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }; guard s.count > 1, let p = CGEvent(source: nil)?.location else { return }
        let r = s.map { AX.flip($0.frame) }, i = r.firstIndex { $0.contains(p) } ?? 0, a = r[i], b = r[(i + 1) % r.count]
        CGWarpMouseCursorPosition(CGPoint(x: b.minX + (p.x - a.minX) / a.width * b.width, y: b.minY + (p.y - a.minY) / a.height * b.height)); CGAssociateMouseAndMouseCursorPosition(1)
    }
}

/// Watches windows being dragged and offers a place when they reach an edge.
final class EdgeSnap {
    static let shared = EdgeSnap()
    private var monitors: [Any] = [], win: AXWin?, from: CGRect?, moving = false, looked = false, target: Snap?, panel: NSPanel?
    func start() {
        guard monitors.isEmpty else { return }
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] e in e.type == .leftMouseUp ? self?.drop() : self?.drag() } as Any)
    }
    func stop() { monitors.forEach(NSEvent.removeMonitor); monitors = []; reset() }
    private func reset() { win = nil; from = nil; moving = false; looked = false; target = nil; panel?.orderOut(nil) }
    private func drag() {
        guard let p = CGEvent(source: nil)?.location else { return }
        if !looked { looked = true; win = AX.focused(); from = win?.frame; if let w = win, Tools.shared.windows.skip.contains(w.bundle) { win = nil } }
        guard let w = win, let s = from else { return }
        if !moving {
            guard let f = w.frame else { return }
            guard f.size == s.size else { win = nil; return } // it is being resized
            guard f.origin != s.origin else { return }
            moving = true
            // Pulling an arranged window away gives it its old size back.
            if Tools.shared.windows.unsnap, let o = Layouts.shared.original(w.id), o.size != f.size { w.size(o.size); Layouts.shared.forget(w.id) }
        }
        let scr = Layouts.screens(), z = scr.first { $0.full.insetBy(dx: -2, dy: -2).contains(p) }.flatMap { s in SnapZone.at(p, in: s.full).map { (s, $0) } }
        let t = z.flatMap { Tools.shared.windows.action($0.1) }
        guard t != target else { return }; target = t
        if let t, let s = z?.0.usable, let r = t.frame(in: s, window: w.frame ?? s, gap: Tools.shared.windows.gap, edge: Tools.shared.windows.edge, almost: Tools.shared.windows.almost) { show(AX.flip(r)) } else { panel?.orderOut(nil) }
    }
    private func drop() { let w = win, t = target; reset(); if let w, let t { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { Layouts.shared.apply(t, to: w, repeats: false) } } }
    private func show(_ r: CGRect) {
        if panel == nil {
            let p = NSPanel(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.level = .floating; p.ignoresMouseEvents = true; p.hasShadow = false; p.isReleasedWhenClosed = false; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            p.contentView = NSHostingView(rootView: RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accent.opacity(0.22)).overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.accent.opacity(0.8), lineWidth: 2)).padding(6).environment(\.colorScheme, .dark)); panel = p
        }
        guard let p = panel else { return }
        if !p.isVisible { p.setFrame(r.insetBy(dx: r.width * 0.04, dy: r.height * 0.04), display: true); p.alphaValue = 0; p.orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup { $0.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.16; p.animator().setFrame(r, display: true); p.animator().alphaValue = 1 }
    }
}

/// Moves or resizes the window under the pointer while keys are held.
final class DragWindow {
    static let shared = DragWindow()
    private var win: AXWin?, from = CGPoint.zero, frame = CGRect.zero, resize = false, corner = (x: 1.0, y: 1.0), pending: CGPoint?
    func begin(at p: CGPoint, resize r: Bool, raise: Bool) {
        win = nil; guard let w = AX.window(at: p), !Tools.shared.windows.skip.contains(w.bundle), !w.fullScreen, let f = w.frame else { return }
        win = w; from = p; frame = f; resize = r; corner = (p.x < f.midX ? -1 : 1, p.y < f.midY ? -1 : 1); if raise { w.focus() }
    }
    /// Only the latest position matters, so slow apps never fall behind the pointer.
    func move(to p: CGPoint) { let idle = pending == nil; pending = p; if idle { DispatchQueue.main.async { [weak self] in self?.apply() } } }
    private func apply() {
        guard let p = pending else { return }; pending = nil; guard let w = win else { return }
        let r = Self.result(frame, dx: p.x - from.x, dy: p.y - from.y, corner: resize ? corner : nil); if resize { w.size(r.size) }; w.move(r.origin)
    }
    static func result(_ f: CGRect, dx: Double, dy: Double, corner c: (x: Double, y: Double)?) -> CGRect {
        guard let c else { return f.offsetBy(dx: dx, dy: dy) }
        let w = max(120, f.width + dx * c.x), h = max(80, f.height + dy * c.y); return CGRect(x: c.x < 0 ? f.maxX - w : f.minX, y: c.y < 0 ? f.maxY - h : f.minY, width: w, height: h)
    }
    func end() { apply(); win = nil }
}

enum GreenButton {
    /// Runs on the listening thread. True when the click was dealt with.
    static func press(at p: CGPoint, skip: [String]) -> Bool {
        guard let e = AX.at(p), AX.string(e, kAXRoleAttribute) == kAXButtonRole, let s = AX.string(e, kAXSubroleAttribute), s == kAXFullScreenButtonSubrole || s == kAXZoomButtonSubrole, let w = AX.element(e, kAXWindowAttribute).flatMap(AXWin.init), !w.fullScreen, !skip.contains(w.bundle) else { return false }
        DispatchQueue.main.async {
            guard let f = w.frame else { return }; let s = Layouts.screens(), i = Layouts.index(f, s.map(\.full)); guard s.indices.contains(i) else { return }
            let u = s[i].usable; Layouts.shared.apply(abs(f.width - u.width) < 24 && abs(f.height - u.height) < 24 ? .restore : .maximize, to: w, repeats: false)
        }
        return true
    }
}

// MARK: The Dock

struct DockIcon {
    let bundle: String, name: String, frame: CGRect
    private static var pid: pid_t? { NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier }
    /// A quick test that saves asking the Dock about every click.
    static func near(_ p: CGPoint) -> Bool {
        var n: UInt32 = 0, d = CGDirectDisplayID(); guard CGGetDisplaysWithPoint(p, 1, &d, &n) == .success, n > 0 else { return false }
        let b = CGDisplayBounds(d); return p.y > b.maxY - 150 || p.x < b.minX + 150 || p.x > b.maxX - 150
    }
    static func at(_ p: CGPoint) -> DockIcon? {
        guard let e = AX.at(p) else { return nil }; var q: pid_t = 0; AXUIElementGetPid(e, &q)
        guard q == pid, AX.string(e, kAXSubroleAttribute) == kAXApplicationDockItemSubrole, let u = AX.value(e, kAXURLAttribute) as? URL, let b = Bundle(url: u)?.bundleIdentifier, let w = AXWin(e), let f = w.frame else { return nil }
        return DockIcon(bundle: b, name: AX.string(e, kAXTitleAttribute) ?? "", frame: f)
    }
}
enum DockClicks {
    static func handle(_ d: DockIcon, _ act: WindowPrefs.DockAct) -> Bool {
        guard let a = NSRunningApplication.runningApplications(withBundleIdentifier: d.bundle).first else { return false }
        let w = AX.windows(a.processIdentifier), open = w.filter { !$0.minimized }; guard !open.isEmpty else { return false } // macOS brings minimized windows back itself
        switch act {
        case .hide: DispatchQueue.main.async { a.hide() }
        case .minimize: DispatchQueue.main.async { open.forEach { $0.minimized = true } }
        case .cycle: guard open.count > 1, let l = open.last else { return false }; DispatchQueue.main.async { l.focus() }
        }
        return true
    }
}

// MARK: Window pictures

/// Pictures of other windows, taken only while a preview is on screen.
final class Thumbs: ObservableObject {
    static let shared = Thumbs()
    @Published private(set) var images: [CGWindowID: NSImage] = [:]
    static var allowed: Bool { CGPreflightScreenCaptureAccess() }
    func load(_ ids: [CGWindowID], width: Double) {
        images = images.filter { ids.contains($0.key) }; guard Self.allowed, !ids.isEmpty else { return }
        Task { @MainActor in
            guard let c = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return }
            for w in ids.compactMap({ i in c.windows.first { $0.windowID == i } }) where w.frame.width > 40 {
                let g = SCStreamConfiguration(), k = min(1, width * 2 / w.frame.width); g.width = max(1, Int(w.frame.width * k)); g.height = max(1, Int(w.frame.height * k)); g.showsCursor = false; g.ignoreShadowsSingleWindow = true
                if let i = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: g) { self.images[w.windowID] = NSImage(cgImage: i, size: .zero) }
            }
        }
    }
    func clear() { images = [:] }
}
struct WinItem: Identifiable {
    let win: AXWin?, app: NSRunningApplication, title: String, windowID: CGWindowID, minimized: Bool
    var id: String { windowID != 0 ? "w\(windowID)" : "a\(app.processIdentifier)-\(title)" }
    var icon: NSImage { app.icon ?? NSImage() }
    /// Every window, the most recently used first.
    static func all(_ p: WindowPrefs, only: pid_t? = nil, here: Bool = false) -> [WinItem] {
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var rank: [CGWindowID: Int] = [:], shown: Set<CGWindowID> = [], owners: [pid_t] = []
        for (i, w) in list.enumerated() where w[kCGWindowLayer as String] as? Int == 0 {
            guard let n = w[kCGWindowNumber as String] as? CGWindowID, let o = w[kCGWindowOwnerPID as String] as? pid_t else { continue }
            rank[n] = i; if w[kCGWindowIsOnscreen as String] as? Bool == true { shown.insert(n); if !owners.contains(o) { owners.append(o) } }
        }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated && (only == nil || $0.processIdentifier == only) && !p.switchSkip.contains($0.bundleIdentifier ?? "") && (p.hidden || !$0.isHidden) }
        var out: [(WinItem, Int)] = []; let mouse = CGEvent(source: nil)?.location ?? .zero, screen = Layouts.screens().first { $0.full.contains(mouse) }?.full
        for a in apps {
            var ws = AX.windows(a.processIdentifier).map { ($0, $0.id, $0.minimized) }.filter { w in
                if w.2 { return p.minimized }; if p.thisSpace || here, !shown.contains(w.1), !a.isHidden { return false }; if !p.fullscreen, w.0.fullScreen { return false }
                if p.thisScreen, let s = screen, let f = w.0.frame, !s.intersects(f) { return false }; return true
            }
            if p.oneEach, only == nil { ws = Array(ws.sorted { (rank[$0.1] ?? 9999) < (rank[$1.1] ?? 9999) }.prefix(1)) }
            for w in ws { let r = (rank[w.1] ?? 9999) + (shown.contains(w.1) ? 0 : 10_000) + (w.2 ? 100_000 : 0) - (a.processIdentifier == front && shown.contains(w.1) ? 5000 : 0); out.append((WinItem(win: w.0, app: a, title: w.0.title, windowID: w.1, minimized: w.2), r)) }
        }
        return out.sorted { $0.1 < $1.1 }.map(\.0)
    }
}

// MARK: Switcher

final class Switcher: ObservableObject {
    static let shared = Switcher()
    /// Read by the listening thread to know that keys belong to the switcher.
    static var open = false
    @Published var items: [WinItem] = []
    @Published var index = 0
    @Published var query = ""
    @Published var searching = false
    private var panel: NSPanel?, holding: CGEventFlags = .maskAlternate, all: [WinItem] = [], shownAt = 0.0, mouseAt = CGPoint.zero, only: pid_t?, room = CGFloat(10_000)
    var cols: Int { SwitcherView.columns(items.count, Tools.shared.windows, room) }

    func step(_ n: Int, all everything: Bool, holding h: CGEventFlags? = nil) {
        if panel != nil || !items.isEmpty { move(n); return }
        let p = Tools.shared.windows; only = everything ? nil : NSWorkspace.shared.frontmostApplication?.processIdentifier; all = WinItem.all(p, only: only)
        guard !all.isEmpty else { Self.open = false; return }
        items = all; query = ""; searching = false; index = min(items.count - 1, n < 0 ? items.count - 1 : 1); Self.open = true
        let s = Tools.shared.shortcuts[everything ? "switch.windows" : "switch.app"]
        holding = h ?? s.map { Keyboard.flags($0.mods).subtracting(.maskShift) } ?? .maskAlternate
        // The keys may already be up by now.
        if CGEventSource.flagsState(.combinedSessionState).intersection(holding).isEmpty { choose(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + p.delay) { if Self.open { self.show() } }
    }
    private func show() {
        guard panel == nil else { return }; let p = Tools.shared.windows
        if p.previews { Thumbs.shared.load(items.map(\.windowID).filter { $0 != 0 }, width: p.preview) }
        let w = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.level = .popUpMenu; w.hasShadow = true; w.isReleasedWhenClosed = false; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]; w.appearance = NSAppearance(named: .darkAqua)
        room = Self.screen?.visibleFrame.width ?? room; w.contentView = NSHostingView(rootView: SwitcherView()); panel = w; mouseAt = NSEvent.mouseLocation; place(); w.orderFrontRegardless()
    }
    private static var screen: NSScreen? { NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main }
    private func place() {
        guard let w = panel, let s = Self.screen else { return }; room = s.visibleFrame.width
        let z = SwitcherView.size(items.count, Tools.shared.windows, s.visibleFrame.size); w.setFrame(NSRect(x: s.frame.midX - z.width / 2, y: s.frame.midY - z.height / 2, width: z.width, height: z.height), display: true)
    }
    func move(_ n: Int) { guard !items.isEmpty else { return }; index = ((index + n) % items.count + items.count) % items.count }
    /// Ignores the pointer until it really moves, so a window that opens under it isn't picked by accident.
    func hover(_ i: Int) { let m = NSEvent.mouseLocation; if Tools.shared.windows.hoverPicks, hypot(m.x - mouseAt.x, m.y - mouseAt.y) > 4 { index = i } }
    func flags(_ f: CGEventFlags) { guard Self.open, !searching, f.intersection(holding).isEmpty else { return }; choose() }
    func key(_ c: Int, _ f: CGEventFlags, _ t: String?) {
        guard Self.open else { return }; let now = items.indices.contains(index) ? items[index] : nil
        switch c {
        case kVK_Escape: if searching { searching = false; query = ""; filter() } else { close() }
        case kVK_Return, kVK_ANSI_KeypadEnter: choose()
        case kVK_Tab, kVK_ANSI_Grave: move(f.contains(.maskShift) ? -1 : 1)
        case kVK_LeftArrow: move(-1)
        case kVK_RightArrow: move(1)
        case kVK_UpArrow: if index - cols >= 0 { index -= cols }
        case kVK_DownArrow: index = min(items.count - 1, index + cols)
        case kVK_Delete where searching: query = String(query.dropLast()); filter()
        case kVK_ANSI_W where !searching: now?.win?.close(); drop(now)
        case kVK_ANSI_M where !searching: if let w = now?.win { w.minimized.toggle() }; again()
        case kVK_ANSI_H where !searching: if let a = now?.app { _ = a.isHidden ? a.unhide() : a.hide() }; again()
        case kVK_ANSI_Q where !searching: if let a = now?.app { a.terminate(); items.removeAll { $0.app == a }; all.removeAll { $0.app == a }; settle() }
        case kVK_ANSI_S where !searching, kVK_ANSI_Slash where !searching: searching = true
        default: if searching, let x = Self.plain(c, f) ?? t, let u = x.unicodeScalars.first, u.value >= 32 { query += x; filter() }
        }
    }
    /// The letter on the key, since Option would otherwise turn it into a symbol.
    private static func plain(_ c: Int, _ f: CGEventFlags) -> String? { let s = Shortcut(code: UInt32(c), mods: 0).text; return c == kVK_Space ? " " : s.count == 1 ? s.lowercased() : nil }
    private func filter() { items = query.isEmpty ? all : all.compactMap { i in max(Fuzzy.score(query, i.title) ?? -1, Fuzzy.score(query, i.app.localizedName ?? "") ?? -1) >= 0 ? i : nil }; index = 0; place() }
    private func drop(_ i: WinItem?) { items.removeAll { $0.id == i?.id }; all.removeAll { $0.id == i?.id }; settle() }
    private func settle() { if items.isEmpty { close() } else { index = min(index, items.count - 1); place() } }
    private func again() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { guard Self.open else { return }; let k = self.items.indices.contains(self.index) ? self.items[self.index].id : "", i = self.index; self.all = WinItem.all(Tools.shared.windows, only: self.only); if self.all.isEmpty { self.close(); return }; self.filter(); self.index = self.items.firstIndex { $0.id == k } ?? max(0, min(i, self.items.count - 1)) } }
    func choose() { let i = items.indices.contains(index) ? items[index] : nil; close(); if let i { if let w = i.win { w.focus() } else { i.app.activate() } } }
    func close() { Self.open = false; items = []; all = []; panel?.orderOut(nil); panel = nil; Thumbs.shared.clear() }
}
struct SwitcherView: View {
    @ObservedObject var s = Switcher.shared
    @ObservedObject var t = Thumbs.shared
    @ObservedObject var prefs = Prefs.shared
    static func cell(_ p: WindowPrefs) -> CGSize { let pics = p.previews && Thumbs.allowed; return pics ? CGSize(width: p.preview + 20, height: p.preview * 0.62 + 52) : CGSize(width: 118, height: 112) }
    static func columns(_ n: Int, _ p: WindowPrefs, _ width: CGFloat) -> Int { max(1, min(p.columns, n, Int((width - 60) / cell(p).width))) }
    static func size(_ n: Int, _ p: WindowPrefs, _ screen: CGSize) -> CGSize {
        let c = cell(p), cols = columns(n, p, screen.width), rows = max(1, Int(ceil(Double(max(1, n)) / Double(cols))))
        return CGSize(width: max(320, CGFloat(cols) * c.width + 32), height: min(screen.height - 60, CGFloat(rows) * c.height + 66))
    }
    var body: some View {
        let p = Tools.shared.windows, c = Self.cell(p), pics = p.previews && Thumbs.allowed
        VStack(spacing: 6) {
            ScrollViewReader { r in
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(c.width), spacing: 0), count: s.cols), spacing: 0) {
                        ForEach(Array(s.items.enumerated()), id: \.element.id) { i, w in cell(w, i == s.index, pics, p).frame(width: c.width, height: c.height).contentShape(Rectangle()).onTapGesture { s.index = i; s.choose() }.onHover { if $0 { s.hover(i) } }.id(w.id) }
                    }
                }.onChange(of: s.index) { _, i in if s.items.indices.contains(i) { r.scrollTo(s.items[i].id) } }
            }
            if s.searching { HStack(spacing: 6) { Image(systemName: "magnifyingglass"); Text(s.query.isEmpty ? "Type a name" : s.query).foregroundStyle(s.query.isEmpty ? Theme.dim : .white) }.font(.system(size: 13)) }
            else if p.hints { Text("S search   W close   M minimize   H hide   Q quit").font(.system(size: 10.5)).foregroundStyle(Theme.dim) }
        }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(.white).background { SkinFill(skin: prefs.launch.skin, corner: 22) }.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12)))
    }
    private func cell(_ w: WinItem, _ on: Bool, _ pics: Bool, _ p: WindowPrefs) -> some View {
        VStack(spacing: 6) {
            if pics {
                ZStack(alignment: .bottomTrailing) {
                    Group { if let i = t.images[w.windowID] { Image(nsImage: i).resizable().aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous)) } else { Image(nsImage: w.icon).resizable().frame(width: 56, height: 56) } }.frame(width: p.preview, height: p.preview * 0.62)
                    if t.images[w.windowID] != nil { Image(nsImage: w.icon).resizable().frame(width: 28, height: 28).offset(x: 3, y: 5) }
                }
            } else { Image(nsImage: w.icon).resizable().frame(width: 60, height: 60) }
            HStack(spacing: 4) { if w.minimized { Image(systemName: "minus.circle").font(.system(size: 9)) }; Text(w.title.isEmpty ? w.app.localizedName ?? "" : w.title).lineLimit(1).truncationMode(.middle) }.font(.system(size: 11.5, weight: on ? .semibold : .regular))
        }.padding(8).background(on ? Theme.accent.opacity(0.28) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Theme.accent : .clear, lineWidth: 1.5)).opacity(w.minimized && !on ? 0.65 : 1)
            .accessibilityElement(children: .combine).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Shows an app's windows while the pointer rests on its Dock icon.
final class DockPeek: ObservableObject {
    static let shared = DockPeek()
    @Published var items: [WinItem] = []
    @Published var name = ""
    private var monitor: Any?, panel: NSPanel?, bundle: String?, icon = CGRect.zero, open: DispatchWorkItem?, shut: DispatchWorkItem?, asked = 0.0
    func start() { guard monitor == nil else { return }; monitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown]) { [weak self] e in e.type == .leftMouseDown ? self?.hide() : self?.moved() } }
    func stop() { if let m = monitor { NSEvent.removeMonitor(m) }; monitor = nil; hide() }
    private func moved() {
        guard let p = CGEvent(source: nil)?.location else { return }
        let inPanel = panel.map { AX.flip($0.frame).insetBy(dx: -12, dy: -26).contains(p) } ?? false
        if inPanel || (panel != nil && icon.contains(p)) { shut?.cancel(); shut = nil; if !(DockIcon.near(p) && !icon.contains(p)) { return } }
        guard DockIcon.near(p) else { open?.cancel(); open = nil; leave(); return }
        let now = CACurrentMediaTime(); guard now - asked > 0.06 else { return }; asked = now
        guard let d = DockIcon.at(p) else { open?.cancel(); open = nil; if !inPanel { leave() }; return }
        if d.bundle == bundle { return }
        open?.cancel(); let w = DispatchWorkItem { [weak self] in self?.show(d) }; open = w
        DispatchQueue.main.asyncAfter(deadline: .now() + (panel == nil ? Tools.shared.windows.dockDelay : 0.08), execute: w)
    }
    private func leave() { guard panel != nil, shut == nil else { return }; let w = DispatchWorkItem { [weak self] in self?.hide() }; shut = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: w) }
    private func show(_ d: DockIcon) {
        let p = Tools.shared.windows; guard !p.dockSkip.contains(d.bundle), let a = NSRunningApplication.runningApplications(withBundleIdentifier: d.bundle).first else { hide(); return }
        var q = p; q.oneEach = false; q.thisSpace = false; q.switchSkip = []
        let l = WinItem.all(q, only: a.processIdentifier, here: p.dockThisSpace).sorted { $0.windowID < $1.windowID }; guard !l.isEmpty else { hide(); return }
        items = l; name = a.localizedName ?? d.name; bundle = d.bundle; icon = d.frame; shut?.cancel(); shut = nil; Thumbs.shared.load(l.map(\.windowID), width: p.dockSize)
        let w = panel ?? { let w = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); w.isOpaque = false; w.backgroundColor = .clear; w.level = .popUpMenu; w.hasShadow = true; w.isReleasedWhenClosed = false; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]; w.appearance = NSAppearance(named: .darkAqua); w.contentView = NSHostingView(rootView: DockPeekView()); return w }()
        panel = w; place(); w.orderFrontRegardless()
    }
    private func place() {
        guard let w = panel, let s = NSScreen.screens.first(where: { AX.flip($0.frame).insetBy(dx: -40, dy: -40).contains(CGPoint(x: icon.midX, y: icon.midY)) }) ?? NSScreen.main else { return }
        let f = AX.flip(s.frame), n = min(items.count, max(1, Int((f.width - 60) / (Tools.shared.windows.dockSize + 20)))), z = CGSize(width: CGFloat(n) * (Tools.shared.windows.dockSize + 20) + 20, height: Tools.shared.windows.dockSize * 0.62 + 78)
        var r = CGRect(x: icon.midX - z.width / 2, y: icon.minY - z.height - 10, width: z.width, height: z.height)
        if icon.maxX < f.minX + 160, icon.maxY < f.maxY - 30 { r.origin = CGPoint(x: icon.maxX + 10, y: icon.midY - z.height / 2) } else if icon.minX > f.maxX - 160, icon.maxY < f.maxY - 30 { r.origin = CGPoint(x: icon.minX - z.width - 10, y: icon.midY - z.height / 2) }
        r.origin.x = min(max(f.minX + 8, r.minX), f.maxX - z.width - 8); r.origin.y = min(max(f.minY + 30, r.minY), f.maxY - z.height - 8); w.setFrame(AX.flip(r), display: true)
    }
    func hide() { open?.cancel(); open = nil; shut?.cancel(); shut = nil; guard panel != nil else { return }; panel?.orderOut(nil); panel = nil; bundle = nil; items = []; if !Switcher.open { Thumbs.shared.clear() } }
    func pick(_ i: WinItem) { hide(); i.win?.focus() }
    func close(_ i: WinItem) { i.win?.close(); items.removeAll { $0.id == i.id }; if items.isEmpty { if Tools.shared.windows.dockQuit { i.app.terminate() }; hide() } else { place() } }
}
struct DockPeekView: View {
    @ObservedObject var d = DockPeek.shared
    @ObservedObject var t = Thumbs.shared
    @ObservedObject var prefs = Prefs.shared
    @State private var over: String?
    var body: some View {
        let s = Tools.shared.windows.dockSize
        VStack(alignment: .leading, spacing: 6) {
            Text(d.name).font(.system(size: 12, weight: .semibold)).padding(.leading, 8)
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 0) { ForEach(d.items) { w in
                VStack(spacing: 5) {
                    Group { if let i = t.images[w.windowID] { Image(nsImage: i).resizable().aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous)) } else { Image(nsImage: w.icon).resizable().frame(width: 48, height: 48) } }.frame(width: s, height: s * 0.62)
                    Text(w.title.isEmpty ? d.name : w.title).font(.system(size: 11)).lineLimit(1).truncationMode(.middle).frame(width: s)
                }.padding(6).background(over == w.id ? Theme.faint : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).padding(4).contentShape(Rectangle()).onTapGesture { d.pick(w) }
                    .overlay(alignment: .topLeading) { if over == w.id { Button { d.close(w) } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 17)).symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.7)) }.buttonStyle(.plain).padding(8).accessibilityLabel("Close window") } }
                    .onHover { over = $0 ? w.id : over == w.id ? nil : over }
                    .contextMenu { ForEach([Snap.left, .right, .maximize, .center, .nextDisplay]) { x in Button(x.title) { d.pick(w); if let a = w.win { Layouts.shared.apply(x, to: a, repeats: false) } } }; Divider(); Button(w.minimized ? "Restore" : "Minimize") { w.win?.minimized.toggle(); d.hide() }; Button("Quit \(d.name)") { w.app.terminate(); d.hide() } }
            } } }
        }.padding(.horizontal, 10).padding(.vertical, 10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).foregroundStyle(.white).background { SkinFill(skin: prefs.launch.skin, corner: 18) }.clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.12)))
    }
}

// MARK: Quit on close and Space order

/// Quits an app when the red button closes its last window. Command-W, hiding, minimizing, changing desktops and windows an app closes by itself never count.
final class QuitOnClose {
    static let shared = QuitOnClose()
    private struct Press { let win: AXWin, id: CGWindowID, button: CGRect, app: NSRunningApplication; var at = 0.0, gone = 0 }
    /// What to do about a window whose red button was clicked.
    enum Step { case wait, forget, quit }
    private var monitor: Any?, down: Press?, closing: [pid_t: Press] = [:], timer: Timer?
    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] e in
            guard let self, AXIsProcessTrusted() else { return }; let p = CGEvent(source: nil)?.location ?? .zero
            if e.type == .leftMouseDown { self.pressed(p) } else { self.released(p) }
        }
    }
    func pressed(_ p: CGPoint) { down = press(p) }
    /// Letting go somewhere else cancels the click, as it does for any button.
    func released(_ p: CGPoint) {
        guard var d = down else { return }; down = nil; guard d.button.insetBy(dx: -3, dy: -3).contains(p) else { return }
        d.at = CACurrentMediaTime(); closing[d.win.pid] = d; watch()
    }
    /// Whether an app is about to be quit or watched for it.
    func watching(_ q: pid_t) -> Bool { closing[q] != nil }
    func stop() { if let m = monitor { NSEvent.removeMonitor(m) }; monitor = nil; timer?.invalidate(); timer = nil; down = nil; closing = [:] }
    /// The window whose red button is at a point, if its app may be quit.
    private func press(_ p: CGPoint) -> Press? {
        let o = Tools.shared.windows
        guard let e = AX.at(p), AX.string(e, kAXSubroleAttribute) == kAXCloseButtonSubrole, let f = AXWin(e)?.frame, let w = AX.element(e, kAXWindowAttribute).flatMap(AXWin.init), w.id != 0, w.pid != getpid(),
              let a = NSRunningApplication(processIdentifier: w.pid), a.activationPolicy == .regular, let b = a.bundleIdentifier, !o.quitSkip.contains(b), o.quitOnly.isEmpty || o.quitOnly.contains(b) else { return nil }
        return Press(win: w, id: w.id, button: f, app: a)
    }
    private func watch() { guard timer == nil else { return }; timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in self?.check() } }
    private func check() {
        for (q, c) in closing {
            var c = c; let e = AXUIElementCreateApplication(q); AXUIElementSetMessagingTimeout(e, 0.3); var v: CFTypeRef?, wins: [AXUIElement]?
            if AXUIElementCopyAttributeValue(e, kAXWindowsAttribute as CFString, &v) == .success { wins = v as? [AXUIElement] }
            let there = wins?.contains { onset_window_id($0) == c.id } ?? true, others = (wins?.contains { onset_window_id($0) != c.id } ?? false) || Self.elsewhere(q, but: c.id)
            let asking = wins?.contains { AX.bool($0, kAXModalAttribute) || AX.elements($0, kAXChildrenAttribute).contains { AX.string($0, kAXRoleAttribute) == kAXSheetRole } } ?? false
            c.gone = there ? 0 : c.gone + 1; closing[q] = c
            switch c.app.isTerminated ? .forget : Self.next(there: there, others: others, asking: asking, gone: c.gone, after: CACurrentMediaTime() - c.at) { case .wait: break; case .forget: closing[q] = nil; case .quit: closing[q] = nil; c.app.terminate() }
        }
        if closing.isEmpty { timer?.invalidate(); timer = nil }
    }
    /// A window that stays open was kept, unless the app is still asking whether to save.
    static func next(there: Bool, others: Bool, asking: Bool, gone: Int, after: Double) -> Step {
        if after > 300 { return .forget }; if asking { return .wait }
        if there { return after < 2 ? .wait : .forget }; if others { return .forget }; return gone >= 2 ? .quit : .wait
    }
    /// Whether an app has a window on another desktop, which Accessibility may leave out.
    private static func elsewhere(_ q: pid_t, but id: CGWindowID) -> Bool {
        let l = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return l.contains { w in
            guard w[kCGWindowOwnerPID as String] as? pid_t == q, w[kCGWindowLayer as String] as? Int == 0, w[kCGWindowIsOnscreen as String] as? Bool != true, let n = w[kCGWindowNumber as String] as? CGWindowID, n != id,
                  let d = w[kCGWindowBounds as String] as? [String: Any], let b = CGRect(dictionaryRepresentation: d as CFDictionary), b.width >= 100, b.height >= 100 else { return false }
            return onset_windows_open([NSNumber(value: n)] as CFArray)
        }
    }
}
enum SpaceOrder {
    static func set(_ on: Bool) {
        let d = UserDefaults.standard, dock = "com.apple.dock" as CFString, k = "mru-spaces" as CFString, now = CFPreferencesCopyAppValue(k, dock) as? Bool ?? true
        if on { guard now else { return }; d.set(true, forKey: "t.spacesBefore") } else { guard d.bool(forKey: "t.spacesBefore") else { return }; d.removeObject(forKey: "t.spacesBefore"); guard !now else { return } }
        CFPreferencesSetAppValue(k, !on as CFBoolean, dock); CFPreferencesAppSynchronize(dock)
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.terminate()
    }
}
