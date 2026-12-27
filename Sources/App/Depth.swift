import AppKit
import AVFoundation
import SwiftUI
import Vision

/// Whoever or whatever stands out in a moving wallpaper stands in front of the clock, as on a phone.
/// macOS finds it once, on this Mac, when the wallpaper is chosen. After that the numbers are simply left out where it stands, so nothing more has to be drawn while the film plays.
enum Depth {
    static func file(_ id: String) -> URL { LiveWall.folder.appendingPathComponent(id + ".front.png") }
    private static var busy = Set<String>()
    /// Looks at a wallpaper that hasn't been looked at yet. An empty file means that nothing stands out.
    static func ready(_ id: String) {
        guard Prefs.shared.lock.depth || Tools.shared.text.on && Tools.shared.text.depth, LiveWall.has(id), !FileManager.default.fileExists(atPath: file(id).path), busy.insert(id).inserted else { return }
        Task.detached(priority: .background) {
            let m = await find(LiveWall.film(id)), d = m.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) } ?? Data()
            await MainActor.run { busy.remove(id); try? FileManager.default.removeItem(at: LiveWall.folder.appendingPathComponent(id + ".depth.png")); if LiveWall.has(id) { try? d.write(to: file(id), options: .atomic); WallWords.shared.refresh(); Vista.shared.changed() } }
        }
    }
    static func saved(_ id: String) -> CGImage? { guard let d = try? Data(contentsOf: file(id)), !d.isEmpty else { return nil }; return NSBitmapImageRep(data: d)?.cgImage }

    /// What macOS takes for the front of a picture, looking only at its middle part. Gray as in the picture: white stands in front.
    private static func front(_ c: CGImage, _ part: CGFloat) -> [UInt8]? {
        let z = size(c), wide = CGFloat(c.width), r = CGRect(x: wide * (1 - part) / 2, y: 0, width: wide * part, height: CGFloat(c.height)).integral
        guard let k = part == 1 ? c : c.cropping(to: r) else { return nil }; let q = VNGenerateForegroundInstanceMaskRequest(), v = VNImageRequestHandler(cgImage: k)
        guard (try? v.perform([q])) != nil, let o = q.results?.first, !o.allInstances.isEmpty, let m = try? o.generateScaledMaskForImage(forInstances: o.allInstances, from: v) else { return nil }
        let i = CIImage(cvPixelBuffer: m); guard let g = CIContext().createCGImage(i, from: i.extent, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray()) else { return nil }
        var px = [UInt8](repeating: 0, count: z.0 * z.1); let s = CGFloat(z.0) / wide, x0 = r.minX * s, x1 = r.maxX * s, soft = CGFloat(z.0) * 0.05
        px.withUnsafeMutableBytes { p in let x = CGContext(data: p.baseAddress, width: z.0, height: z.1, bitsPerComponent: 8, bytesPerRow: z.0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue); x?.interpolationQuality = .high; x?.draw(g, in: CGRect(x: x0, y: 0, width: x1 - x0, height: CGFloat(z.1))) }
        // Something that runs out of the part it looked at has no real edge there, so it fades instead of ending in a straight line.
        if part < 1 { let fade = (0..<z.0).map { x in max(0, min(1, min(CGFloat(x) - x0, x1 - CGFloat(x)) / soft)) }; for y in 0..<z.1 { for x in 0..<z.0 where fade[x] < 1 { px[y * z.0 + x] = UInt8(CGFloat(px[y * z.0 + x]) * fade[x]) } } }
        return px
    }
    private static func size(_ c: CGImage) -> (Int, Int) { let k = min(1, 1280 / Double(max(c.width, c.height))); return (max(1, Int(Double(c.width) * k)), max(1, Int(Double(c.height) * k))) }
    /// How to look at a picture: all of it or its middle, and whether a wall was taken along and has to come off.
    struct Look { let part: CGFloat, clean: Bool }
    /// More than this is never one person or thing: a wall, smoke or a pattern is in it.
    static let crowd = 0.6
    private static func part(_ c: CGImage) -> (Look, [UInt8])? {
        func full(_ m: [UInt8]) -> Double { Double(m.reduce(0) { $0 + ($1 > 127 ? 1 : 0) }) / Double(max(1, m.count)) }
        if let m = front(c, 1), full(m) > 0.004 {
            guard full(m) > crowd else { return (Look(part: 1, clean: false), m) }
            let (o, pieces) = cleaned(m, c); let left = full(o); return left > 0.02 && left < crowd && pieces < 4 ? (Look(part: 1, clean: true), o) : nil
        }
        // Something small in the middle is missed at times, and found when looked at closely.
        guard let m = front(c, 0.6), full(m) > 0.004, full(m) < 0.3 else { return nil }; return (Look(part: 0.6, clean: false), m)
    }
    private static func look(_ c: CGImage, _ l: Look) -> [UInt8]? { front(c, l.part).map { l.clean ? cleaned($0, c).0 : $0 } }
    /// Takes the wall off again: large areas in the colors of what is surely behind, and not in those of the middle of what stands out. Also says in how many large pieces the rest is.
    static func cleaned(_ m: [UInt8], _ c: CGImage) -> ([UInt8], Int) {
        let (w, h) = size(c), n = w * h; guard m.count == n else { return (m, 1) }; var px = [UInt8](repeating: 0, count: n * 4)
        px.withUnsafeMutableBytes { p in let x = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue); x?.interpolationQuality = .high; x?.draw(c, in: CGRect(x: 0, y: 0, width: w, height: h)) }
        var o = m, back = [Bool](repeating: false, count: n), pieces = 0
        m.withUnsafeBufferPointer { m in px.withUnsafeBufferPointer { px in
            func bin(_ i: Int) -> Int { Int(px[i * 4] >> 4) << 8 | Int(px[i * 4 + 1] >> 4) << 4 | Int(px[i * 4 + 2] >> 4) }
            var cx = 0.0, cy = 0.0, k = 0.0; for i in 0..<n where m[i] > 127 { cx += Double(i % w); cy += Double(i / w); k += 1 }; cx /= max(1, k); cy /= max(1, k)
            var bg = [Double](repeating: 0, count: 4096), fg = bg, nb = 0.0, nf = 0.0
            for i in 0..<n { if m[i] < 60 { bg[bin(i)] += 1; nb += 1 } else if m[i] > 200 { let dx = (Double(i % w) - cx) / Double(w), dy = (Double(i / w) - cy) / Double(h), z = exp(-(dx * dx / 0.03 + dy * dy / 0.12)); fg[bin(i)] += z; nf += z } }
            // Neighboring colors count a little too.
            func soft(_ x: [Double], _ t: Double) -> [Double] { (0..<4096).map { q in let r = q >> 8, g = q >> 4 & 15, b = q & 15; var s = 0.0
                for d in max(0, r - 1)...min(15, r + 1) { for e in max(0, g - 1)...min(15, g + 1) { for f in max(0, b - 1)...min(15, b + 1) { s += x[d << 8 | e << 4 | f] * (d == r && e == g && f == b ? 1 : 0.35) } } }; return s / max(1, t) } }
            let pb = soft(bg, nb), pf = soft(fg, nf); for i in 0..<n where m[i] > 40 { let q = bin(i); back[i] = pb[q] > 0.004 && pb[q] > pf[q] * 1.6 }
        } }
        // Specks in those colors belong to whoever stands there, and crumbs of the rest don't.
        for l in areas(back, w) where l.count > n / 250 { for i in l { o[i] = 0 } }
        for l in areas(o.map { $0 > 127 }, w) { if l.count < n / 60 { for i in l { o[i] = 0 } } else { pieces += 1 } }
        return (o, pieces)
    }
    /// The connected areas of a picture of yes and no.
    private static func areas(_ t: [Bool], _ w: Int) -> [[Int]] {
        var seen = t, all: [[Int]] = []; let n = t.count
        for s in 0..<n where seen[s] { var l = [s], j = 0; seen[s] = false
            func go(_ i: Int) { if seen[i] { seen[i] = false; l.append(i) } }
            while j < l.count { let i = l[j], x = i % w; j += 1; if x > 0 { go(i - 1) }; if x < w - 1 { go(i + 1) }; if i >= w { go(i - w) }; if i < n - w { go(i + w) } }
            all.append(l) }
        return all
    }
    private static func image(_ px: [UInt8], _ w: Int, _ h: Int) -> CGImage? { CGDataProvider(data: Data(px) as CFData).flatMap { CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent) } }

    /// What stands out over the whole film: white where it always is, gray where it only is at times.
    static func find(_ u: URL, looks n: Int = 6) async -> CGImage? {
        let a = AVURLAsset(url: u); guard let long = try? await a.load(.duration).seconds, long > 0 else { return nil }
        let g = AVAssetImageGenerator(asset: a); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 1280, height: 1280); let near = CMTime(value: 1, timescale: 4); g.requestedTimeToleranceBefore = near; g.requestedTimeToleranceAfter = near
        func at(_ i: Int) async -> CGImage? { try? await g.image(at: CMTime(seconds: long * (Double(i) + 0.5) / Double(n), preferredTimescale: 600)).image }
        guard let first = await at(n / 2) else { return nil }; let p = autoreleasepool { part(first)?.0 }; guard let p else { return nil }
        var sum: [Float] = []; let (w, h) = size(first)
        for i in 0..<n {
            guard let c = await at(i) else { return nil }
            autoreleasepool { guard let m = look(c, p), m.count == w * h else { return }; if sum.isEmpty { sum = Array(repeating: 0, count: w * h) }; for k in 0..<m.count { sum[k] += Float(m[k]) } }
        }
        guard !sum.isEmpty else { return nil }; return image(sum.map { UInt8(min(255, max(0, $0 / Float(n)))) }, w, h)
    }
    /// The same for one still picture.
    static func find(_ c: CGImage) -> CGImage? { let (w, h) = size(c); return part(c).flatMap { image($0.1, w, h) } }

    // MARK: Behind the clock

    /// The room the clock takes at the top of a display, and how far it may move down to stand behind something.
    static func band(_ s: CGSize, words: Bool = false) -> CGSize { let k = LockPlan.scale(s.height); return CGSize(width: min(s.width, (words ? 1560 : 760) * k), height: 300 * k) }
    /// A word may grow across the display, so a head can stand in front of its middle.
    static let wordWays: [Way] = [Way(grow: 1.9, drop: 0), Way(grow: 1.7, drop: 0), Way(grow: 1.5, drop: 8), Way(grow: 1.9, drop: -14), Way(grow: 1.3, drop: 16), Way(grow: 1.15, drop: 30), Way(grow: 1, drop: 44), Way(grow: 1, drop: 16), Way(grow: 1, drop: 0)]
    struct Way: Equatable { let grow: CGFloat, drop: CGFloat }
    /// As it is, a little lower, or larger and a little higher, as on a phone. It always ends above the cover of a song.
    static let ways: [Way] = [0, 8, 16, 24].map { Way(grow: 1, drop: $0) } + [Way(grow: 1.2, drop: 6), Way(grow: 1.2, drop: -8), Way(grow: 1.4, drop: -8), Way(grow: 1.4, drop: -20), Way(grow: 1.6, drop: -26), Way(grow: 1.6, drop: -34), Way(grow: 1, drop: 32), Way(grow: 0.9, drop: 38), Way(grow: 1.9, drop: -56)]
    /// Enough to be seen, and never so much that the time is hard to read: no number may lose more than a good half of itself.
    static func good(_ hidden: [Double]) -> Bool { let all = hidden.reduce(0, +) / Double(max(1, hidden.count)); return all > 0.035 && all < 0.4 && (hidden.max() ?? 1) < 0.7 }
    struct Spot { let way: Way, mask: CGImage }
    /// Where the clock goes on a display of this size, and what is left of it. Nothing when the time would be hidden, when nothing reaches it, or when what reaches it moves about too much.
    static func spot(_ m: CGImage, _ s: CGSize, letters: Int? = nil, time: Bool = false, _ clock: (Way) -> CGImage?) -> Spot? {
        let b = band(s, words: letters != nil), n0 = letters ?? 4, w = Int(b.width / 2), h = Int(b.height / 2); guard w > 20, h > 20 else { return nil }
        // The film fills the display from its middle, and what stands out in it falls on the same place.
        let z = max(s.width / CGFloat(m.width), s.height / CGFloat(m.height)), iw = CGFloat(m.width) * z, ih = CGFloat(m.height) * z
        guard let c = gray(w, h) else { return nil }; c.interpolationQuality = .high; c.scaleBy(x: 0.5, y: 0.5); c.draw(m, in: CGRect(x: (b.width - iw) / 2, y: b.height - s.height / 2 - ih / 2, width: iw, height: ih))
        guard let p = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }; let row = c.bytesPerRow, k = LockPlan.scale(s.height), date = Int((LockPlan.clock + 30) * k / 2)
        for way in letters == nil ? ways : wordWays { let d = way.drop
            guard let t = clock(way), let q = gray(w, h) else { return nil }; q.draw(t, in: CGRect(x: 0, y: 0, width: w, height: h)); guard let n = q.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            let from = date + Int(d * k / 2); var l = w, r = 0, t0 = h, t1 = 0
            for y in from..<h { for x in 0..<w where n[y * q.bytesPerRow + x] > 200 { l = min(l, x); r = max(r, x); t0 = min(t0, y); t1 = max(t1, y) } }; guard r > l, t1 > t0 else { return nil }
            // How much of what stands out counts at each height.
            let part = (0..<h).map { y -> Double in min(1, max(0, Double(y - from) / 6)) }
            var hit = [Double](repeating: 0, count: n0), all = hit, loose = 0.0
            for y in from..<h { for x in l...r where n[y * q.bytesPerRow + x] > 200 { let i = min(n0 - 1, (x - l) * n0 / (r - l + 1)), v = p[y * row + x]; all[i] += 1; if v > 127 { hit[i] += part[y] }; if v > 45, v < 210 { loose += part[y] } } }
            let hidden = zip(hit, all).map { $0 / max(1, $1) }; let share = hit.reduce(0, +) / max(1, all.reduce(0, +)); guard letters == nil ? good(hidden) : share > 0.06 && share < WordsArt.most && WordsArt.reads(hidden, time: time, easy: true), loose / max(1, all.reduce(0, +)) < (letters == nil ? 0.2 : 0.3) else { continue }
            // What stands out turns clear, with an edge as soft as it was. The date stays in front.
            guard let o = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let e = o.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            for y in 0..<h { let near = part[y]; for x in 0..<w { let v = min(1, max(0, (Double(p[y * row + x]) / 255 - 0.36) / 0.28)) * near, i = y * w * 4 + x * 4; e[i] = 0; e[i + 1] = 0; e[i + 2] = 0; e[i + 3] = UInt8(255 * (1 - v)) } }
            return o.makeImage().map { Spot(way: way, mask: $0) }
        }
        return nil
    }
    private static func gray(_ w: Int, _ h: Int) -> CGContext? { CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) }

    /// The clock for a display with this wallpaper, drawn once a minute.
    @MainActor static func clock(_ s: CGSize, _ id: String, mask: CGImage? = nil) -> NSView {
        let t = Tools.shared.text.locked, says = Tools.shared.text.on && Tools.shared.text.lock ? t.say(t.big, t.bigWords, Date(), large: true) : "", letters = says.isEmpty ? nil : Optional(says.count)
        let b = band(s, words: letters != nil), k = LockPlan.scale(s.height), m = Prefs.shared.lock.depth ? mask ?? saved(id) : nil
        let at = m.flatMap { spot($0, s, letters: letters, time: t.big == .time) { a in let r = ImageRenderer(content: LockClock(k: k, plain: true, grow: a.grow).padding(.top, (LockPlan.clock + a.drop) * k).frame(width: b.width, height: b.height, alignment: .top).background(.black)); r.scale = 0.5; return r.cgImage } }
        let v = NSView(frame: CGRect(x: (s.width - b.width) / 2, y: s.height - b.height, width: b.width, height: b.height)); v.wantsLayer = true
        let c = NSHostingView(rootView: LockClock(k: k, grow: at?.way.grow ?? 1).padding(.top, (LockPlan.clock + (at?.way.drop ?? 0)) * k).frame(width: b.width, height: b.height, alignment: .top)); c.frame = v.bounds; v.addSubview(c)
        // Kept as one finished picture between two minutes, so it costs no more than the clock alone.
        if let at { let l = CALayer(); l.frame = v.bounds; l.contents = at.mask; l.contentsGravity = .resize; v.layer?.mask = l }; v.layer?.shouldRasterize = true; v.layer?.rasterizationScale = NSScreen.main?.backingScaleFactor ?? 2
        return v
    }
}
