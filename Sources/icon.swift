import AppKit
// Draws Onset's icon: a sheltered bay seen from above, with a low sun.
let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    let k = CGFloat(px) / 1024; NSGraphicsContext.current!.cgContext.scaleBy(x: k, y: k)
    func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(deviceRed: r, green: g, blue: b, alpha: 1) }
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186); tile.addClip()
    NSGradient(colors: [c(0.98, 0.78, 0.55), c(0.93, 0.50, 0.36)])!.draw(in: NSRect(x: 100, y: 440, width: 824, height: 484), angle: -90)
    c(1, 0.95, 0.85).setFill(); NSBezierPath(ovalIn: NSRect(x: 412, y: 470, width: 200, height: 200)).fill()
    for (y, col) in [(CGFloat(540), c(0.31, 0.80, 0.72)), (420, c(0.13, 0.58, 0.58)), (300, c(0.06, 0.36, 0.42))] {
        let p = NSBezierPath(); p.move(to: NSPoint(x: 60, y: 60)); p.line(to: NSPoint(x: 60, y: y + 60))
        p.curve(to: NSPoint(x: 512, y: y), controlPoint1: NSPoint(x: 220, y: y + 90), controlPoint2: NSPoint(x: 340, y: y - 10)); p.curve(to: NSPoint(x: 964, y: y + 60), controlPoint1: NSPoint(x: 684, y: y + 10), controlPoint2: NSPoint(x: 804, y: y + 90))
        p.line(to: NSPoint(x: 964, y: 60)); p.close(); col.setFill(); p.fill()
    }
    for s in [CGFloat(1), -1] { // two headlands closing the bay
        let p = NSBezierPath(); func x(_ v: CGFloat) -> CGFloat { s > 0 ? v : 1024 - v }
        p.move(to: NSPoint(x: x(60), y: 760)); p.curve(to: NSPoint(x: x(330), y: 480), controlPoint1: NSPoint(x: x(230), y: 740), controlPoint2: NSPoint(x: x(340), y: 620)); p.curve(to: NSPoint(x: x(60), y: 330), controlPoint1: NSPoint(x: x(320), y: 390), controlPoint2: NSPoint(x: x(190), y: 350)); p.close()
        c(0.07, 0.13, 0.19).setFill(); p.fill()
    }
    NSGraphicsContext.restoreGraphicsState(); return r.representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] { try! draw(s).write(to: URL(fileURLWithPath: "\(out)/icon_\(s)x\(s).png")); try! draw(s * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(s)x\(s)@2x.png")) }
