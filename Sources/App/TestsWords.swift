import AppKit
import SwiftUI

/// The words on the wallpaper: every font draws, nothing leaves the display, and depth never hides them.
extension SelfTest {
    static func words() {
        let s = CGSize(width: 1792, height: 1120), day = Date(timeIntervalSince1970: 1_798_440_120); var t = WallText(); t.on = true
        // Fonts
        var none: [String] = []; for f in Letters.every { autoreleasepool { let p = Letters.path("MONDAY 10:42", f, tall: 100, weight: 0.5, space: 0.1).boundingBoxOfPath; if p.isNull || p.width < 60 || p.height < 20 { none.append(f) } } }
        check("nearly every font on this Mac draws words", none.count <= Letters.every.count / 8, "\(Letters.every.count) fonts, without Latin letters: \(none.joined(separator: ", "))")
        check("there are plenty of fonts, in groups that aren't empty", Letters.every.count > 60 && Letters.groups.allSatisfy { $0.fonts.count >= 5 }, "\(Letters.groups.map { "\($0.id) \($0.fonts.count)" })")
        let odd = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".compactMap { c -> String? in let b = Letters.path(String(c), "cut", tall: 100, weight: 0.45, space: 0).boundingBoxOfPath; return abs(b.height - 100) < 3 && b.minY > -1 && b.width > 10 && b.width < 150 ? nil : "\(c) \(b)" }
        check("Onset's own letters cover the alphabet and the numbers", "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".allSatisfy { Letters.strokes[$0] != nil } && odd.isEmpty, odd.joined(separator: "; "))
        check("a letter Onset Cut doesn't have still shows", Letters.path("É", "cut", tall: 100, weight: 0.45, space: 0).boundingBoxOfPath.width > 20)
        // Every style and extreme stays on the display
        var out: [String] = []
        for f in WallText.Finish.allCases { for (x, y, z, a) in [(0.5, 0.3, 130.0, 0.0), (0, 0, 420, 45), (1, 1, 420, -45), (0.5, 0.5, 40, 0)] { autoreleasepool { var u = t; u.finish = f; u.x = x; u.y = y; u.size = z; u.tilt = a; u.space = z > 400 ? 1.2 : 0.2
            guard let p = WordsArt.draw(u, s, scale: 1, now: day), let b = WordsArt.shape(u, s, day)?.boundingBoxOfPath else { out.append("\(f) nothing"); return }; if !CGRect(origin: .zero, size: s).contains(b) || p.image.width > 1792 || p.image.height > 1120 { out.append("\(f) \(b)") } } } }
        check("the words stay on the display at every size, place and tilt", out.isEmpty, out.joined(separator: "; "))
        var e = t; e.big = .none; e.small = .none; check("no words draw nothing", WordsArt.draw(e, s, scale: 1) == nil)
        // Glass is clear in the middle and bright at the edge
        func alpha(_ f: WallText.Finish) -> (Double, Double) { var u = t; u.finish = f; u.shadow = 0; u.font = "Impact"; u.big = .own; u.bigWords = "I"; u.small = .none; u.size = 300; guard let p = WordsArt.draw(u, s, scale: 1) else { return (0, 0) }; let r = NSBitmapImageRep(cgImage: p.image); let l = (0..<r.pixelsWide).map { Double(r.colorAt(x: $0, y: r.pixelsHigh / 2)?.alphaComponent ?? 0) }; return (l[l.count / 2], l.max() ?? 0) }
        let g = alpha(.glass), o = alpha(.solid); check("clear glass lets the wallpaper through and has a bright edge", g.0 < 0.3 && g.1 > 0.45 && o.0 > 0.98, "glass \(g), solid \(o)")
        // Depth
        func mask(_ r: CGRect) -> CGImage { let c = CGContext(data: nil, width: 896, height: 560, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!; c.setFillColor(gray: 1, alpha: 1); c.fill(r); return c.makeImage()! }
        var d = t; d.x = 0.5; d.y = 0.5; d.small = .none; d.size = 200
        let some = WordsArt.draw(d, s, scale: 1, mask: mask(CGRect(x: 420, y: 0, width: 70, height: 560)), now: day)!, full = WordsArt.draw(d, s, scale: 1, mask: mask(CGRect(x: 0, y: 0, width: 896, height: 560)), now: day)!, off = WordsArt.draw(d, s, scale: 1, mask: mask(CGRect(x: 0, y: 0, width: 10, height: 10)), now: day)!
        check("what stands out hides a part of the words", some.hidden > 0.02 && some.hidden < WordsArt.most, "\(some.hidden)"); check("the words never disappear behind something large", full.hidden < WordsArt.most, "\(full.hidden)"); check("nothing in front hides nothing", off.hidden == 0)
        // What they say
        var w = WallText(); w.clock = .day; check("the time can have 24 hours", w.say(.time, "", day).count == 5); w.caps = false; check("your own words stay as they are", w.say(.own, "Hello you", day) == "Hello you"); check("a clock is known to change every minute", w.ticks); w.small = .date; check("a day alone needs no timer", !w.ticks)
        check("words and depth are on from the start, on the Lock Screen too", WallText().on && WallText().lock && WallText().depth); check("every style is its own", Set(WallText.styles.map(\.id)).count == WallText.styles.count && WallText().style == "Ring" && WallText.styles.allSatisfy { s in WallText().styled(s.id).style == s.id }); check("a picture in a private folder is never opened", WallWords.asks(URL(fileURLWithPath: NSHomeDirectory() + "/Downloads/a.jpg")) && WallWords.asks(URL(fileURLWithPath: "/Volumes/x/a.jpg")) && !WallWords.asks(URL(fileURLWithPath: "/System/Library/Desktop Pictures/a.heic")))
        let win = WallWords.window(NSRect(x: 0, y: 0, width: 100, height: 40)); check("the words lie under the icons and let every click through", win.ignoresMouseEvents && win.level.rawValue == Int(CGWindowLevelForKey(.desktopWindow)) && !win.canBecomeKey && !win.hasShadow)
        // How long one drawing takes. It happens once a minute.
        let a = CACurrentMediaTime(); for _ in 0..<5 { _ = WordsArt.draw(d, s, scale: 2, mask: mask(CGRect(x: 420, y: 0, width: 70, height: 560)), now: day) }; let ms = (CACurrentMediaTime() - a) * 200; check("drawing them is quick", ms < 400, String(format: "%.0f ms, once a minute", ms))
    }
    /// Pictures of them over a wallpaper, for a look: onset --words <picture> <folder>
    /// The first design, and a time, on every picture of a folder, just as they would be placed by themselves.
    static func wordsAll(_ from: URL, _ out: URL) {
        let l = ((try? FileManager.default.contentsOfDirectory(at: from, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent < $1.lastPathComponent }, s = CGSize(width: 1792, height: 1120), gate = NSLock(); try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        DispatchQueue.concurrentPerform(iterations: l.count) { n in autoreleasepool {
            guard let i = NSImage(contentsOf: l[n])?.cgImage(forProposedRect: nil, context: nil, hints: nil), let b = Wallpaper.cut(i, 1792, 1120), let c = CGContext(data: nil, width: 1792, height: 560, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }; let m = Depth.find(b); c.scaleBy(x: 0.5, y: 0.5); var says = l[n].lastPathComponent + (m == nil ? ": nothing stands out" : ":")
            for (k, id) in ["Ring", "Phone"].enumerated() { let o = CGPoint(x: Double(k) * 1792, y: 0); c.draw(b, in: CGRect(origin: o, size: s)); if let p = WordsArt.draw(WallText().styled(id), s, scale: 1, mask: m, ground: Wallpaper.points(b)) { c.draw(p.image, in: p.frame.offsetBy(dx: o.x, dy: 0)); says += String(format: " %@ %.0f%%", id, p.hidden * 100) } }
            gate.lock(); print(says); gate.unlock(); if let r = c.makeImage() { try? NSBitmapImageRep(cgImage: r).representation(using: .jpeg, properties: [.compressionFactor: 0.85])?.write(to: out.appendingPathComponent(l[n].lastPathComponent)) }
        } }
    }
    static func wordsLook(_ pic: URL, _ out: URL) {
        guard let src = CGImageSourceCreateWithURL(pic as CFURL, nil), let i = CGImageSourceCreateImageAtIndex(src, 0, nil) else { print("no picture"); return }; let s = CGSize(width: 1792, height: 1120), m = Depth.find(i); try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        func save(_ n: String, _ c: CGImage) { try? NSBitmapImageRep(cgImage: c).representation(using: .jpeg, properties: [.compressionFactor: 0.88])?.write(to: out.appendingPathComponent(n + ".jpg")) }
        func over(_ n: String, _ l: [WallText]) { let c = CGContext(data: nil, width: 1792, height: 1120, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!, z = max(s.width / CGFloat(i.width), s.height / CGFloat(i.height)), w = CGFloat(i.width) * z, h = CGFloat(i.height) * z; c.interpolationQuality = .high; c.draw(i, in: CGRect(x: (s.width - w) / 2, y: (s.height - h) / 2, width: w, height: h)); for t in l { if let p = WordsArt.draw(t, s, scale: 1, mask: m) { c.draw(p.image, in: p.frame); print(n, String(format: "hidden %.0f%%", p.hidden * 100)) } }; save(n, c.makeImage()!) }
        var t = WallText(); over("1-glass", [t]); t.finish = .solid; t.y = 0.42; t.size = 170; over("2-solid", [t])
        var l: [WallText] = []; for (n, f) in WallText.Finish.allCases.enumerated() { var u = WallText(); u.finish = f; u.depth = false; u.small = .none; u.big = .own; u.bigWords = f.title; u.y = 0.14 + Double(n) * 0.18; u.size = 90; l.append(u) }; over("3-styles", l)
        for (n, y) in [0.12, 0.2, 0.3].enumerated() { var u = WallText(); u.y = y; u.finish = n == 1 ? .frost : .glass; over("5-place-\(n)", [u]) }; var f = WallText(); f.font = "Didot"; f.smallFont = "Didot"; f.finish = .solid; f.big = .time; f.small = .date; f.size = 200; f.space = 0; f.y = 0.2; over("6-didot", [f]); f.font = "sf-slim"; f.smallFont = "sf"; f.finish = .fade; f.size = 300; f.y = 0.26; over("6-slim", [f]); f.font = "Snell Roundhand"; f.big = .weekday; f.caps = false; f.finish = .solid; f.size = 170; f.color = RGB(1, 0.8, 0.5); f.tilt = -8; over("6-hand", [f])
        for (n, st) in WallText.styles.enumerated() { over("8-style-\(n)", [WallText().styled(st.id)]) }
        MainActor.assumeIsolated { let v = Depth.clock(s, "", mask: m); if let m { save("9-mask", m) }; let w = NSWindow(contentRect: v.frame, styleMask: .borderless, backing: .buffered, defer: false); w.contentView?.addSubview(v); v.layoutSubtreeIfNeeded(); Snapshots.pump(0.4); let c = CGContext(data: nil, width: 1792, height: 1120, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!; if let b = Wallpaper.cut(i, 1792, 1120) { c.draw(b, in: CGRect(origin: .zero, size: s)) }; c.translateBy(x: v.frame.minX, y: v.frame.minY); v.layer?.shouldRasterize = false; v.layer?.render(in: c); save("7-lock", c.makeImage()!) }
        MainActor.assumeIsolated { Vista.shared.pose(Vista.make(i, m)); Snapshots.shot(PeakClock(w: 1000, floor: Color(white: 0.12)), CGSize(width: 1000, height: 666), out.appendingPathComponent("10-home.png"), dark: true) }
        l = []; for (n, w) in ["ABCDEFGHI", "JKLMNOPQR", "STUVWXYZ", "0123456789", "10:42 MONDAY"].enumerated() { var u = WallText(); u.finish = .solid; u.depth = false; u.small = .none; u.big = .own; u.bigWords = w; u.y = 0.14 + Double(n) * 0.18; u.size = 88; l.append(u) }; over("4-letters", l)
    }
}
