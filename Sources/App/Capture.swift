import AppKit
import AVFoundation
import AVKit
import Carbon.HIToolbox
import ScreenCaptureKit
import SwiftUI
import Vision

/// Takes pictures of the screen, reads text from them and starts recordings.
final class Capture: ObservableObject {
    static let shared = Capture()
    enum Mode: String, CaseIterable { case shot, text, long, record, watch
        var title: String { ["shot": "Screenshot", "text": "Copy text", "long": "Scrolling page", "record": "Record", "watch": "Watch"][rawValue]! }
        var symbol: String { ["shot": "camera.viewfinder", "text": "text.viewfinder", "long": "arrow.up.and.down.text.horizontal", "record": "record.circle", "watch": "eye"][rawValue]! } }
    @Published var mode = Mode.shot
    /// Drag start and end on the screen being used, measured from its top left.
    @Published var rect: CGRect?
    @Published var over: CGRect?
    @Published var pointer = CGPoint.zero
    private var panels: [KeyPanel] = [], frozen: [CGDirectDisplayID: CGImage] = [:], windows: [(id: CGWindowID, frame: CGRect, name: String)] = [], working = false, frontApp = ""
    fileprivate(set) var recent: [URL] = []

    static func allowed() -> Bool { if CGPreflightScreenCaptureAccess() { return true }; CGRequestScreenCaptureAccess(); Banner.shared.show("Allow Onset under Screen Recording, then try again", symbol: "lock"); return false }
    static func id(_ s: NSScreen) -> CGDirectDisplayID { s.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID ?? 0 }
    func begin(_ m: Mode) {
        guard Self.allowed() else { return }; if !panels.isEmpty { mode = m; return }; guard !working else { return }; working = true; mode = m
        frontApp = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
        let go = { Task { @MainActor in
            for s in NSScreen.screens { self.frozen[Self.id(s)] = await Self.picture(of: s, pointer: Tools.shared.tools.shotPointer) }
            let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
            self.windows = l.compactMap { w in guard w[kCGWindowLayer as String] as? Int == 0, let n = w[kCGWindowNumber as String] as? CGWindowID, let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b), r.width > 60, r.height > 40 else { return nil }; return (n, r, w[kCGWindowOwnerName as String] as? String ?? "") }
            self.working = false; self.open()
        } }
        let d = Tools.shared.tools.shotDelay; if d > 0 { for i in 0..<d { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i)) { Banner.shared.show("\(d - i)", symbol: "timer") } }; DispatchQueue.main.asyncAfter(deadline: .now() + Double(d)) { Banner.shared.hide(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { _ = go() } } } else { _ = go() }
    }
    static func picture(of s: NSScreen, pointer: Bool) async -> CGImage? {
        guard let c = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true), let d = c.displays.first(where: { $0.displayID == id(s) }) else { return nil }
        let mine = Tools.shared.tools.shotMine ? c.applications.filter { $0.processID == getpid() } : [], g = SCStreamConfiguration(); g.width = Int(s.frame.width * s.backingScaleFactor); g.height = Int(s.frame.height * s.backingScaleFactor); g.showsCursor = pointer; g.captureResolution = .best
        return try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: d, excludingApplications: mine, exceptingWindows: []), configuration: g)
    }
    private func open() {
        for s in NSScreen.screens {
            let p = KeyPanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); p.isOpaque = true; p.level = .screenSaver; p.isReleasedWhenClosed = false; p.hasShadow = false; p.acceptsMouseMovedEvents = true; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]; p.animationBehavior = .none
            let v = SelectView(frame: NSRect(origin: .zero, size: s.frame.size)); v.screen = s; v.picture = frozen[Self.id(s)]; v.autoresizingMask = [.width, .height]; let h = NSHostingView(rootView: SelectBar(screen: s)); h.frame = v.bounds; h.autoresizingMask = [.width, .height]; let holder = NSView(frame: v.bounds); holder.addSubview(v); holder.addSubview(PassThrough.wrap(h)); p.contentView = holder
            p.onKey = { [weak self] e in self?.key(e, s) ?? false }; p.setFrame(s.frame, display: true); p.orderFrontRegardless(); panels.append(p); if s.frame.contains(NSEvent.mouseLocation) { p.makeKey() }
        }
        NSCursor.crosshair.push()
    }
    func cancel() { guard !panels.isEmpty else { return }; NSCursor.pop(); panels.forEach { $0.orderOut(nil) }; panels = []; frozen = [:]; windows = []; rect = nil; over = nil }
    private func key(_ e: NSEvent, _ s: NSScreen) -> Bool {
        switch Int(e.keyCode) {
        case kVK_Escape: cancel()
        case kVK_Return: finish(CGRect(origin: .zero, size: s.frame.size), s, window: nil)
        case kVK_Tab: let a = Mode.allCases; mode = a[(a.firstIndex(of: mode)! + 1) % a.count]
        case kVK_ANSI_L: let l = Tools.shared.tools.shotLast; if l.count == 4 { finish(CGRect(x: l[0], y: l[1], width: l[2], height: l[3]).intersection(CGRect(origin: .zero, size: s.frame.size)), s, window: nil) }
        default: return true
        }
        return true
    }
    /// The window under a point, both measured from the top left of a screen.
    fileprivate func window(at p: CGPoint, _ s: NSScreen) -> (id: CGWindowID, frame: CGRect)? { let o = AX.flip(s.frame).origin, g = CGPoint(x: p.x + o.x, y: p.y + o.y); return windows.first { $0.frame.contains(g) }.map { ($0.id, $0.frame.offsetBy(dx: -o.x, dy: -o.y)) } }
    fileprivate func finish(_ r: CGRect, _ s: NSScreen, window: CGWindowID?) {
        guard !r.isNull, r.width > 3, r.height > 3 else { return }; let pic = frozen[Self.id(s)], m = mode; cancel(); if window == nil { Tools.shared.tools.shotLast = [r.minX, r.minY, r.width, r.height] }
        if m == .record { Recorder.shared.start(screen: s, area: r, window: window); return }; if m == .watch { AreaWatch.shared.start(s, r); return }; if m == .long { LongShot.shared.start(screen: s, area: r); return }
        guard let pic else { Banner.shared.show("macOS didn't return a picture", symbol: "exclamationmark.triangle"); return }
        let k = CGFloat(pic.width) / s.frame.width; guard let c = pic.cropping(to: CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k).integral) else { return }
        if m == .text { Reader.copy(c); return }
        guard let window else { done(c, scale: k); return }
        // A window on its own keeps its rounded corners and nothing behind it.
        Task { @MainActor in
            if let x = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true), let w = x.windows.first(where: { $0.windowID == window }) { let g = SCStreamConfiguration(); g.width = Int(w.frame.width * k); g.height = Int(w.frame.height * k); g.showsCursor = false; g.ignoreShadowsSingleWindow = true; if let i = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: g) { self.done(i, scale: k); return } }
            self.done(c, scale: k)
        }
    }
    func whole() { guard Self.allowed(), let s = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }; frontApp = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""; Task { @MainActor in if let i = await Self.picture(of: s, pointer: Tools.shared.tools.shotPointer) { self.done(i, scale: s.backingScaleFactor) } } }

    // MARK: After the picture

    static func folder(_ p: String) -> URL { p.isEmpty ? FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0] : URL(fileURLWithPath: p, isDirectory: true) }
    static func png(_ i: CGImage, scale k: CGFloat) -> Data? { let r = NSBitmapImageRep(cgImage: i); r.size = NSSize(width: CGFloat(i.width) / k, height: CGFloat(i.height) / k); return r.representation(using: .png, properties: [:]) }
    static func half(_ i: CGImage) -> CGImage? { let w = i.width / 2, h = i.height / 2; guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }; c.interpolationQuality = .high; c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); return c.makeImage() }
    func save(_ i: CGImage, scale: CGFloat) -> URL? {
        let t = Tools.shared.tools, dir = Self.folder(t.shotFolder); guard let d = Self.png(i, scale: scale) else { return nil }
        let u = FinderHelp.free(NamePattern.fill(t.shotName, app: frontApp, number: t.shotNumber) + ".png", in: dir)
        do { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); try d.write(to: u) } catch { Banner.shared.show("The picture couldn't be saved in \(dir.lastPathComponent)", symbol: "exclamationmark.triangle"); return nil }
        Tools.shared.tools.shotNumber += 1; recent = Array(([u] + recent).prefix(20)); return u
    }
    static func toClipboard(_ i: CGImage, scale: CGFloat) { guard let d = png(i, scale: scale) else { return }; let b = NSPasteboard.general; b.clearContents(); b.setData(d, forType: .png) }
    func done(_ image: CGImage, scale: CGFloat) {
        let t = Tools.shared.tools, small = t.shotHalf && scale > 1 ? Self.half(image) : nil, i = small ?? image, k = small == nil ? scale : scale / 2
        Chime.shutter()
        if t.shotEdit { ShotEditor.open(i, scale: k); return }
        if t.shotCopy { Self.toClipboard(i, scale: k) }; let u = t.shotSave ? save(i, scale: k) : nil; if t.shotShelf, let u { Shelf.shared.add([u]) }
        if t.shotPreview > 0 { ShotPreview.shared.show(i, scale: k, file: u) }
    }
}
/// Lets clicks through where nothing is drawn.
private final class PassThrough: NSView {
    static func wrap(_ v: NSView) -> NSView { let p = PassThrough(frame: v.frame); p.autoresizingMask = [.width, .height]; p.addSubview(v); return p }
    override func hitTest(_ p: NSPoint) -> NSView? { let q = convert(p, from: superview); guard abs(q.x - bounds.midX) < 300, q.y > 24, q.y < 84 else { return nil }; return super.hitTest(p) }
}
private struct SelectBar: View {
    let screen: NSScreen
    @ObservedObject var c = Capture.shared
    var body: some View {
        VStack { Spacer(); HStack(spacing: 4) {
            ForEach(Capture.Mode.allCases, id: \.self) { m in Button { c.mode = m } label: { Label(m.title, systemImage: m.symbol).font(.system(size: 12, weight: c.mode == m ? .semibold : .regular)).padding(.horizontal, 10).padding(.vertical, 7).background(c.mode == m ? Theme.accent.opacity(0.35) : .clear, in: Capsule()).contentShape(Capsule()) }.buttonStyle(.plain) }
            Button { c.cancel() } label: { Image(systemName: "xmark").padding(8) }.buttonStyle(.plain).accessibilityLabel("Cancel")
        }.foregroundStyle(.white).padding(5).background(Color(white: 0.07).opacity(0.94), in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.14))).padding(.bottom, 34) }.frame(maxWidth: .infinity, maxHeight: .infinity).environment(\.colorScheme, .dark)
    }
}
/// Draws the still picture, the chosen area and a magnifier.
private final class SelectView: NSView {
    var screen: NSScreen!, picture: CGImage?
    private var from: CGPoint?, mouse: CGPoint?, area: CGRect?, win: (id: CGWindowID, frame: CGRect)?
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() { super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea); addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect], owner: self)) }
    private func at(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }
    override func mouseEntered(with e: NSEvent) { window?.makeKey() }
    override func mouseExited(with e: NSEvent) { mouse = nil; win = nil; needsDisplay = true }
    override func mouseMoved(with e: NSEvent) { let p = at(e); mouse = p; win = Capture.shared.window(at: p, screen); needsDisplay = true }
    override func mouseDown(with e: NSEvent) { from = at(e); area = nil }
    override func mouseDragged(with e: NSEvent) {
        guard let f = from else { return }; var p = at(e); mouse = p; p.x = min(max(0, p.x), bounds.maxX); p.y = min(max(0, p.y), bounds.maxY)
        if e.modifierFlags.contains(.shift) { let d = max(abs(p.x - f.x), abs(p.y - f.y)); p = CGPoint(x: f.x + (p.x < f.x ? -d : d), y: f.y + (p.y < f.y ? -d : d)) }
        let r = CGRect(x: min(f.x, p.x), y: min(f.y, p.y), width: abs(p.x - f.x), height: abs(p.y - f.y)); if r.width > 4 || r.height > 4 { area = r }; needsDisplay = true
    }
    override func mouseUp(with e: NSEvent) { defer { from = nil }; if let a = area { Capture.shared.finish(a, screen, window: nil) } else if let w = win { Capture.shared.finish(w.frame.intersection(bounds), screen, window: w.id) } }
    override func rightMouseDown(with e: NSEvent) { Capture.shared.cancel() }
    private func image(_ i: CGImage, _ r: CGRect, _ g: CGContext) { g.saveGState(); g.translateBy(x: r.minX, y: r.maxY); g.scaleBy(x: 1, y: -1); g.draw(i, in: CGRect(origin: .zero, size: r.size)); g.restoreGState() }
    override func draw(_ d: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        if let p = picture { image(p, bounds, g) } else { NSColor.black.setFill(); bounds.fill() }
        let hole = area ?? win?.frame.intersection(bounds); g.saveGState(); let path = CGMutablePath(); path.addRect(bounds); if let h = hole { path.addRect(h) }; g.addPath(path); g.setFillColor(CGColor(gray: 0, alpha: 0.42)); g.fillPath(using: .evenOdd); g.restoreGState()
        if let h = hole { Prefs.shared.look.accent.ns.setStroke(); let b = NSBezierPath(rect: h.insetBy(dx: -0.75, dy: -0.75)); b.lineWidth = 1.5; b.stroke(); tag("\(Int(h.width)) × \(Int(h.height))", CGPoint(x: h.minX, y: h.minY > 26 ? h.minY - 24 : h.minY + 6)) }
        guard let m = mouse, let p = picture else { return }
        let k = CGFloat(p.width) / bounds.width, n: CGFloat = 15, s: CGFloat = 120; var r = CGRect(x: m.x + 22, y: m.y + 22, width: s, height: s); if r.maxX > bounds.maxX { r.origin.x = m.x - 22 - s }; if r.maxY > bounds.maxY - 26 { r.origin.y = m.y - 22 - s }
        if let c = p.cropping(to: CGRect(x: (m.x * k).rounded() - 7, y: (m.y * k).rounded() - 7, width: n, height: n)) {
            g.saveGState(); NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14).addClip(); g.interpolationQuality = .none; NSColor.black.setFill(); r.fill(); image(c, r, g); let u = s / n; NSColor.white.withAlphaComponent(0.9).setStroke(); NSBezierPath(rect: CGRect(x: r.minX + 7 * u, y: r.minY + 7 * u, width: u, height: u)).stroke(); g.restoreGState(); NSColor.white.withAlphaComponent(0.5).setStroke(); NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14).stroke()
        }
    }
    private func tag(_ t: String, _ p: CGPoint) { let a: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.white], s = (t as NSString).size(withAttributes: a); NSColor.black.withAlphaComponent(0.75).setFill(); NSBezierPath(roundedRect: CGRect(x: p.x, y: p.y, width: s.width + 12, height: 19), xRadius: 5, yRadius: 5).fill(); (t as NSString).draw(at: CGPoint(x: p.x + 6, y: p.y + 2.5), withAttributes: a) }
}

// MARK: Text and colors

enum Reader {
    /// Reads text and codes on this Mac. Nothing is sent anywhere.
    static func read(_ i: CGImage, codes: Bool = true) -> (text: String, code: String?) {
        let t = VNRecognizeTextRequest(), q = VNDetectBarcodesRequest(); t.recognitionLevel = .accurate; t.usesLanguageCorrection = true; t.automaticallyDetectsLanguage = true
        try? VNImageRequestHandler(cgImage: i).perform(codes ? [t, q] : [t])
        return ((t.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n"), (q.results ?? []).compactMap(\.payloadStringValue).first)
    }
    static func copy(_ i: CGImage) {
        let p = Tools.shared.tools
        DispatchQueue.global(qos: .userInitiated).async {
            let r = read(i, codes: p.readQR), s = r.code ?? (p.oneLine ? r.text.replacingOccurrences(of: "\n", with: " ") : r.text)
            DispatchQueue.main.async {
                guard !s.isEmpty else { Banner.shared.show("No text found", symbol: "text.viewfinder"); return }
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string)
                if let c = r.code, let u = URL(string: c), ["http", "https"].contains(u.scheme?.lowercased()) { let a = NSAlert(); a.messageText = "Open this link?"; a.informativeText = c + "\n\nIt is also on the clipboard."; a.addButton(withTitle: "Open"); a.addButton(withTitle: "Not Now"); NSApp.activate(ignoringOtherApps: true); if a.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(u) } }
                else { Banner.shared.show(r.code != nil ? "Code copied" : "Copied \(s.split { $0.isWhitespace }.count) words", symbol: "text.viewfinder") }
            }
        }
    }
}
enum ColorPick {
    private static var sampler: NSColorSampler?
    static func start() { let s = NSColorSampler(); sampler = s; s.show { c in sampler = nil; guard let c = c?.usingColorSpace(.sRGB) else { return }; let t = Tools.shared.tools.color.text(Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent)); NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string); Banner.shared.show(t, symbol: "eyedropper") } }
}

// MARK: Scrolling pages

/// Scrolls a page and joins the pictures into one long one.
final class LongShot {
    static let shared = LongShot()
    private var stop = false, monitor: Any?
    static func rows(_ i: CGImage) -> [[Double]] {
        let w = 24, h = i.height; var b = [UInt8](repeating: 0, count: w * h); guard let c = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return [] }
        c.interpolationQuality = .medium; c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); return (0..<h).map { y in (1..<w - 2).map { Double(b[y * w + $0]) } } // the scroll bar at the edge is left out
    }
    static func join(_ l: [(CGImage, Int)], width w: Int, height h: Int, bottom: Int) -> CGImage? {
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        for (n, (i, y)) in l.enumerated() { let last = n == l.count - 1, part = last ? i : i.cropping(to: CGRect(x: 0, y: 0, width: i.width, height: i.height - bottom)) ?? i, skip = n == 0 ? 0 : max(0, l[n - 1].1 + i.height - bottom - y - 2); guard let p = part.cropping(to: CGRect(x: 0, y: skip, width: part.width, height: part.height - skip)) else { continue }; c.draw(p, in: CGRect(x: 0, y: h - y - skip - p.height, width: p.width, height: p.height)) }
        return c.makeImage()
    }
    func start(screen s: NSScreen, area r: CGRect) {
        stop = false; let o = AX.flip(s.frame).origin, mid = CGPoint(x: o.x + r.midX, y: o.y + r.midY), old = CGEvent(source: nil)?.location ?? mid; CGWarpMouseCursorPosition(mid)
        Banner.shared.show("Scrolling. Press Escape to finish early.", symbol: "arrow.down"); monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in if Int(e.keyCode) == kVK_Escape { self?.stop = true } }
        Task { @MainActor in
            defer { if let m = monitor { NSEvent.removeMonitor(m) }; monitor = nil; CGWarpMouseCursorPosition(old) }
            func shot() async -> CGImage? { guard let p = await Capture.picture(of: s, pointer: false) else { return nil }; let k = CGFloat(p.width) / s.frame.width; return p.cropping(to: CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k).integral) }
            guard let first = await shot() else { return }; var l = [(first, 0)], prev = Self.rows(first), edge: (top: Int, bottom: Int)?, y = 0, stuck = 0
            while !stop, l.count < 80, y < 60_000 {
                if let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -Int32(r.height * 0.55), wheel2: 0, wheel3: 0) { e.setIntegerValueField(.eventSourceUserData, value: Input.mark); e.post(tap: .cgSessionEventTap) }
                try? await Task.sleep(nanoseconds: 420_000_000); guard let n = await shot() else { break }; let rows = Self.rows(n); if edge == nil, rows != prev { edge = Stitch.still(prev, rows) }
                guard let d = Stitch.shift(prev, rows, top: edge?.top ?? 0, bottom: edge?.bottom ?? 0) else { Banner.shared.show("The page stopped lining up, so the picture ends here", symbol: "exclamationmark.triangle"); break }
                if d == 0 { stuck += 1; if stuck > 1 { break }; continue }; stuck = 0; y += d; l.append((n, y)); prev = rows
            }
            if let i = Self.join(l, width: first.width, height: y + first.height, bottom: edge?.bottom ?? 0) { Capture.shared.done(i, scale: s.backingScaleFactor) }
        }
    }
}

// MARK: The small preview and pinned pictures

final class ShotPreview: ObservableObject {
    static let shared = ShotPreview()
    @Published var image: CGImage?
    var scale: CGFloat = 2, file: URL?; private var panel: KeyPanel?, token = 0
    func show(_ i: CGImage, scale k: CGFloat, file f: URL?) {
        hide(); image = i; scale = k; file = f; let s = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame ?? .zero, p = KeyPanel.make(NSSize(width: 260, height: 200), ShotCard(), at: NSPoint(x: s.maxX - 280, y: s.minY + 20)); p.isMovableByWindowBackground = false; p.orderFrontRegardless(); panel = p; later(Tools.shared.tools.shotPreview)
    }
    func later(_ t: Double) { token += 1; let m = token; DispatchQueue.main.asyncAfter(deadline: .now() + t) { if self.token == m { self.hide() } } }
    func keep() { token += 1 }
    func hide() { token += 1; panel?.orderOut(nil); panel = nil; image = nil }
    /// A file to drag or share, made on the spot when the picture wasn't saved.
    func url() -> URL? { if let f = file { return f }; guard let i = image, let d = Capture.png(i, scale: scale) else { return nil }; let u = FileManager.default.temporaryDirectory.appendingPathComponent(NamePattern.fill("Screenshot {date} at {time}", app: "", number: 1) + ".png"); try? d.write(to: u); file = u; return u }
}
private struct ShotCard: View {
    @ObservedObject var s = ShotPreview.shared
    var body: some View {
        VStack(spacing: 8) {
            if let i = s.image { Image(decorative: i, scale: s.scale).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: 236, maxHeight: 136).clipShape(RoundedRectangle(cornerRadius: 8)).onDrag { s.keep(); return s.url().map { NSItemProvider(object: $0 as NSURL) } ?? NSItemProvider() }.onTapGesture { ShotEditor.open(i, scale: s.scale); s.hide() }.help("Click to mark up, or drag it somewhere") }
            HStack(spacing: 14) {
                b("Mark up", "pencil.tip.crop.circle") { if let i = s.image { ShotEditor.open(i, scale: s.scale) }; s.hide() }; b("Copy", "doc.on.doc") { if let i = s.image { Capture.toClipboard(i, scale: s.scale) }; s.hide() }; b("Pin on screen", "pin") { if let i = s.image { Pins.add(i, scale: s.scale) }; s.hide() }
                b("Copy text", "text.viewfinder") { if let i = s.image { Reader.copy(i) }; s.hide() }; b("Share", "square.and.arrow.up") { if let u = s.url() { s.keep(); Sharer.show(u) } }; if let f = s.file { b("Show in Finder", "folder") { NSWorkspace.shared.activateFileViewerSelecting([f]); s.hide() }; b("Delete", "trash") { try? FileManager.default.trashItem(at: f, resultingItemURL: nil); s.hide() } }; b("Close", "xmark") { s.hide() }
            }.font(.system(size: 13))
        }.padding(12).frame(width: 260, height: 200).modifier(PanelBack(corner: 16)).onHover { $0 ? s.keep() : s.later(3) }
    }
    private func b(_ t: String, _ i: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Image(systemName: i) }.buttonStyle(.plain).help(t).accessibilityLabel(t) }
}
enum Sharer { static func show(_ u: URL) { NSApp.activate(ignoringOtherApps: true); guard let v = NSApp.windows.first(where: { $0.isVisible && $0.frame.contains(NSEvent.mouseLocation) })?.contentView else { return }; let p = v.convert(v.window!.mouseLocationOutsideOfEventStream, from: nil); NSSharingServicePicker(items: [u]).show(relativeTo: NSRect(x: p.x, y: p.y, width: 1, height: 1), of: v, preferredEdge: .minY) } }
enum Pins {
    private static var all: [NSPanel] = []
    static func add(_ i: CGImage, scale: CGFloat) {
        let z = NSSize(width: CGFloat(i.width) / scale, height: CGFloat(i.height) / scale), k = min(1, 700 / max(z.width, z.height)), p = KeyPanel.make(NSSize(width: max(80, z.width * k), height: max(60, z.height * k)), Image(decorative: i, scale: scale).resizable().aspectRatio(contentMode: .fit)); p.level = .floating; p.styleMask.insert(.resizable); p.contentAspectRatio = z
        p.onKey = { [weak p] e in if Int(e.keyCode) == kVK_Escape { p?.orderOut(nil); all.removeAll { $0 === p }; return true }; return false }; all.append(p); p.makeKeyAndOrderFront(nil); Banner.shared.show("Pinned. Escape closes it.", symbol: "pin")
    }
}

// MARK: Marking up

struct Mark: Identifiable { enum Kind: String, CaseIterable { case arrow, line, box, oval, pen, marker, text, number, hide, spotlight, crop
        var symbol: String { ["arrow": "arrow.up.right", "line": "line.diagonal", "box": "rectangle", "oval": "oval", "pen": "scribble", "marker": "highlighter", "text": "character", "number": "1.circle", "hide": "checkerboard.rectangle", "spotlight": "flashlight.on.fill", "crop": "crop"][rawValue]! }
        var title: String { ["arrow": "Arrow", "line": "Line", "box": "Rectangle", "oval": "Oval", "pen": "Pen", "marker": "Highlighter", "text": "Text", "number": "Number", "hide": "Hide details", "spotlight": "Spotlight", "crop": "Crop"][rawValue]! } }
    let id = UUID(); let kind: Kind; var points: [CGPoint], color: RGB, size: Double, text = "", number = 0
    var rect: CGRect { guard let a = points.first, let b = points.last else { return .zero }; return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y)) } }
/// Where the user's own words go on a picture.
enum MarkSpot: String, Codable, CaseIterable, Identifiable { case topLeft, topRight, center, bottomLeft, bottomRight, tiled; var id: String { rawValue }
    var title: String { ["topLeft": "Top left", "topRight": "Top right", "center": "Middle", "bottomLeft": "Bottom left", "bottomRight": "Bottom right", "tiled": "All over"][rawValue]! } }
struct Watermark: Equatable { var on = false, text = "", spot = MarkSpot.bottomRight, pale = 0.55; var shown: Bool { on && !text.trimmingCharacters(in: .whitespaces).isEmpty } }
struct Backdrop: Equatable { var on = false, pad = 60.0, corner = 14.0, shadow = true, skin = Skin.presets[1].1 }
/// Draws a picture with its marks. The window and the saved file both use this, so they always match.
enum Painter {
    static func hidden(_ i: CGImage, _ r: CGRect) -> CGImage? {
        let q = r.integral.intersection(CGRect(x: 0, y: 0, width: i.width, height: i.height)); guard q.width > 1, q.height > 1, let c = i.cropping(to: q) else { return nil }
        // Averaging down to a few blocks throws the detail away for good, unlike a light blur.
        let n = max(1, Int(q.width / 18)), m = max(1, Int(q.height / 18)); guard let g = CGContext(data: nil, width: n, height: m, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }; g.interpolationQuality = .high; g.draw(c, in: CGRect(x: 0, y: 0, width: n, height: m)); return g.makeImage()
    }
    private static func put(_ i: CGImage, _ r: CGRect, _ g: CGContext) { g.saveGState(); g.translateBy(x: r.minX, y: r.maxY); g.scaleBy(x: 1, y: -1); g.draw(i, in: CGRect(origin: .zero, size: r.size)); g.restoreGState() }
    /// The context must already have its origin at the top left, in picture pixels.
    static func draw(_ base: CGImage, _ marks: [Mark], in g: CGContext) {
        let full = CGRect(x: 0, y: 0, width: base.width, height: base.height); put(base, full, g)
        for m in marks where m.kind == .hide { if let h = hidden(base, m.rect) { g.interpolationQuality = .none; put(h, m.rect.integral.intersection(full), g); g.interpolationQuality = .high } }
        let spots = marks.filter { $0.kind == .spotlight }; if !spots.isEmpty { g.saveGState(); g.beginTransparencyLayer(auxiliaryInfo: nil); g.setFillColor(CGColor(gray: 0, alpha: 0.6)); g.fill(full); g.setBlendMode(.clear); for s in spots { g.addPath(CGPath(roundedRect: s.rect, cornerWidth: min(10, s.rect.width / 2), cornerHeight: min(10, s.rect.height / 2), transform: nil)); g.fillPath() }; g.endTransparencyLayer(); g.restoreGState() }
        for m in marks {
            guard let a = m.points.first, let b = m.points.last else { continue }; let c = m.color.ns.cgColor; g.saveGState(); g.setStrokeColor(c); g.setFillColor(c); g.setLineWidth(m.size); g.setLineCap(.round); g.setLineJoin(.round)
            switch m.kind {
            case .line: g.move(to: a); g.addLine(to: b); g.strokePath()
            case .arrow:
                // The head's sides leave the tip 0.44 radians to either side of the line: cosine 0.9048, sine 0.4259.
                let l: CGFloat = max(0.001, hypot(b.x - a.x, b.y - a.y)), dx: CGFloat = (b.x - a.x) / l, dy: CGFloat = (b.y - a.y) / l, h: CGFloat = min(l, CGFloat(m.size) * 4.2)
                func back(_ far: CGFloat, _ side: CGFloat) -> CGPoint { CGPoint(x: b.x - (dx * far - dy * side), y: b.y - (dy * far + dx * side)) }
                if l > 2 { g.move(to: a); g.addLine(to: back(h * 0.8, 0)); g.strokePath(); g.move(to: b); g.addLine(to: back(h * 0.9048, h * 0.4259)); g.addLine(to: back(h * 0.9048, h * -0.4259)); g.closePath(); g.fillPath() }
            case .box: g.stroke(m.rect)
            case .oval: g.strokeEllipse(in: m.rect)
            case .pen, .marker: if m.kind == .marker { g.setBlendMode(.multiply); g.setLineWidth(m.size * 4); g.setAlpha(0.55) }; g.move(to: a); if m.points.count == 1 { g.addLine(to: CGPoint(x: a.x + 0.1, y: a.y)) }; for p in m.points.dropFirst() { g.addLine(to: p) }; g.strokePath()
            case .text: words(m.text, a, m.size * 5, m.color, g)
            case .number: let r = m.size * 3.2; g.fillEllipse(in: CGRect(x: a.x - r, y: a.y - r, width: r * 2, height: r * 2)); let s = "\(m.number)", f = r * 1.15, w = (s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: f, weight: .bold)]); words(s, CGPoint(x: a.x - w.width / 2, y: a.y - w.height / 2), f, m.color.luminance > 0.55 ? .black : .white, g)
            case .hide, .spotlight, .crop: break
            }
            g.restoreGState()
        }
    }
    private static func words(_ s: String, _ p: CGPoint, _ size: Double, _ c: RGB, _ g: CGContext) { let n = NSGraphicsContext(cgContext: g, flipped: true); NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = n; (s as NSString).draw(at: p, withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .bold), .foregroundColor: c.ns]); NSGraphicsContext.restoreGraphicsState() }
    /// Writes the words over a finished picture, light with a dark edge so they show on anything.
    static func stamp(_ i: CGImage, _ w: Watermark, scale: CGFloat) -> CGImage? {
        guard w.shown, let g = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return i }
        let z = CGSize(width: i.width, height: i.height); g.draw(i, in: CGRect(origin: .zero, size: z)); g.translateBy(x: 0, y: z.height); g.scaleBy(x: 1, y: -1); words(w, z, scale: scale, in: g); return g.makeImage()
    }
    /// The words themselves, in a space that counts from the top left.
    static func words(_ w: Watermark, _ z: CGSize, scale: CGFloat, in g: CGContext) {
        let size = max(11 * scale, min(z.width, z.height) * 0.04), shade = NSShadow(); shade.shadowColor = NSColor.black.withAlphaComponent(0.6); shade.shadowBlurRadius = size * 0.18; shade.shadowOffset = .zero
        let a: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: NSColor.white.withAlphaComponent(w.pale), .shadow: shade], s = w.text as NSString, t = s.size(withAttributes: a), m = size * 0.9
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true); defer { NSGraphicsContext.restoreGraphicsState() }
        switch w.spot {
        case .topLeft: s.draw(at: CGPoint(x: m, y: m), withAttributes: a)
        case .topRight: s.draw(at: CGPoint(x: z.width - t.width - m, y: m), withAttributes: a)
        case .center: s.draw(at: CGPoint(x: (z.width - t.width) / 2, y: (z.height - t.height) / 2), withAttributes: a)
        case .bottomLeft: s.draw(at: CGPoint(x: m, y: z.height - t.height - m), withAttributes: a)
        case .bottomRight: s.draw(at: CGPoint(x: z.width - t.width - m, y: z.height - t.height - m), withAttributes: a)
        case .tiled:
            g.translateBy(x: z.width / 2, y: z.height / 2); g.rotate(by: -.pi / 7); let far = hypot(z.width, z.height) / 2, step = CGSize(width: t.width + size * 3.5, height: t.height + size * 3.2); var y = -far, odd = false
            while y < far { var x = -far - (odd ? step.width / 2 : 0); while x < far { s.draw(at: CGPoint(x: x, y: y), withAttributes: a); x += step.width }; y += step.height; odd.toggle() }
        }
    }
    static func finish(_ base: CGImage, _ marks: [Mark], crop: CGRect?, back: Backdrop, scale: CGFloat) -> CGImage? {
        let full = CGRect(x: 0, y: 0, width: base.width, height: base.height), r = (crop ?? full).integral.intersection(full), pad = back.on ? CGFloat(back.pad) * scale : 0, w = Int(r.width + pad * 2), h = Int(r.height + pad * 2); guard w > 0, h > 0 else { return nil }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!, info = CGImageAlphaInfo.premultipliedLast.rawValue; guard let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info) else { return nil }; g.translateBy(x: 0, y: CGFloat(h)); g.scaleBy(x: 1, y: -1)
        guard back.on else { g.translateBy(x: -r.minX, y: -r.minY); draw(base, marks, in: g); return g.makeImage() }
        let p = back.skin.points; if let q = CGGradient(colorsSpace: space, colors: [back.skin.top.ns.cgColor, (back.skin.finish == .solid ? back.skin.top : back.skin.bottom).ns.cgColor] as CFArray, locations: nil) { g.drawLinearGradient(q, start: CGPoint(x: p.0.x * CGFloat(w), y: p.0.y * CGFloat(h)), end: CGPoint(x: p.1.x * CGFloat(w), y: p.1.y * CGFloat(h)), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
        guard let inner = finish(base, marks, crop: crop, back: Backdrop(), scale: scale) else { return nil }; let spot = CGRect(x: pad, y: pad, width: r.width, height: r.height), k = CGFloat(back.corner) * scale, shape = CGPath(roundedRect: spot, cornerWidth: min(k, spot.width / 2), cornerHeight: min(k, spot.height / 2), transform: nil)
        if back.shadow { g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 34 * scale, color: CGColor(gray: 0, alpha: 0.55)); g.addPath(shape); g.setFillColor(CGColor(gray: 0, alpha: 1)); g.fillPath(); g.restoreGState() }
        g.addPath(shape); g.clip(); put(inner, spot, g); return g.makeImage()
    }
}
final class ShotEditor: ObservableObject {
    let base: CGImage, scale: CGFloat
    @Published var marks: [Mark] = []; @Published var undone: [Mark] = []; @Published var crop: CGRect?; @Published var tool = Mark.Kind.arrow; @Published var color = RGB(hex: 0xff453a); @Published var size = 5.0; @Published var back = Backdrop(); @Published var water = Watermark(); @Published var typing: CGPoint?; @Published var words = ""
    private static var open: [NSWindow] = []
    init(_ i: CGImage, scale: CGFloat) { base = i; self.scale = scale; let t = Tools.shared.tools; water = Watermark(on: false, text: t.markText, spot: t.markSpot, pale: t.markPale) }
    static func open(_ i: CGImage, scale: CGFloat) {
        let e = ShotEditor(i, scale: scale), s = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1200, height: 800), w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: min(s.width * 0.85, max(820, CGFloat(i.width) / scale + 60)), height: min(s.height * 0.85, max(460, CGFloat(i.height) / scale + 150))), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        w.title = "Screenshot"; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.contentMinSize = NSSize(width: 760, height: 380); w.contentView = NSHostingView(rootView: EditorView(e: e) { [weak w] in w?.close() }); w.center(); open.removeAll { !$0.isVisible && !$0.isMiniaturized }; open.append(w); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
    var result: CGImage? {
        commit(); if water.shown { var t = Tools.shared.tools; t.markText = water.text; t.markSpot = water.spot; t.markPale = water.pale; if t != Tools.shared.tools { Tools.shared.tools = t } }
        return Painter.finish(base, marks, crop: crop, back: back, scale: scale).flatMap { Painter.stamp($0, water, scale: scale) }
    }
    func add(_ m: Mark) { marks.append(m); undone = [] }
    func undo() { if let m = marks.popLast() { undone.append(m) } else if crop != nil { crop = nil } }
    func redo() { if let m = undone.popLast() { marks.append(m) } }
    func commit() { if let p = typing, !words.isEmpty { add(Mark(kind: .text, points: [p], color: color, size: size * scale, text: words)) }; typing = nil; words = "" }
}
struct EditorView: View {
    @ObservedObject var e: ShotEditor; let close: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                ForEach(Mark.Kind.allCases, id: \.self) { k in Button { e.commit(); e.tool = k } label: { Image(systemName: k.symbol).frame(width: 28, height: 26).background(e.tool == k ? Color.accentColor.opacity(0.35) : .clear, in: RoundedRectangle(cornerRadius: 7)).contentShape(Rectangle()) }.buttonStyle(.plain).help(k.title).accessibilityLabel(k.title) }
                Divider().frame(height: 20).padding(.horizontal, 5); ForEach([0xff453a, 0xff9f0a, 0xffd60a, 0x32d74b, 0x5aa9ff, 0xbf5af2, 0xffffff, 0x000000], id: \.self) { h in Button { e.color = RGB(hex: h) } label: { Circle().fill(RGB(hex: h).color).frame(width: 16, height: 16).overlay(Circle().strokeBorder(.white.opacity(e.color == RGB(hex: h) ? 1 : 0.25), lineWidth: e.color == RGB(hex: h) ? 2 : 1)) }.buttonStyle(.plain).accessibilityLabel("Color") }
                Slider(value: $e.size, in: 2...16).frame(width: 80).controlSize(.small).padding(.leading, 6).accessibilityLabel("Size"); Spacer()
                Button { e.undo() } label: { Image(systemName: "arrow.uturn.backward") }.disabled(e.marks.isEmpty && e.crop == nil).keyboardShortcut("z").accessibilityLabel("Undo"); Button { e.redo() } label: { Image(systemName: "arrow.uturn.forward") }.disabled(e.undone.isEmpty).keyboardShortcut("z", modifiers: [.command, .shift]).accessibilityLabel("Redo")
            }.padding(.horizontal, 14).frame(height: 44)
            Divider()
            GeometryReader { g in let r = e.crop ?? CGRect(x: 0, y: 0, width: e.base.width, height: e.base.height), k = min((g.size.width - 40) / r.width, (g.size.height - 40) / r.height, 1 / e.scale * 1.5), z = CGSize(width: r.width * k, height: r.height * k)
                ZStack(alignment: .topLeading) { PaintView(e: e, k: k, shown: r).frame(width: z.width, height: z.height); if let p = e.typing { TextField("Type here", text: $e.words).textFieldStyle(.plain).font(.system(size: e.size * 5 * e.scale * k, weight: .bold)).foregroundStyle(e.color.color).frame(width: max(120, z.width - (p.x - r.minX) * k)).offset(x: (p.x - r.minX) * k, y: (p.y - r.minY) * k).onSubmit { e.commit() } } }
                    .clipShape(RoundedRectangle(cornerRadius: e.back.on ? e.back.corner * e.scale * k : 4)).shadow(color: .black.opacity(e.back.on && e.back.shadow ? 0.5 : 0), radius: 16, y: 6).padding(e.back.on ? min(60, e.back.pad * 0.4) : 0).background { if e.back.on { e.back.skin.gradient } }.position(x: g.size.width / 2, y: g.size.height / 2) }.background(Color(white: 0.08)).clipped()
            Divider()
            if e.water.on { HStack(spacing: 10) { TextField("Your name or site", text: $e.water.text).textFieldStyle(.roundedBorder).frame(width: 220); Picker("Place", selection: $e.water.spot) { ForEach(MarkSpot.allCases) { Text($0.title).tag($0) } }.labelsHidden().fixedSize(); Slider(value: $e.water.pale, in: 0.15...1).frame(width: 110).accessibilityLabel("Strength"); Text("\(Int(e.water.pale * 100))%").foregroundStyle(.secondary).monospacedDigit(); Spacer() }.controlSize(.small).padding(.horizontal, 14).frame(height: 38); Divider() }
            HStack(spacing: 10) {
                Toggle("Watermark", isOn: $e.water.on).toggleStyle(.checkbox)
                Toggle("Background", isOn: $e.back.on).toggleStyle(.checkbox)
                if e.back.on { ForEach(Skin.presets.prefix(6), id: \.0) { n, s in Button { e.back.skin = s } label: { RoundedRectangle(cornerRadius: 5).fill(s.gradient).frame(width: 24, height: 18).overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(e.back.skin == s ? 0.9 : 0.2))) }.buttonStyle(.plain).help(n).accessibilityLabel(n) }; Slider(value: $e.back.pad, in: 16...160).frame(width: 90).accessibilityLabel("Padding"); Slider(value: $e.back.corner, in: 0...40).frame(width: 70).accessibilityLabel("Corners") }
                Spacer(); Button("Pin") { if let i = e.result { Pins.add(i, scale: e.scale); close() } }; Button("Copy") { if let i = e.result { Capture.toClipboard(i, scale: e.scale); Banner.shared.show("Copied", symbol: "doc.on.doc"); close() } }.keyboardShortcut("c"); Button("Save") { if let i = e.result, let u = Capture.shared.save(i, scale: e.scale) { Banner.shared.show("Saved in \(u.deletingLastPathComponent().lastPathComponent)", symbol: "checkmark.circle"); close() } }.keyboardShortcut("s").buttonStyle(.borderedProminent)
            }.controlSize(.small).padding(.horizontal, 14).frame(height: 44)
        }
    }
}
private struct PaintView: NSViewRepresentable {
    @ObservedObject var e: ShotEditor; let k: CGFloat, shown: CGRect
    final class Paper: NSView {
        var e: ShotEditor!, k: CGFloat = 1, shown = CGRect.zero, now: Mark?
        override var isFlipped: Bool { true }
        private func at(_ v: NSEvent) -> CGPoint { let p = convert(v.locationInWindow, from: nil); return CGPoint(x: p.x / k + shown.minX, y: p.y / k + shown.minY) }
        override func mouseDown(with v: NSEvent) { e.commit(); let p = at(v); if e.tool == .text { e.typing = p; return }; now = Mark(kind: e.tool, points: [p], color: e.color, size: e.size * e.scale, number: e.marks.filter { $0.kind == .number }.count + 1); if e.tool == .number { e.add(now!); now = nil }; needsDisplay = true }
        override func mouseDragged(with v: NSEvent) { guard var m = now else { return }; var p = at(v); if m.kind == .pen || m.kind == .marker { m.points.append(p) } else { let a = m.points[0]; if v.modifierFlags.contains(.shift) { if m.kind == .arrow || m.kind == .line { if abs(p.x - a.x) > abs(p.y - a.y) { p.y = a.y } else { p.x = a.x } } else { let d = max(abs(p.x - a.x), abs(p.y - a.y)); p = CGPoint(x: a.x + (p.x < a.x ? -d : d), y: a.y + (p.y < a.y ? -d : d)) } }; m.points = [a, p] }; now = m; needsDisplay = true }
        override func mouseUp(with v: NSEvent) { guard let m = now else { return }; now = nil; if m.kind == .crop { let r = m.rect.intersection(shown); if r.width > 10, r.height > 10 { e.crop = r } } else if m.kind == .pen || m.kind == .marker || hypot(m.rect.width, m.rect.height) > 4 { e.add(m) }; needsDisplay = true }
        override func draw(_ d: NSRect) {
            guard let g = NSGraphicsContext.current?.cgContext else { return }; g.saveGState(); g.scaleBy(x: k, y: k); g.translateBy(x: -shown.minX, y: -shown.minY); g.interpolationQuality = .high; Painter.draw(e.base, e.marks + (now.map { [$0] } ?? []), in: g)
            if let m = now, m.kind == .crop { let p = CGMutablePath(); p.addRect(shown); p.addRect(m.rect); g.addPath(p); g.setFillColor(CGColor(gray: 0, alpha: 0.5)); g.fillPath(using: .evenOdd) }
            if e.water.shown { g.clip(to: shown); g.translateBy(x: shown.minX, y: shown.minY); Painter.words(e.water, shown.size, scale: e.scale, in: g) }; g.restoreGState()
        }
    }
    func makeNSView(context: Context) -> Paper { let p = Paper(); p.e = e; return p }
    func updateNSView(_ p: Paper, context: Context) { p.e = e; p.k = k; p.shown = shown; p.needsDisplay = true }
}

// MARK: Recording

/// Records the screen to a movie, with the Mac's sound and the microphone on tracks of their own.
final class Recorder: NSObject, ObservableObject, SCStreamOutput, SCStreamDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    static let shared = Recorder()
    @Published private(set) var began: Date?
    @Published private(set) var paused = false
    private var restingSince: Date?
    private var stream: SCStream?, writer: AVAssetWriter?, video: AVAssetWriterInput?, sound: AVAssetWriterInput?, voice: AVAssetWriterInput?, mic: AVCaptureSession?, url: URL?, item: NSStatusItem?, tick: Timer?, opened = false, busy = false
    /// Clicks in each recording made since Onset opened.
    private(set) var clicks: [URL: [AutoZoom.Click]] = [:]
    private var watch: Any?, first = CMTime.zero, noted: [AutoZoom.Click] = [], frame = CGRect.zero
    private let q = DispatchQueue(label: "app.cove.recorder", qos: .userInitiated); private var hold = false, gap = CMTime.zero, stoppedAt: CMTime?, last = CMTime.zero
    var on: Bool { began != nil }
    func toggle() { on ? stop() : Capture.shared.begin(.record) }
    func start(screen s: NSScreen, area: CGRect, window: CGWindowID?) {
        guard !on, !busy else { return }; busy = true; let t = Tools.shared.tools
        for i in 0..<max(0, t.recCount) { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i)) { Banner.shared.show("\(t.recCount - i)", symbol: "record.circle") } }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(max(0, t.recCount))) { Banner.shared.hide(); Task { @MainActor in
            if t.recMic, !(await AVCaptureDevice.requestAccess(for: .audio)) { Banner.shared.show("Recording without the microphone. Allow it in Privacy settings.", symbol: "mic.slash") }
            do { try await self.run(s, area, window, t) } catch { self.mic?.stopRunning(); self.writer?.cancelWriting(); self.clean(); Banner.shared.show("Recording couldn't start: \(error.localizedDescription)", symbol: "exclamationmark.triangle") }; self.busy = false
        } }
    }
    @MainActor private func run(_ s: NSScreen, _ area: CGRect, _ window: CGWindowID?, _ t: ToolPrefs) async throws {
        let c = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true), g = SCStreamConfiguration(), k = s.backingScaleFactor, f: SCContentFilter; var z = area.size
        if let window, let w = c.windows.first(where: { $0.windowID == window }) { f = SCContentFilter(desktopIndependentWindow: w); z = w.frame.size }
        else { guard let d = c.displays.first(where: { $0.displayID == Capture.id(s) }) else { throw CocoaError(.featureUnsupported) }; f = SCContentFilter(display: d, excludingApplications: c.applications.filter { $0.processID == getpid() }, exceptingWindows: []); g.sourceRect = area }
        // Video sizes must be even, and the encoder stops at 4096 points across.
        let m = min(k, 4096 / max(z.width, z.height)); g.width = max(2, Int(z.width * m) / 2 * 2); g.height = max(2, Int(z.height * m) / 2 * 2); g.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(t.recFPS)); g.showsCursor = t.recPointer; g.capturesAudio = t.recSound; g.excludesCurrentProcessAudio = true; g.sampleRate = 48000; g.channelCount = 2; g.queueDepth = 6; g.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        let dir = Capture.folder(t.recFolder.isEmpty ? FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0].path : t.recFolder); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); let u = FinderHelp.free(NamePattern.fill("Recording {date} at {time}", app: "", number: 1) + ".mp4", in: dir)
        let w = try AVAssetWriter(outputURL: u, fileType: .mp4), aac: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192_000]
        let v = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: g.width, AVVideoHeightKey: g.height, AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: min(40_000_000, g.width * g.height * 5), AVVideoExpectedSourceFrameRateKey: t.recFPS, AVVideoMaxKeyFrameIntervalKey: t.recFPS * 2]]); v.expectsMediaDataInRealTime = true; w.add(v); video = v
        if t.recSound { let a = AVAssetWriterInput(mediaType: .audio, outputSettings: aac); a.expectsMediaDataInRealTime = true; w.add(a); sound = a }
        if t.recMic, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized, let d = AVCaptureDevice.default(for: .audio), let i = try? AVCaptureDeviceInput(device: d) { let n = AVCaptureSession(), o = AVCaptureAudioDataOutput(); if n.canAddInput(i), n.canAddOutput(o) { n.addInput(i); n.addOutput(o); o.setSampleBufferDelegate(self, queue: q); let a = AVAssetWriterInput(mediaType: .audio, outputSettings: aac); a.expectsMediaDataInRealTime = true; w.add(a); voice = a; mic = n } }
        guard w.startWriting() else { throw w.error ?? CocoaError(.fileWriteUnknown) }; writer = w; url = u; opened = false; hold = false; gap = .zero; stoppedAt = nil
        let x = SCStream(filter: f, configuration: g, delegate: self); try x.addStreamOutput(self, type: .screen, sampleHandlerQueue: q); if t.recSound { try x.addStreamOutput(self, type: .audio, sampleHandlerQueue: q) }; stream = x; try await x.startCapture(); if let m = mic { q.async { m.startRunning() } }
        noted = []; let top = AX.flip(s.frame).origin; frame = CGRect(x: top.x + area.minX, y: top.y + area.minY, width: area.width, height: area.height); if let window, let w = c.windows.first(where: { $0.windowID == window }) { frame = w.frame }
        if t.recZoom { watch = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            guard let self, let p = CGEvent(source: nil)?.location, self.frame.contains(p) else { return }; let at = CMClockGetTime(CMClockGetHostTimeClock()), x = (p.x - self.frame.minX) / self.frame.width, y = (p.y - self.frame.minY) / self.frame.height
            self.q.async { if self.opened, !self.hold { self.noted.append(.init(at: (at - self.first - self.gap).seconds, x: x, y: y)) } }
        } }
        began = Date(); paused = false; restingSince = nil; let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength); i.button?.target = self; i.button?.action = #selector(clicked); i.button?.sendAction(on: [.leftMouseUp, .rightMouseUp]); i.button?.toolTip = "Click to stop. Right-click to pause."; item = i; tick = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.title() }; title()
    }
    private func title() { guard let b = began else { return }; item?.button?.title = (paused ? "❚❚ " : "● ") + Countdown.clock((restingSince ?? Date()).timeIntervalSince(b).rounded(.down)) }
    @objc private func clicked() { if NSApp.currentEvent?.type == .rightMouseUp { pause() } else { stop() } }
    func pause() { guard on else { return }; paused.toggle(); let p = paused; if p { restingSince = Date() } else if let r = restingSince { began = began?.addingTimeInterval(Date().timeIntervalSince(r)); restingSince = nil }; q.async { self.hold = p; if p { self.stoppedAt = self.last } }; title() }
    /// Moves a sample earlier by the time spent paused, so pauses leave no gap.
    private func shift(_ b: CMSampleBuffer) -> CMSampleBuffer? {
        guard gap != .zero else { return b }; var n = 0; CMSampleBufferGetSampleTimingInfoArray(b, entryCount: 0, arrayToFill: nil, entriesNeededOut: &n); var t = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: n); CMSampleBufferGetSampleTimingInfoArray(b, entryCount: n, arrayToFill: &t, entriesNeededOut: nil)
        for i in t.indices { t[i].presentationTimeStamp = t[i].presentationTimeStamp - gap; if t[i].decodeTimeStamp.isValid { t[i].decodeTimeStamp = t[i].decodeTimeStamp - gap } }; var o: CMSampleBuffer?; CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: b, sampleTimingEntryCount: n, sampleTimingArray: &t, sampleBufferOut: &o); return o
    }
    private func write(_ b: CMSampleBuffer, _ i: AVAssetWriterInput?, picture: Bool) {
        guard let w = writer, w.status == .writing, CMSampleBufferDataIsReady(b) else { return }; let t = b.presentationTimeStamp; if hold { return }
        if let s = stoppedAt { guard picture else { return }; gap = gap + (t - s); stoppedAt = nil }
        guard let c = shift(b) else { return }; if !opened { guard picture else { return }; w.startSession(atSourceTime: c.presentationTimeStamp); opened = true; first = c.presentationTimeStamp }
        if let i, i.isReadyForMoreMediaData { i.append(c); if picture { last = t } }
    }
    func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of type: SCStreamOutputType) {
        if type == .screen { guard let a = (CMSampleBufferGetSampleAttachmentsArray(b, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first, let r = a[.status] as? Int, r == SCFrameStatus.complete.rawValue else { return }; write(b, video, picture: true) } else if type == .audio { write(b, sound, picture: false) }
    }
    func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) { write(b, voice, picture: false) }
    func stream(_ s: SCStream, didStopWithError e: Error) { DispatchQueue.main.async { if self.on { self.stop() } } }
    func stop(quitting: (() -> Void)? = nil) {
        guard on, !busy else { quitting?(); return }; busy = true; began = nil; tick?.invalidate(); if let w = watch { NSEvent.removeMonitor(w) }; watch = nil; if let i = item { NSStatusBar.system.removeStatusItem(i) }; item = nil; let s = stream, m = mic, w = writer, u = url
        Task { @MainActor in
            try? await s?.stopCapture(); m?.stopRunning(); q.sync { self.video?.markAsFinished(); self.sound?.markAsFinished(); self.voice?.markAsFinished() }
            if opened { await w?.finishWriting() } else { w?.cancelWriting() }; let ok = w?.status == .completed, why = w?.error?.localizedDescription; clean(); busy = false
            if let quitting { quitting(); return }
            guard ok, let u else { Banner.shared.show(why ?? "Nothing was recorded", symbol: "exclamationmark.triangle"); return }
            if !noted.isEmpty { clicks[u] = noted }
            Tools.shared.tools.recEdit ? ClipEditor.open(u) : NSWorkspace.shared.activateFileViewerSelecting([u])
        }
    }
    private func clean() { stream = nil; writer = nil; video = nil; sound = nil; voice = nil; mic = nil; url = nil; opened = false }
}
/// Trims a recording and saves it as a smaller movie or a GIF.
enum ClipEditor {
    private static var open: [NSWindow] = []
    static func open(_ u: URL) { let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 560), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false); w.title = u.lastPathComponent; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.contentView = NSHostingView(rootView: ClipEditorView(url: u) { [weak w] in w?.close() }); w.center(); open.removeAll { !$0.isVisible && !$0.isMiniaturized }; open.append(w); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil) }
}
private struct Player: NSViewRepresentable { let player: AVPlayer; let made: (AVPlayerView) -> Void
    func makeNSView(context: Context) -> AVPlayerView { let v = AVPlayerView(); v.player = player; v.controlsStyle = .inline; DispatchQueue.main.async { made(v) }; return v }; func updateNSView(_ v: AVPlayerView, context: Context) {} }
private struct ClipEditorView: View {
    let url: URL, close: () -> Void
    @State private var player: AVPlayer; @State private var view: AVPlayerView?; @State private var busy: String?; @State private var zoom = false
    private var clicks: [AutoZoom.Click] { Recorder.shared.clicks[url] ?? [] }
    init(url: URL, close: @escaping () -> Void) { self.url = url; self.close = close; _player = State(initialValue: AVPlayer(url: url)) }
    var body: some View {
        VStack(spacing: 0) { Player(player: player) { view = $0 }; HStack(spacing: 10) {
            Button("Trim") { if view?.canBeginTrimming == true { view?.beginTrimming { _ in } } }; if !clicks.isEmpty { Toggle("Zoom in on \(clicks.count == 1 ? "the click" : "\(clicks.count) clicks")", isOn: $zoom).toggleStyle(.checkbox).font(.system(size: 12)) }; if let b = busy { ProgressView().controlSize(.small); Text(b).font(.system(size: 12)).foregroundStyle(.secondary) }; Spacer()
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }; Button("Share") { Sharer.show(url) }; Button("Save as GIF") { save(gif: true) }; Button(zoom ? "Save with zoom" : "Save trimmed copy") { save(gif: false) }.buttonStyle(.borderedProminent)
        }.disabled(busy != nil).padding(12) }.onDisappear { player.pause() }
    }
    private func save(gif: Bool) {
        guard let i = player.currentItem else { return }; busy = gif ? "Making a GIF" : "Saving"; let a = i.reversePlaybackEndTime.isValid ? i.reversePlaybackEndTime : .zero, b = i.forwardPlaybackEndTime.isValid ? i.forwardPlaybackEndTime : i.duration, r = CMTimeRange(start: a, end: b), name = url.deletingPathExtension().lastPathComponent, dir = url.deletingLastPathComponent()
        Task { @MainActor in
            let out = FinderHelp.free(name + (gif ? ".gif" : zoom ? " zoomed.mp4" : " trimmed.mp4"), in: dir); let ok: Bool
            if zoom, !clicks.isEmpty {
                let part = gif ? FileManager.default.temporaryDirectory.appendingPathComponent("onset-zoom-\(UUID().uuidString).mp4") : out; var good = await AutoZoom.export(url, clicks, r, to: part)
                if gif { if good { good = await Self.gif(part, CMTimeRange(start: .zero, duration: r.duration), out) }; try? FileManager.default.removeItem(at: part) }; ok = good
            } else if gif { ok = await Self.gif(url, r, out) } else if let x = AVAssetExportSession(asset: AVURLAsset(url: url), presetName: AVAssetExportPresetPassthrough) { x.outputURL = out; x.outputFileType = .mp4; x.timeRange = r; await x.export(); ok = x.status == .completed } else { ok = false }
            busy = nil; if ok { NSWorkspace.shared.activateFileViewerSelecting([out]) } else { try? FileManager.default.removeItem(at: out); Banner.shared.show("That couldn't be saved", symbol: "exclamationmark.triangle") }
        }
    }
    static func gif(_ u: URL, _ r: CMTimeRange, _ out: URL, fps: Double = 12, width: CGFloat = 900) async -> Bool {
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: u)); g.maximumSize = CGSize(width: width, height: 0); g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 30); g.appliesPreferredTrackTransform = true
        let n = max(1, min(900, Int(r.duration.seconds * fps))); guard let d = CGImageDestinationCreateWithURL(out as CFURL, "com.compuserve.gif" as CFString, n, nil) else { return false }
        CGImageDestinationSetProperties(d, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary); let p = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: 1 / fps]] as CFDictionary; var got = 0
        for i in 0..<n { if let x = try? await g.image(at: r.start + CMTime(seconds: Double(i) / fps, preferredTimescale: 600)).image { CGImageDestinationAddImage(d, x, p); got += 1 } }
        return got > 0 && CGImageDestinationFinalize(d)
    }
}
