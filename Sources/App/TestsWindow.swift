import AVFoundation
import AppKit
import IOKit
import SwiftUI

/// What Onset's own window costs the graphics chip while a film moves under it, one look and page at a time.
extension LiveCheck {
    /// How busy the busiest graphics chip is, from macOS's own meter.
    static func chip() -> Int {
        var it: io_iterator_t = 0; guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &it) == KERN_SUCCESS else { return 0 }; defer { IOObjectRelease(it) }
        var top = 0; while case let s = IOIteratorNext(it), s != 0 { if let d = IORegistryEntryCreateCFProperty(s, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any] { top = max(top, d["Device Utilization %"] as? Int ?? 0) }; IOObjectRelease(s) }
        return top
    }
    static func window(_ film: URL, _ only: [String]) -> Never {
        NSApp.setActivationPolicy(.accessory); KeyTap.quiet = true; let pump = Snapshots.pump, sc = NSScreen.main!.visibleFrame, r = NSRect(x: sc.midX - 560, y: sc.midY - 390, width: 1120, height: 780)
        let q = AVQueuePlayer(); q.isMuted = true; let loop = AVPlayerLooper(player: q, templateItem: AVPlayerItem(url: film)); let under = LiveWall.window(r, q); under.level = .normal; under.orderFrontRegardless(); q.play(); Vista.shared.load(); Stats.shared.start(); pump(2)
        func look(_ n: String) { var l: [Int] = []; pump(1.5); var a = rusage(), b = rusage(); getrusage(RUSAGE_SELF, &a); for _ in 0..<16 { pump(0.25); l.append(chip()) }; getrusage(RUSAGE_SELF, &b); func v(_ r: rusage) -> Double { Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }; print(String(format: "INFO %3d%% graphics on average, %3d%% at most, %5.1f%% of one core | ", l.reduce(0, +) / l.count, l.max() ?? 0, (v(b) - v(a)) / 4 * 100) + n); fflush(stdout) }
        look("the film alone")
        if only.contains("lock") { // the song of the Lock Screen over the film, and then the words of the wallpaper
            under.setFrame(NSScreen.main!.frame, display: true); under.orderFrontRegardless(); look("the film over the whole display")
            Media.shared.apply(["title": "First Light", "artist": "Sample Artist", "album": "Sample", "track": "t", "duration": 214.0, "elapsedtime": 71.0, "playbackrate": 1.0, "playing": true])
            let f = NSScreen.main!.frame
            let art = NSImage(size: NSSize(width: 600, height: 600), flipped: false) { NSGradient(starting: .orange, ending: .systemTeal)!.draw(in: $0, angle: 60); return true }
            func pane(_ n: String, _ v: some View) { let w = NotchPanel(contentRect: f, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.isOpaque = false; w.hasShadow = false; w.ignoresMouseEvents = true; w.backgroundColor = .clear; w.contentView = NotchHost(rootView: v); w.setFrame(f, display: true); w.orderFrontRegardless(); look(n)
                if let o = ProcessInfo.processInfo.environment["ONSET_OUT"], let i = CGWindowListCreateImage(f, .optionOnScreenBelowWindow, kCGNullWindowID, .nominalResolution) { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: o).appendingPathComponent(n.replacingOccurrences(of: " ", with: "-") + ".png")) }; w.orderOut(nil); w.contentView = nil }
            for g in CardGlass.allCases where !only.contains("song") { Prefs.shared.lock.glass = g; pane("the player, \(g)", LockScene(size: f.size)) }
            if only.contains("song") {
                Prefs.shared.lock.glass = .frosted; Prefs.shared.lock.words = true; Media.shared.art = art; let at = Media.shared.position
                Lyrics.shared.preview((0..<12).map { n in let s = at - 4 + Double(n) * 5; return Lyric(at: s, text: "And the light came over the hill", words: "And the light came over the hill".split(separator: " ").enumerated().map { .init(at: s + Double($0.offset) * 0.6, text: $0.element + " ") }) }, nil)
                pane("the player with words", LockScene(size: f.size)); let v = MainActor.assumeIsolated { LiveWall.veil(f, q, ProcessInfo.processInfo.environment["ONSET_ID"] ?? "") }; v.level = .normal; v.orderFrontRegardless(); look("the film as on the Lock Screen"); pane("all of the Lock Screen", LockScene(size: f.size)); v.orderOut(nil)
            }
            if !only.contains("song") { for n in [WallText.Finish.glass, .solid] { var t = WallText(); t.on = true; t.finish = n; t.size = 200; guard let p = WordsArt.draw(t, f.size, scale: 2) else { continue }; let w = WallWords.window(p.frame.offsetBy(dx: f.minX, dy: f.minY)); w.level = .normal; w.contentView?.layer?.contents = p.image; w.orderFrontRegardless(); look("words on the wallpaper, \(n)"); w.orderOut(nil) } }
            look("the film over the whole display again"); loop.disableLooping(); exit(0)
        }
        for f in [Skin.Finish.system, .solid, .frosted, .clear] { for p in [Page.home, .wallpaper, .appearance, .features] where only.isEmpty || only.contains("\(f)") || only.contains("\(p)") { autoreleasepool {
            Prefs.shared.windowSkin.finish = f; let nav = Nav(); nav.page = p
            let w = NSWindow(contentRect: r.insetBy(dx: 30, dy: 20), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isOpaque = !f.glass; w.backgroundColor = f.glass ? .clear : .windowBackgroundColor; w.appearance = NSAppearance(named: .darkAqua)
            w.contentView = NSHostingView(rootView: Shell(nav: nav)); w.hasShadow = !f.glass; w.orderFrontRegardless(); Halo.give(w, corner: 16, glass: f.glass); look("\(f), \(p)"); if let o = ProcessInfo.processInfo.environment["ONSET_OUT"], let i = CGWindowListCreateImage(r, .optionOnScreenBelowWindow, kCGNullWindowID, .nominalResolution) ?? nil { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: o).appendingPathComponent("\(f)-\(p).png")) }; w.orderOut(nil); w.contentView = nil
        } } }
        look("the film alone again"); loop.disableLooping(); exit(0)
    }
}
