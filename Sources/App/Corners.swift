import AppKit
import Combine

/// Rounds off square display corners by covering them with small black pieces.
/// A display with a notch already has round corners at the top, so only its bottom ones are covered.
final class Corners {
    static let shared = Corners()
    private var pieces: [NSPanel] = [], size: AnyCancellable?, screens: Any?
    func start() {
        guard size == nil else { return }
        size = Tools.shared.$energy.map(\.corner).removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] r in self?.draw(CGFloat(r)) }
        screens = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.draw(CGFloat(Tools.shared.energy.corner)) }
    }
    func stop() { size = nil; if let s = screens { NotificationCenter.default.removeObserver(s) }; screens = nil; clear() }
    private func clear() { pieces.forEach { $0.orderOut(nil); $0.close() }; pieces = [] }
    private func draw(_ wanted: CGFloat) {
        clear(); let r = min(40, max(4, wanted))
        for s in NSScreen.screens { for c in Self.corners(notch: s.safeAreaInsets.top > 0) {
            let f = s.frame, at = NSPoint(x: c.right ? f.maxX - r : f.minX, y: c.top ? f.maxY - r : f.minY)
            let w = NSPanel(contentRect: NSRect(origin: at, size: NSSize(width: r, height: r)), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.ignoresMouseEvents = true
            w.level = .screenSaver; w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            w.sharingType = .none // left out of screenshots, which have square corners
            let v = NSView(frame: NSRect(x: 0, y: 0, width: r, height: r)), shape = CAShapeLayer(); v.wantsLayer = true
            shape.path = Self.path(r, c); shape.fillColor = NSColor.black.cgColor; v.layer?.addSublayer(shape); w.contentView = v
            w.setFrame(NSRect(origin: at, size: NSSize(width: r, height: r)), display: true); w.orderFrontRegardless(); pieces.append(w)
        } }
    }
    struct Corner: Equatable { let right: Bool, top: Bool }
    static func corners(notch: Bool) -> [Corner] { [Corner(right: false, top: false), Corner(right: true, top: false)] + (notch ? [] : [Corner(right: false, top: true), Corner(right: true, top: true)]) }
    /// The square left over once a quarter circle is taken out of it.
    static func path(_ r: CGFloat, _ c: Corner) -> CGPath {
        let p = CGMutablePath(); p.move(to: .zero); p.addLine(to: CGPoint(x: r, y: 0)); p.addArc(center: CGPoint(x: r, y: r), radius: r, startAngle: -.pi / 2, endAngle: .pi, clockwise: true); p.closeSubpath()
        var t = CGAffineTransform(translationX: c.right ? r : 0, y: c.top ? r : 0).scaledBy(x: c.right ? -1 : 1, y: c.top ? -1 : 1)
        return p.copy(using: &t) ?? p
    }
}
