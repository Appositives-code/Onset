import AppKit
import AVFoundation
import CoreImage
import ScreenCaptureKit
import SwiftUI

/// Folders of the user's own that Onset reads, such as scripts and templates.
enum OwnFolder: String {
    case scripts = "Scripts", templates = "Templates"
    var url: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Onset").appendingPathComponent(rawValue) }
    func show() { try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true); NSWorkspace.shared.open(url) }
    /// Every visible file, by name.
    static func files(in u: URL) -> [URL] { ((try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: [.isRegularFileKey], options: .skipsHiddenFiles)) ?? []).filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending } }
}

// MARK: Scripts

/// Small programs of the user's own, run from the command bar. Onset only runs what is chosen there, and only from its Scripts folder.
enum Scripts {
    private static let shells = ["sh": "/bin/sh", "zsh": "/bin/zsh", "command": "/bin/zsh", "bash": "/bin/bash", "applescript": "/usr/bin/osascript", "scpt": "/usr/bin/osascript"], tools = ["py": "python3", "rb": "ruby", "js": "node", "swift": "swift", "pl": "perl"]
    /// What to start for a file, or nothing when it isn't a script.
    static func command(_ u: URL) -> (path: String, args: [String])? {
        let e = u.pathExtension.lowercased()
        if let s = shells[e] { return (s, [u.path]) }; if let t = tools[e] { return ("/usr/bin/env", [t, u.path]) }
        return e.isEmpty && FileManager.default.isExecutableFile(atPath: u.path) ? (u.path, []) : nil
    }
    static func name(_ u: URL) -> String { let n = u.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "[-_]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces); return n.prefix(1).uppercased() + n.dropFirst() }
    static func all(in d: URL = OwnFolder.scripts.url) -> [URL] { OwnFolder.files(in: d).filter { command($0) != nil } }
    /// Runs it and hands over the first line it wrote.
    static func result(_ u: URL) -> (ok: Bool, line: String, all: String) {
        guard let c = command(u) else { return (false, "That isn't a script", "") }
        let r = Onset.run(c.path, c.args), out = String(decoding: r.out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines), said = r.code == 0 ? out : r.err.trimmingCharacters(in: .whitespacesAndNewlines)
        return (r.code == 0, String((said.split(separator: "\n").first ?? (r.code == 0 ? "Done" : "It stopped with an error")).prefix(120)), out)
    }
    static func start(_ u: URL) {
        DispatchQueue.global(qos: .userInitiated).async { let r = result(u); DispatchQueue.main.async {
            if r.ok, Tools.shared.tools.scriptCopy, !r.all.isEmpty { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(r.all, forType: .string) }
            Banner.shared.show("\(name(u)): \(r.line)", symbol: r.ok ? "checkmark.circle" : "exclamationmark.triangle")
        } }
    }
    static var commands: [Command] { all().map { u in Command(id: "script:" + u.lastPathComponent, title: name(u), note: "Script", symbol: "terminal") { start(u) } } }
}

// MARK: New files

/// Documents that can be made in the front Finder window. Files in the Templates folder join the list.
enum Blank: String, CaseIterable {
    case text, markdown, rich, word, web, table, json, shell
    var title: String { ["text": "Text file", "markdown": "Markdown note", "rich": "Rich text document", "word": "Word document", "web": "Web page", "table": "Table (CSV)", "json": "JSON file", "shell": "Shell script"][rawValue]! }
    var symbol: String { ["text": "doc.plaintext", "markdown": "text.alignleft", "rich": "doc.richtext", "word": "doc.text", "web": "globe", "table": "tablecells", "json": "curlybraces", "shell": "terminal"][rawValue]! }
    var ext: String { ["text": "txt", "markdown": "md", "rich": "rtf", "word": "docx", "web": "html", "table": "csv", "json": "json", "shell": "sh"][rawValue]! }
    var data: Data {
        let empty = NSAttributedString(string: " ", attributes: [.font: NSFont.systemFont(ofSize: 12)]), all = NSRange(location: 0, length: 1)
        switch self {
        case .text, .table: return Data()
        case .markdown: return Data("# \n".utf8)
        case .rich: return (try? empty.data(from: all, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])) ?? Data()
        case .word: return (try? empty.data(from: all, documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])) ?? Data()
        case .web: return Data("<!doctype html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n<title>Untitled</title>\n</head>\n<body>\n\n</body>\n</html>\n".utf8)
        case .json: return Data("{\n\n}\n".utf8)
        case .shell: return Data("#!/bin/zsh\nset -e\n\n".utf8)
        }
    }
    func make() { FinderHelp.put(data, "Untitled." + ext) }
    static func copy(_ u: URL) { guard let d = try? Data(contentsOf: u) else { Banner.shared.show("That template can't be read", symbol: "exclamationmark.triangle"); return }; FinderHelp.put(d, u.lastPathComponent) }
    static var commands: [Command] { allCases.map { b in Command(id: "blank:" + b.rawValue, title: "New \(b.title.prefix(1).lowercased() == "w" || b == .json || b == .markdown ? b.title : b.title.lowercased())", note: "In the front Finder window", symbol: b.symbol) { b.make() } } + OwnFolder.files(in: OwnFolder.templates.url).map { u in Command(id: "blank:/" + u.lastPathComponent, title: "New \(u.deletingPathExtension().lastPathComponent)", note: "Template", symbol: "doc.on.doc") { copy(u) } } }
    /// A menu at the pointer with every kind.
    static func choose() {
        let m = NSMenu(); for b in allCases { m.addItem(Item(b.title, b.symbol) { b.make() }) }
        let own = OwnFolder.files(in: OwnFolder.templates.url); if !own.isEmpty { m.addItem(.separator()); for u in own { let i = Item(u.deletingPathExtension().lastPathComponent, "doc.on.doc") { copy(u) }; m.addItem(i) } }
        m.addItem(.separator()); m.addItem(Item("Add your own…", "folder") { OwnFolder.templates.show() }); m.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
    private final class Item: NSMenuItem {
        private let act: () -> Void
        init(_ t: String, _ s: String, _ a: @escaping () -> Void) { act = a; super.init(title: t, action: #selector(go), keyEquivalent: ""); target = self; image = NSImage(systemSymbolName: s, accessibilityDescription: nil) }
        required init(coder: NSCoder) { fatalError() }
        @objc private func go() { act() }
    }
}

// MARK: Chat downloads

/// Files that chat apps left in Downloads. macOS notes which app each download came from.
enum ChatFiles {
    private static let apps: [(String, [String])] = [("WhatsApp", ["whatsapp"]), ("Telegram", ["telegram"]), ("Signal", ["signal"]), ("Messages", ["mobilesms", "messages"]), ("Slack", ["slack"]), ("Discord", ["discord"]), ("Teams", ["microsoft.teams", "microsoft teams", "msteams"]), ("Messenger", ["facebook.archon", "messenger"]), ("WeChat", ["wechat", "xinwechat"]), ("LINE", ["naver.line"]), ("Viber", ["viber"]), ("Zoom", ["us.zoom", "zoom.us"])]
    static func app(agent: String?, bundle: String?, folder: String = "") -> String? {
        if folder == "Telegram Desktop" { return "Telegram" }; let words = [bundle, agent].compactMap { $0?.lowercased() }
        return apps.first { _, keys in keys.contains { k in words.contains { $0.contains(k) } } }?.0
    }
    struct Found { let url: URL, app: String, date: Date }
    static func find(in d: URL) -> [Found] {
        let fm = FileManager.default, keys: [URLResourceKey] = [.quarantinePropertiesKey, .addedToDirectoryDateKey, .contentModificationDateKey, .isDirectoryKey]
        return [d, d.appendingPathComponent("Telegram Desktop")].flatMap { f in ((try? fm.contentsOfDirectory(at: f, includingPropertiesForKeys: keys, options: .skipsHiddenFiles)) ?? []).compactMap { u -> Found? in
            guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isDirectory != true else { return nil }; let q = v.quarantineProperties
            guard let a = app(agent: q?[kLSQuarantineAgentNameKey as String] as? String, bundle: q?[kLSQuarantineAgentBundleIdentifierKey as String] as? String, folder: f == d ? "" : f.lastPathComponent) else { return nil }
            return Found(url: u, app: a, date: v.addedToDirectoryDate ?? v.contentModificationDate ?? Date())
        } }
    }
    /// Moves each file into a folder named after its app. Nothing is ever replaced.
    static func sort(in d: URL) -> Int {
        var n = 0; for f in find(in: d) { let to = d.appendingPathComponent("From chats").appendingPathComponent(f.app); try? FileManager.default.createDirectory(at: to, withIntermediateDirectories: true); if (try? FileManager.default.moveItem(at: f.url, to: FinderHelp.free(f.url.lastPathComponent, in: to))) != nil { n += 1 } }
        return n
    }
}

// MARK: Zoom on clicks

/// Follows the clicks in a recording: the picture moves in a moment before each one and back out afterwards.
enum AutoZoom {
    /// Where a click landed, from 0 to 1 and from the top left, and when.
    struct Click: Equatable { let at: Double, x: Double, y: Double }
    struct Look: Equatable { var scale = 1.0, x = 0.5, y = 0.5 }
    static let lead = 0.55, stay = 1.5, out = 0.7, near = 2.6
    /// Clicks close together share one move in.
    static func groups(_ c: [Click]) -> [[Click]] { c.sorted { $0.at < $1.at }.reduce(into: []) { r, k in if let l = r.last?.last, k.at - l.at < near { r[r.count - 1].append(k) } else { r.append([k]) } } }
    private static func ease(_ v: Double) -> Double { let t = min(1, max(0, v)); return t * t * (3 - 2 * t) }
    static func look(_ t: Double, _ g: [[Click]], deep: Double = 1.8) -> Look {
        guard let l = g.last(where: { t >= $0[0].at - lead }), let a = l.first, let z = l.last, t < z.at + stay + out else { return Look() }
        let k = min(ease((t - a.at + lead) / lead), 1 - ease((t - z.at - stay) / out)); var x = a.x, y = a.y
        for c in l.dropFirst() { let m = ease((t - c.at + 0.45) / 0.45); x += (c.x - x) * m; y += (c.y - y) * m }
        let s = 1 + (deep - 1) * k, edge = 0.5 / s; return Look(scale: s, x: min(1 - edge, max(edge, x)), y: min(1 - edge, max(edge, y)))
    }
    static func export(_ u: URL, _ c: [Click], _ r: CMTimeRange, to o: URL) async -> Bool {
        let a = AVURLAsset(url: u), g = groups(c); guard let x = AVAssetExportSession(asset: a, presetName: AVAssetExportPresetHighestQuality) else { return false }
        guard let v = try? await AVMutableVideoComposition.videoComposition(with: a, applyingCIFiltersWithHandler: { q in
            let l = look(q.compositionTime.seconds, g), e = q.sourceImage.extent; guard l.scale > 1.001 else { q.finish(with: q.sourceImage, context: nil); return }
            // Core Image counts from the bottom.
            let t = CGAffineTransform(translationX: e.midX, y: e.midY).scaledBy(x: l.scale, y: l.scale).translatedBy(x: -(e.minX + e.width * l.x), y: -(e.minY + e.height * (1 - l.y)))
            q.finish(with: q.sourceImage.clampedToExtent().transformed(by: t).cropped(to: e), context: nil)
        }) else { return false }
        v.frameDuration = CMTime(value: 1, timescale: 30); x.videoComposition = v; x.outputURL = o; x.outputFileType = .mp4; x.timeRange = r; await x.export(); return x.status == .completed
    }
}

// MARK: Sound without a picture

/// Records the Mac's sound, the microphone or both to one sound file, each on a track of its own.
final class SoundTake: NSObject, ObservableObject, SCStreamOutput, SCStreamDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    static let shared = SoundTake()
    @Published private(set) var began: Date?
    private var stream: SCStream?, mic: AVCaptureSession?, item: NSStatusItem?, tick: Timer?, busy = false
    // These belong to the queue.
    private var writer: AVAssetWriter?, inner: AVAssetWriterInput?, voice: AVAssetWriterInput?, opened: CMTime?
    private let q = DispatchQueue(label: "app.cove.sound-take", qos: .userInitiated)
    func toggle() { began == nil ? start() : stop() }
    /// Opens the file. Kept apart so it can be checked without listening to anything.
    func open(_ u: URL, mac: Bool, mic: Bool) throws {
        let w = try AVAssetWriter(outputURL: u, fileType: .m4a); func track(_ n: Int) -> AVAssetWriterInput { let i = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: n, AVEncoderBitRateKey: n * 96_000]); i.expectsMediaDataInRealTime = true; w.add(i); return i }
        inner = mac ? track(2) : nil; voice = mic ? track(1) : nil; guard w.startWriting() else { throw w.error ?? CocoaError(.fileWriteUnknown) }; writer = w; opened = nil
    }
    func write(_ b: CMSampleBuffer, voice v: Bool) {
        guard let w = writer, w.status == .writing, CMSampleBufferDataIsReady(b), let i = v ? voice : inner else { return }
        if opened == nil { w.startSession(atSourceTime: b.presentationTimeStamp); opened = b.presentationTimeStamp }
        if let o = opened, b.presentationTimeStamp >= o, i.isReadyForMoreMediaData { i.append(b) }
    }
    func close() async -> URL? { guard let w = writer else { return nil }; inner?.markAsFinished(); voice?.markAsFinished(); if opened != nil { await w.finishWriting() } else { w.cancelWriting() }; writer = nil; inner = nil; voice = nil; return w.status == .completed ? w.outputURL : nil }
    private func start() {
        guard !busy, !Recorder.shared.on else { return }; busy = true; let t = Tools.shared.tools
        Task { @MainActor in
            defer { busy = false }; var talk = t.takeMic
            if talk, !(await AVCaptureDevice.requestAccess(for: .audio)) { talk = false; Banner.shared.show("Allow the microphone in Privacy settings", symbol: "mic.slash"); if !t.takeMac { return } }
            do {
                let d = Capture.folder(t.recFolder.isEmpty ? FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0].path : t.recFolder); try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
                let both = t.takeMac || !talk; try open(FinderHelp.free(NamePattern.fill("Sound {date} at {time}", app: "", number: 1) + ".m4a", in: d), mac: both, mic: talk)
                if both {
                    let c = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true); guard let s = c.displays.first else { throw CocoaError(.featureUnsupported) }
                    let g = SCStreamConfiguration(); g.width = 2; g.height = 2; g.minimumFrameInterval = CMTime(value: 1, timescale: 1); g.capturesAudio = true; g.sampleRate = 48000; g.channelCount = 2; g.excludesCurrentProcessAudio = true
                    let x = SCStream(filter: SCContentFilter(display: s, excludingWindows: []), configuration: g, delegate: self); try x.addStreamOutput(self, type: .audio, sampleHandlerQueue: q); try await x.startCapture(); stream = x
                }
                if talk, let m = AVCaptureDevice.default(for: .audio), let i = try? AVCaptureDeviceInput(device: m) { let n = AVCaptureSession(), o = AVCaptureAudioDataOutput(); if n.canAddInput(i), n.canAddOutput(o) { n.addInput(i); n.addOutput(o); o.setSampleBufferDelegate(self, queue: q); mic = n; q.async { n.startRunning() } } }
                began = Date(); let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength); i.button?.target = self; i.button?.action = #selector(clicked); i.button?.toolTip = "Click to stop recording sound"; item = i; title()
                tick = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.title() }
            } catch { try? await stream?.stopCapture(); stream = nil; _ = await close(); Banner.shared.show("Sound recording couldn't start: \(error.localizedDescription)", symbol: "exclamationmark.triangle") }
        }
    }
    private func title() { if let b = began { item?.button?.title = "◉ " + Countdown.clock(Date().timeIntervalSince(b).rounded(.down)) } }
    @objc private func clicked() { stop() }
    func stop(quitting: (() -> Void)? = nil) {
        guard began != nil, !busy else { quitting?(); return }; busy = true; began = nil; tick?.invalidate(); if let i = item { NSStatusBar.system.removeStatusItem(i) }; item = nil
        Task { @MainActor in
            try? await stream?.stopCapture(); mic?.stopRunning(); stream = nil; mic = nil; await withCheckedContinuation { c in q.async { c.resume() } }
            let u = await close(); busy = false; if let quitting { quitting(); return }
            if let u { NSWorkspace.shared.activateFileViewerSelecting([u]) } else { Banner.shared.show("Nothing was recorded", symbol: "exclamationmark.triangle") }
        }
    }
    func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of type: SCStreamOutputType) { if type == .audio { write(b, voice: false) } }
    func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) { write(b, voice: true) }
    func stream(_ s: SCStream, didStopWithError e: Error) { DispatchQueue.main.async { self.stop() } }
}

// MARK: Pinching with a mouse

/// Makes the trackpad's pinch out of turns of the wheel. macOS has no public way to do this, so the event's fields are filled in by number, and Command-plus is used instead unless this is chosen.
enum Pinch {
    private static var going = false, end: DispatchWorkItem?
    static func event(_ amount: Double, phase: Int64) -> CGEvent? {
        guard let e = CGEvent(source: nil), let kind = CGEventType(rawValue: 29), let sort = CGEventField(rawValue: 110), let size = CGEventField(rawValue: 113), let part = CGEventField(rawValue: 132) else { return nil }
        e.type = kind; e.setIntegerValueField(sort, value: 8); e.setDoubleValueField(size, value: amount); e.setIntegerValueField(part, value: phase); return e
    }
    static func turn(_ d: Double) {
        if !going { going = true; event(0, phase: 1)?.post(tap: .cghidEventTap) }; event(max(-0.3, min(0.3, d * 0.06)), phase: 2)?.post(tap: .cghidEventTap)
        end?.cancel(); let w = DispatchWorkItem { going = false; event(0, phase: 4)?.post(tap: .cghidEventTap) }; end = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: w)
    }
}
