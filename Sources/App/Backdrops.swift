import AppKit
import ApplicationServices
import SwiftUI

/// Places a colored or glass layer just behind the menu bar and, if asked, behind the Dock.
/// Apple's own bars stay untouched on top; nothing in macOS is modified.
final class Backdrops {
    static let shared = Backdrops()
    private var bars: [NSWindow] = [], dock: NSWindow?, timer: Timer?, started = false
    /// The colors that suit the wallpaper, worked out once for each picture.
    private var tones: (RGB, RGB)?
    func suit(_ t: (RGB, RGB)) { if let o = tones, o == t { return }; tones = t; if Prefs.shared.bar.suits { refresh() } }
    /// What is really drawn: the design, in the colors of the wallpaper when it follows it.
    var look: BarLook { Self.fitted(Prefs.shared.bar, tones) }
    static func fitted(_ b: BarLook, _ t: (RGB, RGB)?) -> BarLook {
        guard b.auto, let t else { return b }; var n = b; n.skin = Skin(.gradient, t.0, t.0.mixed(with: .black, 0.12)); n.dockSkin = Skin(.gradient, t.1.mixed(with: .white, 0.1), t.1.mixed(with: .black, 0.18)); return n
    }
    var windows: [NSWindow] { bars + [dock].compactMap { $0 } }

    func start() {
        started = true
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.refresh() }
        refresh()
    }
    func refresh() {
        guard started else { return }
        bars.forEach { $0.orderOut(nil) }; bars = []
        if Prefs.shared.bar.suits, tones == nil { WallWords.shared.picture() }; let b = look
        if b.on { bars = NSScreen.screens.compactMap { s in
            guard let f = Self.barFrame(s.frame, visible: s.visibleFrame, safeTop: s.safeAreaInsets.top, extra: b.extra) else { return nil }
            return layer(f, level: NSWindow.Level.mainMenu.rawValue - 1, BarLayer(look: b), opacity: b.opacity)
        } }
        timer?.invalidate(); timer = nil
        if b.dockOn { placeDock(); timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.placeDock() }; timer?.tolerance = 0.5 }
        else { dock?.orderOut(nil); dock = nil }
    }
    /// The menu bar's area, or nil when that screen has none.
    static func barFrame(_ f: NSRect, visible: NSRect, safeTop: CGFloat, extra: Double) -> NSRect? {
        let h = max(safeTop, f.maxY - visible.maxY)
        guard h > 10, h < 80 else { return nil }
        return NSRect(x: f.minX, y: f.maxY - h - CGFloat(max(0, extra)), width: f.width, height: h + CGFloat(max(0, extra)))
    }
    private func layer<V: View>(_ f: NSRect, level: Int, _ v: V, opacity: Double) -> NSWindow {
        let w = NSWindow(contentRect: f, styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.ignoresMouseEvents = true
        w.level = NSWindow.Level(rawValue: level); w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        w.alphaValue = CGFloat(min(1, max(0.1, opacity))); w.contentView = NSHostingView(rootView: v); w.setFrame(f, display: true); w.orderFrontRegardless()
        return w
    }
    private func placeDock() {
        let b = look
        guard let r = Self.dockRect(), let s = NSScreen.screens.first(where: { $0.frame.intersects(r) }), s.frame.intersection(r).height > 20, s.frame.intersection(r).width > 20 else { dock?.orderOut(nil); dock = nil; return }
        let f = r.insetBy(dx: -CGFloat(b.dockPad), dy: -CGFloat(b.dockPad)).integral
        if let d = dock, d.frame == f, (d.contentView as? NSHostingView<DockLayer>)?.rootView.look == b { return }
        dock?.orderOut(nil); dock = layer(f, level: Int(CGWindowLevelForKey(.dockWindow)) - 1, DockLayer(look: b), opacity: b.dockOpacity)
    }
    /// Where the Dock is, read through Accessibility. Nil without that permission.
    static func dockRect() -> NSRect? {
        guard AXIsProcessTrusted(), let d = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
        let app = AXUIElementCreateApplication(d.processIdentifier); AXUIElementSetMessagingTimeout(app, 0.3)
        func attr(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
        guard let list = (attr(app, kAXChildrenAttribute) as? [AXUIElement])?.first, let p = attr(list, kAXPositionAttribute), let z = attr(list, kAXSizeAttribute) else { return nil }
        var at = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &at), AXValueGetValue(z as! AXValue, .cgSize, &size), let main = NSScreen.screens.first else { return nil }
        return NSRect(x: at.x, y: main.frame.maxY - at.y - size.height, width: size.width, height: size.height)
    }
}
struct BarLayer: View {
    let look: BarLook
    private var shape: UnevenRoundedRectangle {
        switch look.shape {
        case .full: return UnevenRoundedRectangle()
        case .rounded: return UnevenRoundedRectangle(bottomLeadingRadius: 12, bottomTrailingRadius: 12, style: .continuous)
        case .floating: return UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 10, bottomTrailingRadius: 10, topTrailingRadius: 10, style: .continuous)
        }
    }
    var body: some View {
        SkinFill(skin: look.skin).clipShape(shape).overlay { if look.border { shape.strokeBorder(.white.opacity(0.22), lineWidth: 1) } }
            .shadow(color: .black.opacity(look.shadow ? 0.35 : 0), radius: 5, y: 2)
            .padding(.horizontal, look.shape == .floating ? 6 : 0).padding(.top, look.shape == .floating ? 2 : 0).padding(.bottom, look.shape == .floating ? 1 : 0)
            .ignoresSafeArea()
    }
}
struct DockLayer: View {
    let look: BarLook
    var body: some View {
        let s = RoundedRectangle(cornerRadius: look.dockCorner, style: .continuous)
        SkinFill(skin: look.dockSkin, corner: look.dockCorner).clipShape(s).overlay(s.strokeBorder(.white.opacity(0.16), lineWidth: 1)).ignoresSafeArea()
    }
}

/// The Dock and menu bar settings macOS already has, including sizes past what its own sliders make easy to reach.
final class DockTools: ObservableObject {
    static let shared = DockTools()
    @Published var size = 48.0
    @Published var magnify = false
    @Published var magnifiedSize = 80.0
    @Published var autohide = false
    @Published var edge = "bottom"
    @Published var recents = true
    @Published var menuHide = false
    @Published var spacing = 16.0
    @Published var busy = false
    static let sizes = 16.0...128.0
    private static let dock = "com.apple.dock" as CFString
    func load() {
        func v(_ k: String) -> Any? { CFPreferencesCopyAppValue(k as CFString, Self.dock) }
        size = (v("tilesize") as? NSNumber)?.doubleValue ?? 48; magnify = (v("magnification") as? NSNumber)?.boolValue ?? false
        magnifiedSize = (v("largesize") as? NSNumber)?.doubleValue ?? 80; autohide = (v("autohide") as? NSNumber)?.boolValue ?? false
        edge = v("orientation") as? String ?? "bottom"; recents = (v("show-recents") as? NSNumber)?.boolValue ?? true
        menuHide = (CFPreferencesCopyValue("_HIHideMenuBar" as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? NSNumber)?.boolValue ?? false
        spacing = (CFPreferencesCopyValue("NSStatusItemSpacing" as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) as? NSNumber)?.doubleValue ?? 16
    }
    /// The Dock reads its settings only when it starts, so macOS restarts it. Open windows are not affected.
    func applyDock() {
        busy = true
        let clamp = { (x: Double) in min(Self.sizes.upperBound, max(Self.sizes.lowerBound, x)) }
        for (k, v) in [("tilesize", clamp(size) as CFTypeRef), ("magnification", magnify as CFTypeRef), ("largesize", clamp(magnifiedSize) as CFTypeRef), ("autohide", autohide as CFTypeRef), ("orientation", edge as CFTypeRef), ("show-recents", recents as CFTypeRef)] { CFPreferencesSetAppValue(k as CFString, v, Self.dock) }
        CFPreferencesAppSynchronize(Self.dock)
        DispatchQueue.global().async { run("/usr/bin/killall", ["Dock"]); DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.busy = false; self.load() } }
    }
    func applyMenuBar() {
        CFPreferencesSetValue("_HIHideMenuBar" as CFString, menuHide as CFTypeRef, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        DistributedNotificationCenter.default().postNotificationName(.init("AppleInterfaceMenuBarHidingChangedNotification"), object: nil, userInfo: nil, deliverImmediately: true)
        // 16 is what macOS uses, so removing the value restores the standard spacing.
        let s: CFTypeRef? = abs(spacing - 16) < 0.5 ? nil : Int(spacing) as CFTypeRef
        for k in ["NSStatusItemSpacing", "NSStatusItemSelectionPadding"] { CFPreferencesSetValue(k as CFString, s, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) }
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
    }
}
