import AppKit
// Draws Onset's icon: first light on a dark horizon.
let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    let g = NSGraphicsContext.current!.cgContext, k = CGFloat(px) / 1024
    g.scaleBy(x: k, y: k)
    func c(_ hex: Int, _ a: CGFloat = 1) -> NSColor { NSColor(deviceRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a) }
    // The drawing uses a 100-unit tile, measured from its top left corner like the SVG.
    g.translateBy(x: 100, y: 924); g.scaleBy(x: 8.24, y: -8.24)
    let tile = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 100, height: 100), xRadius: 23, yRadius: 23)
    g.saveGState(); tile.addClip()
    func fall(_ a: NSColor, _ b: NSColor, _ y0: CGFloat, _ y1: CGFloat) { g.drawLinearGradient(CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [a.cgColor, b.cgColor] as CFArray, locations: [0, 1])!, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
    func circle(_ y: CGFloat, _ r: CGFloat) -> CGRect { CGRect(x: 50 - r, y: y - r, width: r * 2, height: r * 2) }
    fall(c(0x141a26), c(0x05070b), 0, 100)
    g.saveGState(); g.translateBy(x: 50, y: 55); g.scaleBy(x: 1, y: 26 / 60)
    g.drawRadialGradient(CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [c(0x3f8cff, 0.75).cgColor, c(0x3f8cff, 0).cgColor] as CFArray, locations: [0, 1])!, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 60, options: [])
    g.restoreGState()
    g.saveGState(); g.addEllipse(in: circle(118, 64)); g.clip(); fall(c(0xffffff), c(0x5aa9ff), 54, 72); g.restoreGState()
    g.setFillColor(c(0x04060a).cgColor); g.fillEllipse(in: circle(121.5, 65))
    g.restoreGState()
    let edge = NSBezierPath(roundedRect: NSRect(x: 0.4, y: 0.4, width: 99.2, height: 99.2), xRadius: 22.6, yRadius: 22.6)
    edge.lineWidth = 0.8; c(0xffffff, 0.14).setStroke(); edge.stroke()
    NSGraphicsContext.restoreGraphicsState(); return r.representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] { try! draw(s).write(to: URL(fileURLWithPath: "\(out)/icon_\(s)x\(s).png")); try! draw(s * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(s)x\(s)@2x.png")) }
