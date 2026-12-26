import AppKit
import SwiftUI

struct FallPrefs: Codable, Equatable { var kind = Fall.none, amount = 0.5, wind = 0.15, front = false }

/// Snow, rain and the rest, over the wallpaper of every display. It lets every click through and rests while nobody can see it.
final class Skyfall {
    static let shared = Skyfall()
    private var sheets: [NSWindow] = [], away: Set<String> = [], soon: DispatchWorkItem?, watching = false
    var on: Bool { !sheets.isEmpty }
    func start() {
        guard !KeyTap.quiet, !watching else { return }; watching = true
        let w = NSWorkspace.shared.notificationCenter, d = DistributedNotificationCenter.default(), c = NotificationCenter.default
        func rest(_ center: NotificationCenter, _ why: String, _ off: Notification.Name, _ on: Notification.Name) {
            center.addObserver(forName: off, object: nil, queue: .main) { [weak self] _ in self?.away.insert(why); self?.refresh() }
            center.addObserver(forName: on, object: nil, queue: .main) { [weak self] _ in self?.away.remove(why); self?.refresh() }
        }
        rest(w, "sleep", NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification)
        rest(w, "user", NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification)
        rest(d, "lock", .init("com.apple.screenIsLocked"), .init("com.apple.screenIsUnlocked"))
        c.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.later() }
        c.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in self?.refresh() }
        refresh()
    }
    /// A slider changes many times a second, and one new sky at the end is enough.
    func later() { soon?.cancel(); let w = DispatchWorkItem { [weak self] in self?.refresh() }; soon = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: w) }
    func refresh() {
        let f = Tools.shared.fall; clear(); guard watching, f.kind != .none, away.isEmpty, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
        sheets = NSScreen.screens.map { Self.sheet($0.frame, f) }; sheets.forEach { $0.orderFrontRegardless() }
    }
    func clear() { sheets.forEach { $0.orderOut(nil); $0.contentView = nil }; sheets = [] }
    static func sheet(_ r: NSRect, _ f: FallPrefs) -> NSWindow {
        let w = NSWindow(contentRect: r, styleMask: .borderless, backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.ignoresMouseEvents = true; w.animationBehavior = .none
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        // Over the wallpaper and under the icons, or over every window and under the menu bar.
        w.level = f.front ? NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue - 1) : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        w.contentView = FallView(frame: NSRect(origin: .zero, size: r.size), f); return w
    }
}
final class FallView: NSView {
    private var shown: (FallPrefs, CGSize)?
    var f: FallPrefs { didSet { fill() } }
    init(frame r: NSRect, _ f: FallPrefs) { self.f = f; super.init(frame: r); layer = CALayer(); wantsLayer = true; fill() }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ p: NSPoint) -> NSView? { nil }
    override func layout() { super.layout(); fill() }
    private func fill() { guard shown?.0 != f || shown?.1 != bounds.size else { return }; shown = (f, bounds.size); layer?.sublayers?.forEach { $0.removeFromSuperlayer() }; if let l = f.kind.layer(bounds.size, amount: f.amount, wind: f.wind) { layer?.addSublayer(l) } }
}
/// The same sky, small, for the settings.
struct FallStage: NSViewRepresentable {
    let f: FallPrefs
    func makeNSView(context: Context) -> FallView { FallView(frame: .zero, f) }
    func updateNSView(_ v: FallView, context: Context) { if v.f != f { v.f = f } }
}
struct FallPanel: View {
    @ObservedObject var t = Tools.shared
    var body: some View {
        ZStack(alignment: .bottomLeading) { PeakPhoto(); FallStage(f: t.fall); Text(t.fall.kind == .none ? "A quiet desktop" : t.fall.kind.title).font(.system(size: 17, weight: .bold)).foregroundStyle(.white).shadow(color: .black.opacity(0.4), radius: 5, y: 1).padding(18) }
            .frame(height: 210).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous)).overlay { Rim(corner: 26) }.accessibilityElement(children: .combine)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) { ForEach(Fall.allCases) { k in GlassTile(symbol: k.symbol, title: k.title, note: t.fall.kind == k ? "On" : "", on: t.fall.kind == k) { t.fall.kind = k } } }
        if t.fall.kind != .none {
            Panel {
                slide("Amount", $t.fall.amount, 0...1, "\(Int(t.fall.amount * 100))%")
                slide("Wind", $t.fall.wind, -1...1, abs(t.fall.wind) < 0.05 ? "Still" : t.fall.wind < 0 ? "Left" : "Right")
                Toggle(isOn: $t.fall.front) { label("In front of windows", "Off, it stays on the wallpaper, behind your windows and icons") }
                Text("Rests in Low Power Mode, while the Mac is locked and while the display sleeps.").font(.system(size: 11.5)).foregroundStyle(.secondary)
            }.toggleStyle(Trailing())
        }
    }
}
