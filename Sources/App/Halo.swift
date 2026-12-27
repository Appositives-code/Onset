import AppKit

/// The shadow of a see-through window, drawn once.
/// macOS works the shadow of such a window out from what is on it, and does that again for every picture of a moving wallpaper behind the glass. That alone kept the graphics chip at 50%. This one is a finished picture on a window of its own, hollow in the middle, that hangs on the other and moves with it.
final class Halo: NSObject {
    private static var all: [ObjectIdentifier: Halo] = [:]
    static let room: CGFloat = 56, drop: CGFloat = 14
    private weak var owner: NSWindow?
    private let win: NSWindow, layer = CALayer(), key: ObjectIdentifier
    /// Gives a window its shadow, or macOS's own back when `glass` is off.
    static func give(_ w: NSWindow, corner: CGFloat, glass: Bool = true) {
        let k = ObjectIdentifier(w); w.hasShadow = !glass; guard glass else { all[k]?.end(); return }
        if all[k]?.owner !== w { all[k]?.end(); all[k] = Halo(w, corner) }; all[k]?.follow()
    }
    static func of(_ w: NSWindow) -> NSWindow? { all[ObjectIdentifier(w)]?.win }
    private init(_ w: NSWindow, _ corner: CGFloat) {
        owner = w; key = ObjectIdentifier(w); win = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false); super.init()
        win.isReleasedWhenClosed = false; win.isOpaque = false; win.backgroundColor = .clear; win.hasShadow = false; win.ignoresMouseEvents = true; win.animationBehavior = .none; win.isExcludedFromWindowsMenu = true
        // One small picture stretched in the middle, so a window of any size needs no new one.
        let side = Self.room * 2 + corner * 2 + 40, z: CGFloat = 2; if let i = Self.picture(corner, side, z) { layer.contents = i; layer.contentsScale = z; let e = (Self.room + corner + 19) / side; layer.contentsCenter = CGRect(x: e, y: e, width: 1 - e * 2, height: 1 - e * 2) }
        let v = NSView(); v.layer = layer; v.wantsLayer = true; win.contentView = v
        for n in [NSWindow.didResizeNotification, NSWindow.didChangeOcclusionStateNotification, NSWindow.didExitFullScreenNotification, NSWindow.willEnterFullScreenNotification, NSWindow.didDeminiaturizeNotification] { NotificationCenter.default.addObserver(self, selector: #selector(changed(_:)), name: n, object: w) }
        NotificationCenter.default.addObserver(self, selector: #selector(closing), name: NSWindow.willCloseNotification, object: w)
    }
    private static func picture(_ corner: CGFloat, _ side: CGFloat, _ z: CGFloat) -> CGImage? {
        guard let c = CGContext(data: nil, width: Int(side * z), height: Int(side * z), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }; c.scaleBy(x: z, y: z)
        let all = CGRect(x: 0, y: 0, width: side, height: side), p = CGPath(roundedRect: all.insetBy(dx: room, dy: room), cornerWidth: corner, cornerHeight: corner, transform: nil)
        c.addRect(all); c.addPath(p); c.clip(using: .evenOdd); c.setShadow(offset: CGSize(width: 0, height: -drop * z), blur: 34 * z, color: CGColor(gray: 0, alpha: 0.5)); c.addPath(p); c.setFillColor(gray: 0, alpha: 1); c.fillPath()
        return c.makeImage()
    }
    private func follow() {
        guard let w = owner else { end(); return }
        guard w.isVisible, !w.styleMask.contains(.fullScreen), !w.isMiniaturized else { if win.parent != nil { w.removeChildWindow(win) }; win.orderOut(nil); return }
        let f = w.frame.insetBy(dx: -Self.room, dy: -Self.room); if win.frame != f { win.setFrame(f, display: true) }
        if win.parent == nil { win.level = w.level; win.collectionBehavior = w.collectionBehavior.intersection([.canJoinAllSpaces, .moveToActiveSpace]).union([.ignoresCycle, .fullScreenAuxiliary]); w.addChildWindow(win, ordered: .below); let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 0; a.toValue = 1; a.duration = 0.16; layer.add(a, forKey: "in") }
    }
    @objc private func changed(_ n: Notification) { if n.name == NSWindow.willEnterFullScreenNotification { owner?.removeChildWindow(win); win.orderOut(nil) } else { follow() } }
    @objc private func closing() { owner?.removeChildWindow(win); win.orderOut(nil); if !(owner?.delegate is MainWindow) { end() } }
    private func end() { NotificationCenter.default.removeObserver(self); win.parent?.removeChildWindow(win); win.orderOut(nil); if Self.all[key] === self { Self.all[key] = nil } }
}
