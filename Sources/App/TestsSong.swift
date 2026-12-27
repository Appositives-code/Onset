import AppKit
import AVFoundation
import SwiftUI

/// Checks for the song on the Lock Screen: its place in time, the words, and the clock behind the wallpaper.
extension SelfTest {
    static func songs() {
        let m = Media.shared, l = Lyrics.shared, pump = Snapshots.pump
        func says(_ t: String = "One", at: Double, ago: Double, on: Bool) { m.apply(["title": t, "artist": "A", "album": "B", "track": t, "duration": 200.0, "elapsedtime": at, "timestamp": Date().timeIntervalSince1970 - ago, "playbackrate": 1.0, "playing": on]) }
        let had = Prefs.shared.mediaFrom; Prefs.shared.mediaFrom = ""; defer { Prefs.shared.mediaFrom = had; l.stop(); m.apply(["none": true]) }
        says(at: 10, ago: 5, on: true); check("the song's place counts from when the player said it", abs(m.position - 15) < 0.05, "\(m.position)")
        let mark = Date().timeIntervalSince1970 - 20; func same(_ on: Bool) { m.apply(["title": "One", "artist": "A", "album": "B", "track": "One", "duration": 200.0, "elapsedtime": 30.0, "timestamp": mark, "playbackrate": 1.0, "playing": on]) }
        same(true); let a = m.position; same(false); let b = m.position; pump(0.4); let c = m.position; same(true); let d = m.position
        check("a player that says nothing new when it pauses doesn't throw the song back or ahead", abs(a - 50) < 0.1 && abs(b - a) < 0.05 && c == b && abs(d - b) < 0.05, "\(a) \(b) \(c) \(d)")
        // Lines change at their own moment.
        same(true); var seen: [(Double, Int?)] = []; let now = m.position + 0.15, lines = [Lyric(at: now - 3, text: "Before"), Lyric(at: now + 0.31, text: "First"), Lyric(at: now + 0.83, text: "Second"), Lyric(at: now + 0.95, text: "Third"), Lyric(at: now + 1.77, text: "Fourth")]
        l.start(); l.preview(lines, 0); let w = l.$now.dropFirst().sink { i in seen.append((l.position, i)) }; pump(2.1); w.cancel(); l.stop()
        let late = seen.compactMap { t, i in i.flatMap { $0 > 0 ? t - lines[$0].at : nil } }; check("each line comes within a hundredth or two of its time", late.count == 4 && late.allSatisfy { $0 >= 0 && $0 < 0.035 }, late.map { String(format: "%.3f", $0) }.joined(separator: " "))
        // Word by word.
        let x = Lyric.parse("[00:10.00]<00:10.00>Every <00:10.50>window <00:11.20>turned")[0], s = SungPane.steps(x, 0, 19) { CGFloat($0) * 10 }
        check("the light is at each word when it is sung", abs(SungPane.reach(s, 10.5) - 60) < 1 && abs(SungPane.reach(s, 11.2) - 130) < 1 && SungPane.reach(s, 9) == 0 && SungPane.reach(s, 20) == 190, "\(s)")
        check("it never goes back", zip(s, s.dropFirst()).allSatisfy { $0.0 < $1.0 && $0.1 <= $1.1 })
        let second = SungPane.steps(x, 6, 19) { CGFloat($0 - 6) * 10 }; check("a second row begins with its own first word", abs((second.first?.0 ?? 0) - 10.5) < 0.01 && second.first?.1 == 0)
        // The cost, over a line that changes often. Nothing but starting the movements is Onset's own work.
        m.apply(["title": "Two", "artist": "A", "album": "B", "track": "Two", "duration": 200.0, "elapsedtime": 0.0, "timestamp": Date().timeIntervalSince1970, "playbackrate": 1.0, "playing": true])
        func tag(_ t: Double) -> String { String(format: "%05.2f", t) }
        let many: [Lyric] = (0..<20).map { (i: Int) -> Lyric in let t = Double(i) * 0.8 + 0.5; let row = "[00:" + tag(t) + "]<00:" + tag(t) + ">Every <00:" + tag(t + 0.2) + ">window <00:" + tag(t + 0.4) + ">turned to gold"; return Lyric.parse(row)[0] }
        l.start(); l.preview(many, nil); let v = NSWindow(contentRect: NSRect(x: -4000, y: 0, width: 760, height: 560), styleMask: .borderless, backing: .buffered, defer: false); v.isReleasedWhenClosed = false; v.contentView = NSHostingView(rootView: SungColumn(size: 38, height: 560).frame(width: 760, height: 560)); v.orderFrontRegardless(); pump(0.8)
        func used() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
        let u0 = used(), t0 = Date(); pump(5); let share = (used() - u0) / Date().timeIntervalSince(t0) * 100; check("words that change more than once a second stay light", share < 12, String(format: "%.1f%% of one core", share)); v.contentView = nil; v.close(); l.stop()
        // Depth.
        func paint(_ w: Int, _ h: Int, _ f: (CGContext) -> Void) -> CGImage { let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!; c.setFillColor(gray: 0, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); c.setFillColor(gray: 1, alpha: 1); f(c); return c.makeImage()! }
        let z = CGSize(width: 1792, height: 1120), band = Depth.band(z), clock = { (w: Depth.Way) -> CGImage? in let d = w.drop, g = w.grow; return paint(Int(band.width / 2), Int(band.height / 2)) { $0.fill(CGRect(x: band.width / 4 - 70 * g, y: band.height / 2 - (112 + d + 100 * g) / 2, width: 140 * g, height: 50 * g)) } }
        func film(_ r: CGRect, _ g: CGFloat = 1) -> CGImage { paint(960, 600) { c in c.setFillColor(gray: g, alpha: 1); c.fill(r) } } // from the bottom left
        let k = 1792.0 / 960, peak = Depth.spot(film(CGRect(x: 470, y: 0, width: 20, height: 600 - 130 / k)), z, clock); check("a head that reaches into the time stands in front of it", peak != nil)
        let big = Depth.spot(film(CGRect(x: 430, y: 0, width: 80, height: 600)), z, clock); check("one as wide as a number never swallows it: the time grows, or stays in front", big.map { $0.way.grow > 1 } ?? true, "\(String(describing: big?.way))"); check("one that would hide the whole time doesn't", Depth.spot(film(CGRect(x: 200, y: 0, width: 560, height: 600)), z, clock) == nil); check("nothing there, nothing changed", Depth.spot(film(CGRect(x: 0, y: 0, width: 960, height: 200)), z, clock) == nil)
        check("something that moves about is left behind the time", Depth.spot(film(CGRect(x: 430, y: 0, width: 100, height: 560), 0.5), z, clock) == nil); let below = Depth.spot(film(CGRect(x: 440, y: 0, width: 80, height: 600 - 208 / k)), z, clock); check("the clock moves down a little to stand behind a head just under it", (below?.way.drop ?? 0) > 0 && below?.way.grow == 1, "\(String(describing: below?.way))")
        let wide = Depth.spot(film(CGRect(x: 445, y: 0, width: 70, height: 540)), z, clock); check("it grows when what stands there is nearly as wide as the time", (wide?.way.grow ?? 1) > 1, "\(String(describing: wide?.way))"); check("a larger clock still ends above the cover", Depth.ways.allSatisfy { 112 + $0.drop + 105 * $0.grow - ($0.grow - 1) * 24 < 252 })
        check("one number is never lost", !Depth.good([0, 0.7, 0, 0]) && Depth.good([0, 0.4, 0.1, 0]) && !Depth.good([0, 0, 0, 0.02]))
    }
}
/// The clock over a real film's picture, for looking at the depth. ONSET_DEPTH names the film.
struct DepthStage: NSViewRepresentable {
    let size: CGSize, picture: NSImage
    func makeNSView(context: Context) -> NSView { let v = NSView(frame: NSRect(origin: .zero, size: size)); v.wantsLayer = true; v.layer?.contents = picture; v.layer?.contentsGravity = .resizeAspectFill; v.layer?.masksToBounds = true; v.addSubview(MainActor.assumeIsolated { Depth.clock(size, "depth-check") }); return v }
    func updateNSView(_ v: NSView, context: Context) {}
}
extension Snapshots {
    static func depthPic(_ out: (String) -> URL) {
        guard served != nil, let p = ProcessInfo.processInfo.environment["ONSET_DEPTH"], LiveWall.folder.path.contains("onset-live-") else { return }; let f = FileManager.default; try? f.createDirectory(at: LiveWall.folder, withIntermediateDirectories: true); defer { try? f.removeItem(at: LiveWall.folder) }
        for (i, x) in p.split(separator: "|").enumerated() {
            let u = URL(fileURLWithPath: String(x)); var found: CGImage?, first: CGImage?, done = false; let t0 = Date()
            Task.detached { let m = await Depth.find(u), g = { let g = AVAssetImageGenerator(asset: AVURLAsset(url: u)); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 1920, height: 1920); return try? g.copyCGImage(at: CMTime(seconds: 1, preferredTimescale: 600), actualTime: nil) }(); await MainActor.run { found = m; first = g; done = true } }; while !done { pump(0.05) }
            print("\(u.lastPathComponent.prefix(30)): \(found == nil ? "nothing stands out" : "found") in \(String(format: "%.1f", Date().timeIntervalSince(t0))) s"); guard let first else { continue }; try? (found.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) } ?? Data()).write(to: Depth.file("depth-check"))
            let s = CGSize(width: 1512, height: 945); Prefs.shared.lock.face = i % 2 == 0 ? .tall : .round; shot(DepthStage(size: s, picture: NSImage(cgImage: first, size: s)).frame(width: s.width, height: s.height), s, out("n8-depth-\(i)"), dark: true)
        }
        Prefs.shared.lock.face = .tall
    }
}
