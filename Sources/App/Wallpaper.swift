import AppKit
import CryptoKit

/// The wallpaper you really see, whoever put it there. Nothing in Onset's window shows any other picture.
enum Wallpaper {
    /// Reading the layer macOS draws the wallpaper on needs no permission, and works for pictures in folders Onset may not open.
    private static func layer(_ frame: CGRect) -> CGWindowID? {
        let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [], icons = Int(CGWindowLevelForKey(.desktopIconWindow))
        return l.first { w in
            guard w[kCGWindowOwnerName as String] as? String == "Dock", let n = w[kCGWindowLayer as String] as? Int, n < icons, let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b) else { return false }
            return abs(r.width - frame.width) < 2 && abs(r.height - frame.height) < 2 && abs(r.minX - frame.minX) < 2
        }?[kCGWindowNumber as String] as? CGWindowID
    }
    struct Place { let frame: CGRect, live: URL?, file: URL? }
    /// Has to be asked on the main thread. Reading the picture afterwards doesn't.
    static func place(_ s: NSScreen? = NSScreen.main) -> Place? {
        guard let s else { return nil }; let id = Tools.shared.wall.id
        return Place(frame: s.frame, live: LiveWall.has(id) ? LiveWall.still(id) : nil, file: WallWords.still())
    }
    /// Tells, without reading any picture, whether this can still be the same one. Pictures that change by themselves are read again after ten minutes.
    static func mark(_ p: Place) -> String { p.live.map { $0.path } ?? "\(layer(p.frame) ?? 0) \(p.file?.path ?? "") \(Int(Date().timeIntervalSince1970 / 600))" }
    static func read(_ p: Place, most: Int) -> CGImage? {
        func open(_ u: URL) -> CGImage? { CGImageSourceCreateWithURL(u as CFURL, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: most, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true] as CFDictionary) } }
        if let u = p.live, let i = open(u) { return i }
        if let w = layer(p.frame), let i = CGWindowListCreateImage(.null, .optionIncludingWindow, w, [.boundsIgnoreFraming, .bestResolution]), i.width > 100 { return fit(i, most) }
        return p.file.flatMap(open)
    }
    private static func fit(_ i: CGImage, _ most: Int) -> CGImage? {
        let k = min(1, Double(most) / Double(max(i.width, i.height))); return cut(i, Int(Double(i.width) * k), Int(Double(i.height) * k))
    }
    /// Fills a picture of this size from the middle, as macOS fills a display.
    static func cut(_ i: CGImage, _ w: Int, _ h: Int, gray: Bool = false) -> CGImage? {
        guard w > 0, h > 0, let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: gray ? CGColorSpaceCreateDeviceGray() : CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: gray ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let z = max(Double(w) / Double(i.width), Double(h) / Double(i.height)), x = Double(i.width) * z, y = Double(i.height) * z; c.interpolationQuality = .high; c.draw(i, in: CGRect(x: (Double(w) - x) / 2, y: (Double(h) - y) / 2, width: x, height: y)); return c.makeImage()
    }
    /// A few gray points of a picture, to tell one wallpaper from another and to see how bright it is.
    static func points(_ i: CGImage) -> [UInt8] {
        var b = [UInt8](repeating: 0, count: 32 * 20); b.withUnsafeMutableBytes { p in let c = CGContext(data: p.baseAddress, width: 32, height: 20, bitsPerComponent: 8, bytesPerRow: 32, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue); c?.interpolationQuality = .medium; c?.draw(i, in: CGRect(x: 0, y: 0, width: 32, height: 20)) }; return b
    }
    static func name(_ i: CGImage) -> String { SHA256.hash(data: Data(points(i).map { $0 / 8 })).prefix(8).map { String(format: "%02x", $0) }.joined() }

    /// The color that suits the top and the bottom of a wallpaper: the strongest one there, calm enough to lie behind icons. The top keeps the brightness it has, because macOS chooses black or white menu words by that.
    static func tones(_ i: CGImage) -> (RGB, RGB)? {
        let w = 48, h = 30; var b = [UInt8](repeating: 0, count: w * h * 4)
        b.withUnsafeMutableBytes { p in let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue); c?.interpolationQuality = .medium; c?.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)) }
        func best(_ rows: Range<Int>) -> (RGB, Double) {
            var sum = [(Double, Double, Double, Double)](repeating: (0, 0, 0, 0), count: 13), light = 0.0, n = 0.0
            for y in rows { for x in 0..<w { let o = (y * w + x) * 4, r = Double(b[o]) / 255, g = Double(b[o + 1]) / 255, l = Double(b[o + 2]) / 255, top = max(r, g, l), low = min(r, g, l), c = top - low; light += 0.2126 * r + 0.7152 * g + 0.0722 * l; n += 1
                var hue = 0.0; if c > 0.001 { hue = top == r ? (g - l) / c : top == g ? 2 + (l - r) / c : 4 + (r - g) / c; if hue < 0 { hue += 6 } }
                // Grays share one place, and count less than real colors.
                let k = c < 0.07 ? 12 : min(11, Int(hue * 2)), v = c < 0.07 ? 0.03 : c * c + 0.02; sum[k].0 += r * v; sum[k].1 += g * v; sum[k].2 += l * v; sum[k].3 += v } }
            let m = sum.max { $0.3 < $1.3 }!; return (RGB(m.0 / max(m.3, 0.0001), m.1 / max(m.3, 0.0001), m.2 / max(m.3, 0.0001)), light / max(1, n))
        }
        /// The same color at another brightness.
        func at(_ c: RGB, _ want: Double) -> RGB { let l = max(0.001, c.luminance); return l > want ? c.mixed(with: .black, 1 - want / l) : c.mixed(with: .white, (want - l) / max(0.001, 1 - l)) }
        let t = best(0..<4), d = best(20..<h); return (at(t.0, t.1 > 0.55 ? max(0.66, min(0.85, t.1)) : min(0.2, max(0.06, t.1 * 0.7))), at(d.0, d.1 > 0.72 ? 0.7 : 0.2))
    }
}
