import AppKit
import AVFoundation
import SwiftUI
import Vision

/// Whoever or whatever stands out in a moving wallpaper stands in front of the clock, as on a phone.
/// macOS finds it once, on this Mac, when the wallpaper is chosen. After that the numbers are simply left out where it stands, so nothing more has to be drawn while the film plays.
enum Depth {
    static func file(_ id: String) -> URL { LiveWall.folder.appendingPathComponent(id + ".depth.png") }
    private static var busy = Set<String>()
    /// Looks at a wallpaper that hasn't been looked at yet. An empty file means that nothing stands out.
    static func ready(_ id: String) {
        guard Prefs.shared.lock.depth || Tools.shared.text.on && Tools.shared.text.depth, LiveWall.has(id), !FileManager.default.fileExists(atPath: file(id).path), busy.insert(id).inserted else { return }
        Task.detached(priority: .background) {
            let m = await find(LiveWall.film(id)), d = m.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) } ?? Data()
            await MainActor.run { busy.remove(id); if LiveWall.has(id) { try? d.write(to: file(id), options: .atomic); WallWords.shared.refresh() } }
        }
    }
    static func saved(_ id: String) -> CGImage? { guard let d = try? Data(contentsOf: file(id)), !d.isEmpty else { return nil }; return NSBitmapImageRep(data: d)?.cgImage }

    /// What stands out over the whole film: white where it always is, gray where it only is at times.
    static func find(_ u: URL, looks n: Int = 6) async -> CGImage? {
        let a = AVURLAsset(url: u); guard let long = try? await a.load(.duration).seconds, long > 0 else { return nil }
        let g = AVAssetImageGenerator(asset: a); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 960, height: 960); let near = CMTime(value: 1, timescale: 4); g.requestedTimeToleranceBefore = near; g.requestedTimeToleranceAfter = near
        var sum: [Float] = [], w = 0, h = 0
        for i in 0..<n {
            guard let c = try? await g.image(at: CMTime(seconds: long * (Double(i) + 0.5) / Double(n), preferredTimescale: 600)).image else { return nil }
            autoreleasepool {
                let q = VNGenerateForegroundInstanceMaskRequest(), v = VNImageRequestHandler(cgImage: c); guard (try? v.perform([q])) != nil, let o = q.results?.first, !o.allInstances.isEmpty, let m = try? o.generateScaledMaskForImage(forInstances: o.allInstances, from: v), CVPixelBufferGetPixelFormatType(m) == kCVPixelFormatType_OneComponent32Float else { return }
                CVPixelBufferLockBaseAddress(m, .readOnly); defer { CVPixelBufferUnlockBaseAddress(m, .readOnly) }; guard let b = CVPixelBufferGetBaseAddress(m) else { return }
                if sum.isEmpty { w = CVPixelBufferGetWidth(m); h = CVPixelBufferGetHeight(m); sum = Array(repeating: 0, count: w * h) }; guard CVPixelBufferGetWidth(m) == w, CVPixelBufferGetHeight(m) == h else { return }
                let row = CVPixelBufferGetBytesPerRow(m); for y in 0..<h { let l = (b + y * row).assumingMemoryBound(to: Float.self); for x in 0..<w { sum[y * w + x] += l[x] } }
            }
        }
        guard !sum.isEmpty else { return nil }; let px = sum.map { UInt8(min(255, max(0, $0 / Float(n) * 255))) }
        return CGDataProvider(data: Data(px) as CFData).flatMap { CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent) }
    }

    /// The same for one still picture.
    static func find(_ c: CGImage) -> CGImage? {
        let q = VNGenerateForegroundInstanceMaskRequest(), v = VNImageRequestHandler(cgImage: c); guard (try? v.perform([q])) != nil, let o = q.results?.first, !o.allInstances.isEmpty, let m = try? o.generateScaledMaskForImage(forInstances: o.allInstances, from: v) else { return nil }
        let i = CIImage(cvPixelBuffer: m); return CIContext().createCGImage(i, from: i.extent, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())
    }

    // MARK: Behind the clock

    /// The room the clock takes at the top of a display, and how far it may move down to stand behind something.
    static func band(_ s: CGSize) -> CGSize { let k = LockPlan.scale(s.height); return CGSize(width: min(s.width, 760 * k), height: 300 * k) }
    struct Way: Equatable { let grow: CGFloat, drop: CGFloat; var soft = false }
    /// As it is, a little lower, or larger and a little higher, as on a phone. It always ends above the cover of a song.
    static let ways: [Way] = [0, 8, 16, 24].map { Way(grow: 1, drop: $0) } + [Way(grow: 1.2, drop: 6), Way(grow: 1.2, drop: -8), Way(grow: 1.4, drop: -8), Way(grow: 1.4, drop: -20), Way(grow: 1.6, drop: -26), Way(grow: 1.6, drop: -34)]
        // A head right behind a number only reaches up to its middle and fades out there, so the time can always be read.
        + [Way(grow: 1.4, drop: -8, soft: true), Way(grow: 1.2, drop: 0, soft: true), Way(grow: 1, drop: 0, soft: true)]
    /// Enough to be seen, and never so much that the time is hard to read: no number may lose more than a good half of itself.
    static func good(_ hidden: [Double]) -> Bool { let all = hidden.reduce(0, +) / Double(max(1, hidden.count)); return all > 0.035 && all < 0.36 && (hidden.max() ?? 1) < 0.66 }
    struct Spot { let way: Way, mask: CGImage }
    /// Where the clock goes on a display of this size, and what is left of it. Nothing when the time would be hidden, when nothing reaches it, or when what reaches it moves about too much.
    static func spot(_ m: CGImage, _ s: CGSize, _ clock: (Way) -> CGImage?) -> Spot? {
        let b = band(s), w = Int(b.width / 2), h = Int(b.height / 2); guard w > 20, h > 20 else { return nil }
        // The film fills the display from its middle, and what stands out in it falls on the same place.
        let z = max(s.width / CGFloat(m.width), s.height / CGFloat(m.height)), iw = CGFloat(m.width) * z, ih = CGFloat(m.height) * z
        guard let c = gray(w, h) else { return nil }; c.interpolationQuality = .high; c.scaleBy(x: 0.5, y: 0.5); c.draw(m, in: CGRect(x: (b.width - iw) / 2, y: b.height - s.height / 2 - ih / 2, width: iw, height: ih))
        guard let p = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }; let row = c.bytesPerRow, k = LockPlan.scale(s.height), date = Int((LockPlan.clock + 30) * k / 2)
        for way in ways { let d = way.drop
            guard let t = clock(way), let q = gray(w, h) else { return nil }; q.draw(t, in: CGRect(x: 0, y: 0, width: w, height: h)); guard let n = q.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            let from = date + Int(d * k / 2); var l = w, r = 0, t0 = h, t1 = 0
            for y in from..<h { for x in 0..<w where n[y * q.bytesPerRow + x] > 200 { l = min(l, x); r = max(r, x); t0 = min(t0, y); t1 = max(t1, y) } }; guard r > l, t1 > t0 else { return nil }
            // How much of what stands out counts at each height.
            let part = (0..<h).map { y -> Double in way.soft ? min(1, max(0, (Double(y - t0) / Double(t1 - t0) - 0.42) / 0.34)) : min(1, max(0, Double(y - from) / 6)) }
            var hit = [0.0, 0, 0, 0], all = hit, loose = 0.0
            for y in from..<h { for x in l...r where n[y * q.bytesPerRow + x] > 200 { let i = min(3, (x - l) * 4 / (r - l + 1)), v = p[y * row + x]; all[i] += 1; if v > 127 { hit[i] += part[y] }; if v > 45, v < 210 { loose += part[y] } } }
            let hidden = zip(hit, all).map { $0 / max(1, $1) }; guard good(hidden), loose / max(1, all.reduce(0, +)) < 0.2 else { continue }
            // What stands out turns clear, with an edge as soft as it was. The date stays in front.
            guard let o = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let e = o.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            for y in 0..<h { let near = part[y]; for x in 0..<w { let v = min(1, max(0, (Double(p[y * row + x]) / 255 - 0.36) / 0.28)) * near, i = y * w * 4 + x * 4; e[i] = 0; e[i + 1] = 0; e[i + 2] = 0; e[i + 3] = UInt8(255 * (1 - v)) } }
            return o.makeImage().map { Spot(way: way, mask: $0) }
        }
        return nil
    }
    private static func gray(_ w: Int, _ h: Int) -> CGContext? { CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) }

    /// The clock for a display with this wallpaper, drawn once a minute.
    @MainActor static func clock(_ s: CGSize, _ id: String) -> NSView {
        let b = band(s), k = LockPlan.scale(s.height), m = Prefs.shared.lock.depth ? saved(id) : nil
        let at = m.flatMap { spot($0, s) { a in let r = ImageRenderer(content: LockClock(k: k, plain: true, grow: a.grow).padding(.top, (LockPlan.clock + a.drop) * k).frame(width: b.width, height: b.height, alignment: .top).background(.black)); r.scale = 0.5; return r.cgImage } }
        let v = NSView(frame: CGRect(x: (s.width - b.width) / 2, y: s.height - b.height, width: b.width, height: b.height)); v.wantsLayer = true
        let c = NSHostingView(rootView: LockClock(k: k, grow: at?.way.grow ?? 1).padding(.top, (LockPlan.clock + (at?.way.drop ?? 0)) * k).frame(width: b.width, height: b.height, alignment: .top)); c.frame = v.bounds; v.addSubview(c)
        // Kept as one finished picture between two minutes, so it costs no more than the clock alone.
        if let at { let l = CALayer(); l.frame = v.bounds; l.contents = at.mask; l.contentsGravity = .resize; v.layer?.mask = l }; v.layer?.shouldRasterize = true; v.layer?.rasterizationScale = NSScreen.main?.backingScaleFactor ?? 2
        return v
    }
}
