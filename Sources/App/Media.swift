import AppKit
import SwiftUI

final class Media: ObservableObject {
    static let shared = Media()
    struct Track: Equatable { var key = "", title = "", artist = "", album = "", bundle = "" }
    @Published var track: Track?
    @Published var playing = false
    @Published var duration = 0.0
    @Published var art: NSImage?
    @Published var tint = Theme.accent
    /// What the waves and the song line are drawn in: the accent, or the color of the cover for those who switched that on.
    var shade: Color { Prefs.shared.look.coverGlow ? tint : Theme.accent }
    private var elapsed = 0.0, stamp = Date(), speed = 0.0
    private var proc: Process?, buffer = Data(), stopping = false, failures = 0

    var position: Double {
        let p = elapsed + (playing ? Date().timeIntervalSince(stamp) * (speed == 0 ? 1 : speed) : 0)
        return duration > 0 ? min(max(0, p), duration) : max(0, p)
    }
    var appIcon: NSImage? {
        guard let b = track?.bundle, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b) else { return nil }
        return NSWorkspace.shared.icon(forFile: u.path)
    }

    func start() {
        guard let res = Bundle.main.resourceURL, let fw = Bundle.main.privateFrameworksURL else { return }
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [res.appendingPathComponent("onsetmedia.pl").path, fw.appendingPathComponent("libonsetmedia.dylib").path]
        let out = Pipe(); p.standardOutput = out; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.consume(d) }
        }
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, !self.stopping else { return }
                self.failures += 1; self.buffer = Data()
                if self.failures < 6 { DispatchQueue.main.asyncAfter(deadline: .now() + Double(self.failures) * 2) { if !self.stopping { self.start() } } }
            }
        }
        try? p.run(); proc = p
    }
    /// Whether the helper that reads the current song is alive.
    var listening: Bool { proc?.isRunning == true }
    func stop() { stopping = true; proc?.terminate() }

    private func consume(_ d: Data) {
        buffer.append(d)
        while let nl = buffer.firstIndex(of: 10) {
            let line = Data(buffer[buffer.startIndex..<nl]); buffer = Data(buffer[(nl + 1)...])
            if let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any] { failures = 0; apply(o) }
        }
    }
    static let players = [("", "Any app"), ("com.spotify.client", "Spotify"), ("com.apple.Music", "Apple Music")]
    static func follows(_ bundle: String, only: String) -> Bool { only.isEmpty || bundle == only }
    private var last: [String: Any] = [:]
    func sourceChanged() { if !last.isEmpty { apply(last) } }
    func apply(_ o: [String: Any]) {
        last = o
        guard let title = o["title"] as? String, !title.isEmpty, Self.follows(o["bundle"] as? String ?? "", only: Prefs.shared.mediaFrom) else {
            withAnimation(Theme.spring) { track = nil; playing = false; art = nil }
            return
        }
        let t = Track(key: o["track"] as? String ?? title, title: title, artist: o["artist"] as? String ?? "",
                      album: o["album"] as? String ?? "", bundle: o["bundle"] as? String ?? "")
        let changed = t.key != track?.key
        elapsed = o["elapsedtime"] as? Double ?? 0
        stamp = (o["timestamp"] as? Double).map { Date(timeIntervalSince1970: $0) } ?? Date()
        speed = o["playbackrate"] as? Double ?? 1
        duration = o["duration"] as? Double ?? 0
        let isOn = o["playing"] as? Bool ?? false
        withAnimation(Theme.spring) {
            if t != track { track = t }
            if isOn != playing { playing = isOn }
            if let b = o["art"] as? String, let data = Data(base64Encoded: b), let img = NSImage(data: data) {
                art = img.compact(800); tint = img.vividColor() ?? Theme.accent
            } else if changed { art = nil; tint = Theme.accent }
        }
    }
    enum Command: Int32 { case toggle = 2, next = 4, previous = 5, shuffle = 6, repeats = 7, back15 = 12, ahead15 = 13 }
    func send(_ c: Command) { guard !Hush.on else { return }; _ = onset_media_command(c.rawValue) }
    func openPlayer() { if let b = track?.bundle, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b) { NSWorkspace.shared.openApplication(at: u, configuration: .init()) } }
    func seek(_ s: Double) { elapsed = s; stamp = Date(); if !Hush.on { onset_media_seek(s) }; objectWillChange.send() }
}

extension NSImage {
    /// The most saturated common color, lifted so it stays readable on black.
    func vividColor() -> Color? {
        let n = 24
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil),
              let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        guard let p = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var w = [Double](repeating: 0, count: 12), hs = w, ss = w
        for i in 0..<(n * n) {
            let col = NSColor(deviceRed: CGFloat(p[i * 4]) / 255, green: CGFloat(p[i * 4 + 1]) / 255, blue: CGFloat(p[i * 4 + 2]) / 255, alpha: 1)
            let h = Double(col.hueComponent), s = Double(col.saturationComponent), v = Double(col.brightnessComponent)
            let k = min(11, Int(h * 12)), weight = s * s * v
            w[k] += weight; hs[k] += h * weight; ss[k] += s * weight
        }
        guard let best = w.indices.max(by: { w[$0] < w[$1] }), w[best] > 4 else { return Color(white: 0.85) }
        return Color(hue: hs[best] / w[best], saturation: min(0.75, ss[best] / w[best]), brightness: 0.95)
    }
}
