import AppKit
import AVFoundation
import CoreText
import CryptoKit
import PDFKit
import UniformTypeIdentifiers
import Vision

struct ConvertPrefs: Codable, Equatable {
    enum Place: String, Codable, CaseIterable, Identifiable {
        case beside, downloads, desktop, chosen
        var id: String { rawValue }
        var title: String { ["beside": "Next to the original", "downloads": "Downloads", "desktop": "Desktop", "chosen": "Another folder"][rawValue]! }
    }
    var wheel = true, place = Place.beside, folder = ""
    var quality = 0.85, maxSize = 0.0, naming = "{name}", keepMetadata = false, dpi = 144.0
    var hevc = false, reveal = false, addToShelf = false
    var excluded: [String] = []
}

struct ConvertError: LocalizedError { let text: String; init(_ t: String) { text = t }; var errorDescription: String? { text } }

/// Something a file can be turned into.
struct Format: Identifiable, Equatable, Hashable {
    let id: String, title: String, ext: String, symbol: String
    init(_ id: String, _ title: String, _ symbol: String, ext: String? = nil) { self.id = id; self.title = title; self.symbol = symbol; self.ext = ext ?? id }
    static let all: [Format] = [
        .init("jpg", "JPEG", "photo"), .init("png", "PNG", "photo"), .init("heic", "HEIC", "photo"), .init("webp", "WebP", "photo"), .init("avif", "AVIF", "photo"), .init("tiff", "TIFF", "photo"), .init("bmp", "BMP", "photo"), .init("gif", "GIF", "square.stack"),
        .init("pdf", "PDF", "doc.richtext"), .init("docx", "Word", "doc.text"), .init("rtf", "Rich text", "doc.text"), .init("odt", "OpenDocument", "doc.text"), .init("html", "Web page", "globe"), .init("txt", "Plain text", "text.alignleft"),
        .init("srt", "SRT", "captions.bubble"), .init("vtt", "VTT", "captions.bubble"),
        .init("mp4", "MP4", "film"), .init("mov", "MOV", "film"), .init("webm", "WebM", "film"), .init("mkv", "MKV", "film"),
        .init("mp3", "MP3", "waveform"), .init("m4a", "M4A", "waveform"), .init("wav", "WAV", "waveform"), .init("aiff", "AIFF", "waveform"), .init("flac", "FLAC", "waveform"), .init("ogg", "Ogg", "waveform")]
    static func of(_ id: String) -> Format { all.first { $0.id == id }! }
}

enum FileKind: String {
    case image, pdf, document, subtitle, audio, video, other
    static func of(_ u: URL) -> FileKind {
        let e = u.pathExtension.lowercased()
        if ["srt", "vtt"].contains(e) { return .subtitle }
        if e == "pdf" { return .pdf }
        if ["txt", "md", "markdown", "rtf", "doc", "docx", "odt", "html", "htm", "webarchive", "csv", "log"].contains(e) { return .document }
        if ["mkv", "webm", "avi", "wmv", "flv"].contains(e) { return .video }
        if ["ogg", "opus", "wma"].contains(e) { return .audio }
        guard let t = UTType(filenameExtension: e) else { return .other }
        if t.conforms(to: .image) { return .image }
        if t.conforms(to: .audio) { return .audio }
        if t.conforms(to: .movie) || t.conforms(to: .video) { return .video }
        return .other
    }
    /// Formats macOS cannot open by itself.
    static func needsFFmpeg(_ u: URL) -> Bool { ["mkv", "webm", "avi", "wmv", "flv", "ogg", "opus", "wma"].contains(u.pathExtension.lowercased()) }
}

/// Edits offered beside plain conversion.
struct Tool: Identifiable, Equatable {
    enum Field: String { case seconds, end, speed, degrees, pages, pixels, crop }
    let id: String, title: String, symbol: String, kinds: [FileKind]
    var fields: [Field] = [], together = false, ffmpeg = false, minimum = 1
    static let all: [Tool] = [
        .init(id: "edit", title: "Crop and redact", symbol: "crop", kinds: [.image]),
        .init(id: "resize", title: "Resize", symbol: "arrow.up.left.and.arrow.down.right", kinds: [.image], fields: [.pixels]),
        .init(id: "rotate", title: "Rotate", symbol: "rotate.right", kinds: [.image, .pdf], fields: [.degrees]),
        .init(id: "frame", title: "Add a background", symbol: "photo.artframe", kinds: [.image]),
        .init(id: "cutout", title: "Remove background", symbol: "person.crop.rectangle", kinds: [.image]),
        .init(id: "collage", title: "Collage", symbol: "square.grid.2x2", kinds: [.image], together: true, minimum: 2),
        .init(id: "topdf", title: "Combine into a PDF", symbol: "doc.on.doc", kinds: [.image], together: true),
        .init(id: "ocr", title: "Read text", symbol: "text.viewfinder", kinds: [.image, .pdf]),
        .init(id: "strip", title: "Remove photo details", symbol: "eye.slash", kinds: [.image]),
        .init(id: "merge", title: "Merge PDFs", symbol: "doc.on.doc", kinds: [.pdf], together: true, minimum: 2),
        .init(id: "organize", title: "Organize pages", symbol: "square.grid.3x2", kinds: [.pdf]),
        .init(id: "split", title: "Split into pages", symbol: "square.split.2x1", kinds: [.pdf]),
        .init(id: "extract", title: "Extract pages", symbol: "doc.badge.plus", kinds: [.pdf], fields: [.pages]),
        .init(id: "compress", title: "Make smaller", symbol: "arrow.down.right.and.arrow.up.left", kinds: [.pdf, .video]),
        .init(id: "trim", title: "Trim", symbol: "scissors", kinds: [.audio, .video], fields: [.seconds, .end]),
        .init(id: "cut", title: "Split in two", symbol: "square.split.2x1", kinds: [.audio, .video], fields: [.seconds]),
        .init(id: "join", title: "Join", symbol: "link", kinds: [.audio, .video], together: true, minimum: 2),
        .init(id: "speed", title: "Change speed", symbol: "gauge.with.needle", kinds: [.audio, .video], fields: [.speed]),
        .init(id: "mute", title: "Remove sound", symbol: "speaker.slash", kinds: [.video]),
        .init(id: "still", title: "Save a frame", symbol: "camera", kinds: [.video], fields: [.seconds]),
        .init(id: "vcrop", title: "Crop video", symbol: "crop", kinds: [.video], fields: [.crop], ffmpeg: true),
        .init(id: "level", title: "Even out volume", symbol: "speaker.wave.2", kinds: [.audio]),
        .init(id: "mono", title: "Make mono", symbol: "1.circle", kinds: [.audio]),
        .init(id: "swap", title: "Swap left and right", symbol: "arrow.left.arrow.right", kinds: [.audio]),
        .init(id: "bleep", title: "Bleep a section", symbol: "exclamationmark.bubble", kinds: [.audio], fields: [.seconds, .end]),
        .init(id: "visual", title: "Sound to video", symbol: "waveform.path", kinds: [.audio], ffmpeg: true)]
    static func `for`(_ files: [URL]) -> [Tool] {
        let k = Set(files.map(FileKind.of)); guard !files.isEmpty else { return [] }
        return all.filter { t in k.allSatisfy(t.kinds.contains) && files.count >= t.minimum && (!t.ffmpeg || Engine.ffmpeg != nil) && (!["edit", "organize"].contains(t.id) || files.count == 1) }
    }
}
enum FileAction: String, CaseIterable, Identifiable {
    case reveal, copy, paths, duplicate, checksum, shelf
    var id: String { rawValue }
    var title: String { ["reveal": "Show in Finder", "copy": "Copy files", "paths": "Copy paths", "duplicate": "Duplicate", "checksum": "Copy checksum", "shelf": "Keep on shelf"][rawValue]! }
    var symbol: String { ["reveal": "folder", "copy": "doc.on.doc", "paths": "text.quote", "duplicate": "plus.square.on.square", "checksum": "number", "shelf": "tray.and.arrow.down"][rawValue]! }
}
struct ToolOptions { var seconds = 0.0, end = 10.0, speed = 1.5, degrees = 90.0, pages = "1", pixels = 1920.0, crop = "1280x720" }

/// Lets a running job be stopped, including any command line tool it started.
final class Cancel {
    private let lock = NSLock(); private var flag = false, proc: Process?
    var on: Bool { lock.lock(); defer { lock.unlock() }; return flag }
    func stop() { lock.lock(); flag = true; let p = proc; lock.unlock(); if p?.isRunning == true { p?.terminate() } }
    func check() throws { if on { throw ConvertError("Cancelled") } }
    fileprivate func hold(_ p: Process?) { lock.lock(); proc = p; lock.unlock() }
}

/// Converts and edits files on this Mac. It never changes the original and never replaces an existing file.
struct Engine {
    var prefs = ConvertPrefs(), cancel = Cancel()
    private static let gate = NSLock()
    private static let fm = FileManager.default

    static let ffmpeg: String? = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/opt/local/bin/ffmpeg"].first { FileManager.default.isExecutableFile(atPath: $0) }
    private static let writable = Set((CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? [])
    private static let imageTypes = ["jpg": "public.jpeg", "png": "public.png", "heic": "public.heic", "avif": "public.avif", "tiff": "public.tiff", "bmp": "com.microsoft.bmp", "gif": "com.compuserve.gif"]
    static func canWrite(_ f: Format) -> Bool {
        if f.id == "webp" { return ffmpeg != nil }
        return imageTypes[f.id].map(writable.contains) ?? true
    }

    // MARK: What is possible

    static func formats(for u: URL) -> [Format] {
        let more = ffmpeg != nil, e = u.pathExtension.lowercased()
        var ids: [String]
        switch FileKind.of(u) {
        case .image: ids = ["jpg", "png", "heic", "webp", "avif", "tiff", "bmp", "gif", "pdf", "txt"]
        case .pdf: ids = ["jpg", "png", "txt", "docx", "rtf", "html"]
        case .document: ids = ["pdf", "docx", "rtf", "odt", "html", "txt", "png"] + (["txt"].contains(e) ? ["srt", "vtt"] : [])
        case .subtitle: ids = ["srt", "vtt", "txt"]
        case .audio: ids = ["m4a", "wav", "aiff", "flac"] + (more ? ["mp3", "ogg"] : [])
        case .video: ids = ["mp4", "mov", "gif", "m4a", "wav"] + (more ? ["webm", "mkv", "mp3"] : [])
        case .other: ids = []
        }
        if FileKind.needsFFmpeg(u) && !more { ids = [] }
        let same = ["jpeg": "jpg", "tif": "tiff", "htm": "html", "aif": "aiff"][e] ?? e
        return ids.filter { $0 != same }.map(Format.of).filter(canWrite)
    }
    /// Formats every one of the files can become.
    static func formats(for files: [URL]) -> [Format] {
        guard let f = files.first else { return [] }
        return files.dropFirst().reduce(formats(for: f)) { have, u in let n = Set(formats(for: u)); return have.filter(n.contains) }
    }

    // MARK: Output files

    func folder(for u: URL) -> URL {
        let h = Self.fm.homeDirectoryForCurrentUser
        switch prefs.place {
        case .beside: return u.deletingLastPathComponent()
        case .downloads: return h.appendingPathComponent("Downloads")
        case .desktop: return h.appendingPathComponent("Desktop")
        case .chosen: return prefs.folder.isEmpty ? u.deletingLastPathComponent() : URL(fileURLWithPath: prefs.folder)
        }
    }
    func name(_ u: URL, _ ext: String, date: Date = Date()) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let stem = u.deletingPathExtension().lastPathComponent
        var n = prefs.naming.replacingOccurrences(of: "{date}", with: f.string(from: date)).replacingOccurrences(of: "{format}", with: ext.uppercased()).replacingOccurrences(of: "{name}", with: stem)
        n = n.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        while n.hasPrefix(".") { n.removeFirst() }
        return Self.short(n.isEmpty ? stem : n)
    }
    /// Disks count a name in bytes, and an accent or emoji takes several.
    static func short(_ s: String, _ limit: Int = 200) -> String { var n = s; while n.utf8.count > limit { n.removeLast() }; return n }
    /// Builds the file in a private folder, then moves it into place under a free name. A failed or cancelled job leaves nothing behind.
    func deliver(_ source: URL, suffix: String = "", ext: String, _ make: (URL) throws -> Void) throws -> URL {
        try cancel.check()
        let dir = folder(for: source); try Self.fm.createDirectory(at: dir, withIntermediateDirectories: true)
        guard Self.fm.isWritableFile(atPath: dir.path) else { throw ConvertError("Files can't be saved in \(dir.lastPathComponent)") }
        let tmp = Self.fm.temporaryDirectory.appendingPathComponent("onset-convert-\(UUID().uuidString)")
        try Self.fm.createDirectory(at: tmp, withIntermediateDirectories: true); defer { try? Self.fm.removeItem(at: tmp) }
        let part = tmp.appendingPathComponent("out." + ext); try make(part); try cancel.check()
        guard let size = (try? Self.fm.attributesOfItem(atPath: part.path))?[.size] as? Int, size > 0 else { throw ConvertError("Nothing was produced") }
        Self.gate.lock(); defer { Self.gate.unlock() }
        let stem = name(source, ext) + suffix
        var to = dir.appendingPathComponent(stem + "." + ext), i = 2
        while Self.fm.fileExists(atPath: to.path) { to = dir.appendingPathComponent("\(stem) \(i).\(ext)"); i += 1 }
        try Self.fm.moveItem(at: part, to: to); return to
    }
    private func tool(_ path: String, _ args: [String]) throws {
        try cancel.check()
        let p = Process(), e = Pipe(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
        p.standardError = e; p.standardOutput = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        try p.run(); cancel.hold(p); if cancel.on { p.terminate() }
        let d = e.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); cancel.hold(nil)
        try cancel.check()
        guard p.terminationStatus == 0 else { throw ConvertError(String(decoding: d, as: UTF8.self).split(separator: "\n").last.map { String($0.prefix(160)) } ?? "The file could not be converted") }
    }
    private func ffmpeg(_ args: [String]) throws {
        guard let f = Self.ffmpeg else { throw ConvertError("This needs FFmpeg, which isn't installed") }
        // Only local files: a playlist inside a downloaded file must not be able to reach the network.
        var a = ["-nostdin", "-hide_banner", "-loglevel", "error", "-y"]
        for (i, x) in args.enumerated() { if x == "-i", i + 1 < args.count { a += ["-protocol_whitelist", "file,pipe"] }; a.append(x) }
        try tool(f, a)
    }

    // MARK: Conversion

    func convert(_ u: URL, to f: Format) throws -> [URL] {
        guard Self.formats(for: u).contains(f) else { throw ConvertError("\(u.pathExtension.uppercased()) can't become \(f.title)") }
        switch FileKind.of(u) {
        case .image:
            if f.id == "txt" { return [try ocr(u)] }
            if f.id == "pdf" { return [try deliver(u, ext: "pdf") { try imagesToPDF([u], $0) }] }
            let (img, meta) = try load(u); let small = resized(img, max: prefs.maxSize)
            return [try deliver(u, ext: f.ext) { try write(small, f, $0, meta: prefs.keepMetadata ? meta : nil) }]
        case .pdf: return try convertPDF(u, f)
        case .document:
            switch f.id {
            case "pdf": return [try deliver(u, ext: "pdf") { try textToPDF(rich(u), $0) }]
            case "png":
                let tmp = Self.fm.temporaryDirectory.appendingPathComponent("onset-\(UUID().uuidString).pdf"); defer { try? Self.fm.removeItem(at: tmp) }
                try textToPDF(rich(u), tmp); return try pages(PDFDocument(url: tmp), from: u, f)
            case "srt", "vtt":
                let lines = try Self.text(u).components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                let cues = lines.enumerated().map { Cue(start: Double($0) * 3, end: Double($0) * 3 + 3, text: $1) }
                return [try deliver(u, ext: f.ext) { try Cue.write(cues, f.id).write(to: $0, atomically: true, encoding: .utf8) }]
            default:
                let md = ["md", "markdown", "csv", "log"].contains(u.pathExtension.lowercased())
                return [try deliver(u, ext: f.ext) { try tool("/usr/bin/textutil", (md ? ["-format", "txt"] : []) + ["-inputencoding", "UTF-8", "-encoding", "UTF-8", "-convert", f.ext, "-output", $0.path, u.path]) }]
            }
        case .subtitle:
            let cues = Cue.parse(try Self.text(u)); guard !cues.isEmpty else { throw ConvertError("No subtitles were found") }
            return [try deliver(u, ext: f.ext) { try Cue.write(cues, f.id).write(to: $0, atomically: true, encoding: .utf8) }]
        case .audio: return [try deliver(u, ext: f.ext) { try audio(u, f, $0) }]
        case .video:
            switch f.id {
            case "gif": return [try deliver(u, ext: "gif") { try gif(u, $0) }]
            case "m4a", "wav", "mp3": return [try deliver(u, ext: f.ext) { try audio(u, f, $0) }]
            case "webm": return [try deliver(u, ext: "webm") { try ffmpeg(["-i", u.path, "-c:v", "libvpx-vp9", "-crf", "\(crf)", "-b:v", "0", "-c:a", "libopus", $0.path]) }]
            case "mkv": return [try deliver(u, ext: "mkv") { try ffmpeg(["-i", u.path, "-c", "copy", $0.path]) }]
            default:
                if FileKind.needsFFmpeg(u) { return [try deliver(u, ext: f.ext) { try ffmpeg(["-i", u.path, "-c:v", "libx264", "-crf", "\(crf)", "-pix_fmt", "yuv420p", "-c:a", "aac", $0.path]) }] }
                return [try deliver(u, ext: f.ext) { try export(AVURLAsset(url: u), preset, f.id == "mov" ? .mov : .mp4, $0) }]
            }
        case .other: throw ConvertError("This kind of file isn't supported")
        }
    }
    private var crf: Int { Int(40 - prefs.quality * 22) }
    private var preset: String { prefs.hevc ? AVAssetExportPresetHEVCHighestQuality : prefs.quality < 0.5 ? AVAssetExportPresetMediumQuality : AVAssetExportPresetHighestQuality }
    static func text(_ u: URL) throws -> String {
        let d = try Data(contentsOf: u); guard d.count < 50_000_000 else { throw ConvertError("That text file is too large") }
        return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .utf16) ?? String(decoding: d, as: UTF8.self)
    }

    // MARK: Images

    static let limit = 120_000_000
    func load(_ u: URL) throws -> (CGImage, [CFString: Any]?) {
        if u.pathExtension.lowercased() == "svg" {
            guard let n = NSImage(contentsOf: u), n.size.width > 0, n.size.height > 0 else { throw ConvertError("The image could not be read") }
            let k = min(4, max(1, 2048 / max(n.size.width, n.size.height))), w = Int(n.size.width * k), h = Int(n.size.height * k)
            guard let c = Self.canvas(w, h) else { throw ConvertError("The image is too large") }
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
            n.draw(in: NSRect(x: 0, y: 0, width: w, height: h)); NSGraphicsContext.restoreGraphicsState()
            guard let i = c.makeImage() else { throw ConvertError("The image could not be read") }
            return (i, nil)
        }
        guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { throw ConvertError("The image could not be read") }
        guard w > 0, h > 0, w * h <= Self.limit else { throw ConvertError("The image is too large") }
        // Asking for a full-size thumbnail applies the camera's rotation.
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: max(w, h)]
        guard let i = CGImageSourceCreateThumbnailAtIndex(s, 0, o as CFDictionary) else { throw ConvertError("The image could not be read") }
        var meta = p; meta[kCGImagePropertyOrientation] = 1
        if var t = meta[kCGImagePropertyTIFFDictionary] as? [CFString: Any] { t[kCGImagePropertyTIFFOrientation] = 1; meta[kCGImagePropertyTIFFDictionary] = t }
        return (i, meta)
    }
    static func canvas(_ w: Int, _ h: Int) -> CGContext? {
        guard w > 0, h > 0, w * h <= limit else { return nil }
        return CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
    func resized(_ i: CGImage, max m: Double) -> CGImage {
        let big = Double(max(i.width, i.height)); guard m >= 1, big > m else { return i }
        let k = m / big, w = max(1, Int((Double(i.width) * k).rounded())), h = max(1, Int((Double(i.height) * k).rounded()))
        guard let c = Self.canvas(w, h) else { return i }
        c.interpolationQuality = .high; c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); return c.makeImage() ?? i
    }
    private func flat(_ i: CGImage) -> CGImage {
        guard ![.none, .noneSkipLast, .noneSkipFirst].contains(i.alphaInfo), let c = Self.canvas(i.width, i.height) else { return i }
        let r = CGRect(x: 0, y: 0, width: i.width, height: i.height)
        c.setFillColor(.white); c.fill(r); c.draw(i, in: r); return c.makeImage() ?? i
    }
    func write(_ i: CGImage, _ f: Format, _ to: URL, meta: [CFString: Any]? = nil) throws {
        if f.id == "webp" {
            let p = to.deletingLastPathComponent().appendingPathComponent("in.png"); try write(i, .of("png"), p)
            return try ffmpeg(["-i", p.path, "-c:v", "libwebp", "-quality", "\(Int(prefs.quality * 100))", to.path])
        }
        guard let t = Self.imageTypes[f.id], Self.writable.contains(t), let d = CGImageDestinationCreateWithURL(to as CFURL, t as CFString, 1, nil) else { throw ConvertError("This Mac can't write \(f.title)") }
        var o = meta ?? [:]; o[kCGImageDestinationLossyCompressionQuality] = prefs.quality
        CGImageDestinationAddImage(d, ["jpg", "bmp"].contains(f.id) ? flat(i) : i, o as CFDictionary)
        guard CGImageDestinationFinalize(d) else { throw ConvertError("The image could not be saved") }
    }
    /// The same kind of file as the original when this Mac can write it, otherwise PNG.
    private func sameKind(_ u: URL, alpha: Bool = false) -> Format {
        let e = u.pathExtension.lowercased(), id = e == "jpeg" ? "jpg" : e == "tif" ? "tiff" : e
        return !alpha && ["jpg", "png", "heic", "tiff"].contains(id) && Self.canWrite(.of(id)) ? .of(id) : .of("png")
    }
    func save(_ i: CGImage, like u: URL, _ suffix: String, alpha: Bool = false) throws -> URL { let f = sameKind(u, alpha: alpha); return try deliver(u, suffix: suffix, ext: f.ext) { try write(i, f, $0) } }
    func rotated(_ i: CGImage, _ degrees: Double) -> CGImage {
        let q = ((Int((degrees / 90).rounded()) % 4) + 4) % 4; guard q != 0 else { return i }
        let w = CGFloat(i.width), h = CGFloat(i.height), side = q % 2 == 1
        guard let c = Self.canvas(side ? i.height : i.width, side ? i.width : i.height) else { return i }
        c.translateBy(x: CGFloat(c.width) / 2, y: CGFloat(c.height) / 2); c.rotate(by: -CGFloat(q) * .pi / 2)
        c.draw(i, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h)); return c.makeImage() ?? i
    }
    /// Crops, then paints the redacted areas solid, so what was there is not in the saved file. Rectangles run from 0 to 1, from the top left.
    func edited(_ i: CGImage, crop: CGRect?, redact: [CGRect]) -> CGImage {
        let w = CGFloat(i.width), h = CGFloat(i.height)
        func px(_ r: CGRect) -> CGRect { CGRect(x: r.minX * w, y: (1 - r.maxY) * h, width: r.width * w, height: r.height * h) }
        let k = px(crop ?? CGRect(x: 0, y: 0, width: 1, height: 1)).integral.intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard let c = Self.canvas(Int(k.width), Int(k.height)) else { return i }
        c.translateBy(x: -k.minX, y: -k.minY); c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        c.setFillColor(CGColor(gray: 0, alpha: 1)); redact.forEach { c.fill(px($0).insetBy(dx: -1, dy: -1)) }
        return c.makeImage() ?? i
    }
    private func framed(_ i: CGImage) throws -> CGImage {
        let w = i.width, h = i.height, pad = Int(Double(max(w, h)) * 0.09)
        guard let c = Self.canvas(w + pad * 2, h + pad * 2) else { throw ConvertError("The image is too large") }
        let tint = NSImage(cgImage: i, size: .zero).vividColor().map(RGB.init) ?? RGB(hex: 0x5aa9ff), a = tint.mixed(with: .white, 0.2), b = tint.mixed(with: .black, 0.6)
        c.drawLinearGradient(CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [b.ns.cgColor, a.ns.cgColor] as CFArray, locations: [0, 1])!, start: .zero, end: CGPoint(x: c.width, y: c.height), options: [])
        let r = CGRect(x: pad, y: pad, width: w, height: h), path = CGPath(roundedRect: r, cornerWidth: CGFloat(pad) * 0.28, cornerHeight: CGFloat(pad) * 0.28, transform: nil)
        c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -CGFloat(pad) * 0.15), blur: CGFloat(pad) * 0.5, color: CGColor(gray: 0, alpha: 0.5)); c.addPath(path); c.setFillColor(CGColor(gray: 0, alpha: 1)); c.fillPath(); c.restoreGState()
        c.addPath(path); c.clip(); c.draw(i, in: r); guard let o = c.makeImage() else { throw ConvertError("The image is too large") }; return o
    }
    private func collage(_ files: [URL]) throws -> CGImage {
        let n = files.count, cols = Int(Double(n).squareRoot().rounded(.up)), rows = (n + cols - 1) / cols, cell = n > 9 ? 480 : 800, gap = 16
        guard let c = Self.canvas(cols * cell + (cols + 1) * gap, rows * cell + (rows + 1) * gap) else { throw ConvertError("Choose fewer images") }
        c.setFillColor(.white); c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height)); c.interpolationQuality = .high
        for (k, u) in files.enumerated() {
            try cancel.check(); let (i, _) = try load(u), r = CGRect(x: gap + (k % cols) * (cell + gap), y: c.height - (k / cols + 1) * (cell + gap), width: cell, height: cell)
            let s = max(r.width / CGFloat(i.width), r.height / CGFloat(i.height)), w = CGFloat(i.width) * s, h = CGFloat(i.height) * s
            c.saveGState(); c.clip(to: r); c.draw(i, in: CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)); c.restoreGState()
        }
        guard let o = c.makeImage() else { throw ConvertError("Choose fewer images") }; return o
    }
    private func cutout(_ i: CGImage) throws -> CGImage {
        let h = VNImageRequestHandler(cgImage: i), q = VNGenerateForegroundInstanceMaskRequest(); try h.perform([q])
        guard let r = q.results?.first, !r.allInstances.isEmpty else { throw ConvertError("No clear subject was found") }
        let b = try r.generateMaskedImage(ofInstances: r.allInstances, from: h, croppedToInstancesExtent: false), ci = CIImage(cvPixelBuffer: b)
        guard let o = CIContext().createCGImage(ci, from: ci.extent) else { throw ConvertError("The image could not be saved") }; return o
    }
    private func words(_ i: CGImage) throws -> String {
        let q = VNRecognizeTextRequest(); q.recognitionLevel = .accurate; q.usesLanguageCorrection = true; q.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: i).perform([q]); return (q.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
    private func ocr(_ u: URL) throws -> URL {
        var out: [String] = []
        if FileKind.of(u) == .pdf {
            let d = try open(u); for k in 0..<d.pageCount { try cancel.check(); if let p = d.page(at: k) { let t = p.string ?? ""; out.append(t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? try words(render(p, 200)) : t) } }
        } else { out = [try words(load(u).0)] }
        let t = out.joined(separator: "\n\n"); guard !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ConvertError("No text was found") }
        return try deliver(u, ext: "txt") { try t.write(to: $0, atomically: true, encoding: .utf8) }
    }

    // MARK: PDF and text

    private func open(_ u: URL) throws -> PDFDocument {
        guard let d = PDFDocument(url: u), d.pageCount > 0 else { throw ConvertError("The PDF could not be read") }
        guard !d.isLocked else { throw ConvertError("The PDF is locked with a password") }; return d
    }
    private func render(_ p: PDFPage, _ dpi: Double) throws -> CGImage {
        let b = p.bounds(for: .cropBox), side = p.rotation % 180 != 0, k = CGFloat(dpi / 72), w = (side ? b.height : b.width) * k, h = (side ? b.width : b.height) * k
        guard let c = Self.canvas(Int(w.rounded()), Int(h.rounded())) else { throw ConvertError("The page is too large") }
        c.setFillColor(.white); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); c.scaleBy(x: k, y: k); p.draw(with: .cropBox, to: c)
        guard let i = c.makeImage() else { throw ConvertError("The page could not be drawn") }; return i
    }
    private func pages(_ d: PDFDocument?, from u: URL, _ f: Format) throws -> [URL] {
        guard let d, d.pageCount > 0 else { throw ConvertError("The PDF could not be read") }
        return try (0..<d.pageCount).map { k in try cancel.check(); return try autoreleasepool { let i = try render(d.page(at: k)!, prefs.dpi); return try deliver(u, suffix: d.pageCount > 1 ? " page \(k + 1)" : "", ext: f.ext) { try write(i, f, $0) } } }
    }
    private func convertPDF(_ u: URL, _ f: Format) throws -> [URL] {
        let d = try open(u)
        switch f.id {
        case "jpg", "png": return try pages(d, from: u, f)
        default:
            let s = NSMutableAttributedString()
            for k in 0..<d.pageCount { if let a = d.page(at: k)?.attributedString { if k > 0 { s.append(NSAttributedString(string: "\n\n")) }; s.append(a) } }
            guard s.length > 0 else { throw ConvertError("This PDF has no text. Try Read text instead.") }
            if f.id == "txt" { return [try deliver(u, ext: "txt") { try s.string.write(to: $0, atomically: true, encoding: .utf8) }] }
            let rtf = try s.data(from: NSRange(location: 0, length: s.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
            return [try deliver(u, ext: f.ext) { o in
                let r = o.deletingLastPathComponent().appendingPathComponent("in.rtf"); try rtf.write(to: r)
                if f.id == "rtf" { try Self.fm.moveItem(at: r, to: o) } else { try tool("/usr/bin/textutil", ["-convert", f.ext, "-output", o.path, r.path]) } }]
        }
    }
    private func rich(_ u: URL) throws -> NSAttributedString {
        let e = u.pathExtension.lowercased()
        if ["txt", "md", "markdown", "csv", "log"].contains(e) { return NSAttributedString(string: try Self.text(u), attributes: [.font: NSFont(name: "Helvetica", size: 11.5) ?? .systemFont(ofSize: 11.5), .foregroundColor: NSColor.black]) }
        let tmp = Self.fm.temporaryDirectory.appendingPathComponent("onset-\(UUID().uuidString).rtf"); defer { try? Self.fm.removeItem(at: tmp) }
        try tool("/usr/bin/textutil", ["-convert", "rtf", "-output", tmp.path, u.path])
        guard let s = NSAttributedString(rtf: try Data(contentsOf: tmp), documentAttributes: nil) else { throw ConvertError("The document could not be read") }; return s
    }
    private func textToPDF(_ s: NSAttributedString, _ to: URL) throws {
        guard s.length > 0 else { throw ConvertError("The document is empty") }
        var box = CGRect(x: 0, y: 0, width: 595, height: 842); guard let c = CGContext(to as CFURL, mediaBox: &box, nil) else { throw ConvertError("The PDF could not be saved") }
        let fs = CTFramesetterCreateWithAttributedString(s), path = CGPath(rect: box.insetBy(dx: 56, dy: 60), transform: nil); var at = 0
        while at < s.length {
            try cancel.check(); c.beginPDFPage(nil); let f = CTFramesetterCreateFrame(fs, CFRange(location: at, length: 0), path, nil); CTFrameDraw(f, c); c.endPDFPage()
            let n = CTFrameGetVisibleStringRange(f).length; if n <= 0 { break }; at += n
        }
        c.closePDF()
    }
    private func imagesToPDF(_ files: [URL], _ to: URL) throws {
        guard let c = CGContext(to as CFURL, mediaBox: nil, nil) else { throw ConvertError("The PDF could not be saved") }
        for u in files { try cancel.check(); try autoreleasepool {
            let i = resized(try load(u).0, max: prefs.maxSize), k = min(1, 842 / CGFloat(max(i.width, i.height))); var b = CGRect(x: 0, y: 0, width: CGFloat(i.width) * k, height: CGFloat(i.height) * k)
            c.beginPDFPage([kCGPDFContextMediaBox: Data(bytes: &b, count: MemoryLayout<CGRect>.size)] as CFDictionary); c.draw(i, in: b); c.endPDFPage() } }
        c.closePDF()
    }
    private func write(_ d: PDFDocument, _ to: URL) throws { guard d.write(to: to) else { throw ConvertError("The PDF could not be saved") } }
    /// Reads page lists such as "1-3, 6". Pages outside the document are ignored.
    static func pageList(_ s: String, count: Int) -> [Int] {
        s.split(separator: ",").flatMap { part -> [Int] in
            let words = part.split(separator: "-", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }, n = words.map { Int($0) }
            guard !zip(words, n).contains(where: { !$0.isEmpty && $1 == nil }) else { return [] }
            if n.count == 1, let a = n[0] { return [a] }
            if n.count == 2, let a = n[0] ?? 1 as Int?, let b = n[1] ?? count as Int? { let lo = max(1, a), hi = min(count, b); return lo <= hi ? Array(lo...hi) : [] }
            return []
        }.filter { (1...max(1, count)).contains($0) }
    }
    /// Saves chosen pages in the given order, each with an extra rotation.
    func assemble(_ u: URL, _ order: [(page: Int, turn: Int)], suffix: String = " organized") throws -> URL {
        let d = try open(u), o = PDFDocument()
        for x in order { if let p = d.page(at: x.page)?.copy() as? PDFPage { p.rotation = ((p.rotation + x.turn) % 360 + 360) % 360; o.insert(p, at: o.pageCount) } }
        guard o.pageCount > 0 else { throw ConvertError("Keep at least one page") }
        return try deliver(u, suffix: suffix, ext: "pdf") { try write(o, $0) }
    }

    // MARK: Sound and video

    private func wait<T>(_ f: @escaping () async throws -> T) throws -> T {
        let s = DispatchSemaphore(value: 0); var r: Result<T, Error>!
        Task.detached { do { r = .success(try await f()) } catch { r = .failure(error) }; s.signal() }
        s.wait(); return try r.get()
    }
    private func export(_ a: AVAsset, _ preset: String, _ type: AVFileType, _ to: URL, range: CMTimeRange? = nil) throws {
        guard let e = AVAssetExportSession(asset: a, presetName: preset) else { throw ConvertError("This Mac can't convert that video") }
        guard e.supportedFileTypes.contains(type) else { throw ConvertError("This video can't be saved in that format") }
        e.outputURL = to; e.outputFileType = type; e.shouldOptimizeForNetworkUse = true; if let range { e.timeRange = range }
        let s = DispatchSemaphore(value: 0); e.exportAsynchronously { s.signal() }
        while s.wait(timeout: .now() + 0.2) == .timedOut { if cancel.on { e.cancelExport() } }
        try cancel.check(); guard e.status == .completed else { throw e.error ?? ConvertError("The video could not be converted") }
    }
    private func audio(_ u: URL, _ f: Format, _ to: URL) throws {
        if ["mp3", "ogg"].contains(f.id) || FileKind.needsFFmpeg(u) {
            let codec = ["mp3": ["-c:a", "libmp3lame", "-q:a", "\(Int((1 - prefs.quality) * 8))"], "ogg": ["-c:a", "libvorbis", "-q:a", "\(Int(prefs.quality * 9))"], "m4a": ["-c:a", "aac", "-b:a", "\(rate / 1000)k"]][f.id] ?? []
            return try ffmpeg(["-i", u.path, "-vn"] + codec + [to.path])
        }
        var src = u
        if FileKind.of(u) == .video {
            let m = to.deletingLastPathComponent().appendingPathComponent("sound.m4a"); try export(AVURLAsset(url: u), AVAssetExportPresetAppleM4A, .m4a, m)
            if f.id == "m4a" { try Self.fm.moveItem(at: m, to: to); return }; src = m
        }
        let how = ["m4a": ["-f", "m4af", "-d", "aac", "-b", "\(rate)"], "wav": ["-f", "WAVE", "-d", "LEI16"], "aiff": ["-f", "AIFF", "-d", "BEI16"], "flac": ["-f", "flac", "-d", "flac"]][f.id]!
        try tool("/usr/bin/afconvert", how + [src.path, to.path])
    }
    private var rate: Int { prefs.quality > 0.8 ? 256_000 : prefs.quality > 0.5 ? 192_000 : 128_000 }
    private func gif(_ u: URL, _ to: URL) throws {
        let a = AVURLAsset(url: u), len = min(30, try wait { try await a.load(.duration) }.seconds), fps = 12.0, n = max(1, Int(len * fps))
        let g = AVAssetImageGenerator(asset: a); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 640, height: 640)
        g.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 30); g.requestedTimeToleranceAfter = g.requestedTimeToleranceBefore
        guard let d = CGImageDestinationCreateWithURL(to as CFURL, "com.compuserve.gif" as CFString, n, nil) else { throw ConvertError("The GIF could not be saved") }
        CGImageDestinationSetProperties(d, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for k in 0..<n { try cancel.check(); try autoreleasepool { let i = try g.copyCGImage(at: CMTime(seconds: Double(k) / fps, preferredTimescale: 600), actualTime: nil); CGImageDestinationAddImage(d, i, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / fps]] as CFDictionary) } }
        guard CGImageDestinationFinalize(d) else { throw ConvertError("The GIF could not be saved") }
    }
    private func mediaOut(_ u: URL) -> (String, AVFileType, String) {
        FileKind.of(u) == .audio ? ("m4a", .m4a, AVAssetExportPresetAppleM4A) : u.pathExtension.lowercased() == "mov" ? ("mov", .mov, AVAssetExportPresetHighestQuality) : ("mp4", .mp4, AVAssetExportPresetHighestQuality)
    }
    /// Copies the sound and picture of several files, one after another, into a single timeline.
    private func timeline(_ files: [URL], sound: Bool = true) throws -> AVMutableComposition {
        let c = AVMutableComposition(); var at = CMTime.zero
        let video = files.contains { FileKind.of($0) == .video } ? c.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) : nil
        let audio = sound ? c.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) : nil
        for (k, u) in files.enumerated() {
            let a = AVURLAsset(url: u), d = try wait { try await a.load(.duration) }, all = CMTimeRange(start: .zero, duration: d)
            if let video, let t = try wait({ try await a.loadTracks(withMediaType: .video) }).first { try video.insertTimeRange(all, of: t, at: at); if k == 0 { video.preferredTransform = try wait { try await t.load(.preferredTransform) } } }
            if let audio, let t = try wait({ try await a.loadTracks(withMediaType: .audio) }).first { try audio.insertTimeRange(all, of: t, at: at) }
            at = at + d
        }
        if let audio, audio.segments.isEmpty { c.removeTrack(audio) }
        return c
    }
    private func reshape(_ u: URL, _ suffix: String, _ body: (AVAudioPCMBuffer) -> Void, mono: Bool = false) throws -> URL {
        let f = try AVAudioFile(forReading: u), n = AVAudioFrameCount(f.length)
        guard f.length > 0, f.length < 200_000_000, let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: n) else { throw ConvertError("The sound is empty or too long") }
        try f.read(into: b); body(b)
        return try deliver(u, suffix: suffix, ext: "wav") { o in
            let ch = mono ? 1 : Int(f.processingFormat.channelCount)
            let s: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: f.processingFormat.sampleRate, AVNumberOfChannelsKey: ch, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false]
            let w = try AVAudioFile(forWriting: o, settings: s, commonFormat: .pcmFormatFloat32, interleaved: false)
            if mono, ch != Int(b.format.channelCount) {
                guard let m = AVAudioPCMBuffer(pcmFormat: w.processingFormat, frameCapacity: b.frameLength) else { throw ConvertError("The sound is too long") }
                m.frameLength = b.frameLength; memcpy(m.floatChannelData![0], b.floatChannelData![0], Int(b.frameLength) * 4); try w.write(from: m)
            } else { try w.write(from: b) }
        }
    }

    // MARK: Tools

    func run(_ t: Tool, _ files: [URL], _ o: ToolOptions) throws -> [URL] {
        guard let u = files.first else { return [] }
        switch t.id {
        case "resize": return [try save(resized(load(u).0, max: max(1, o.pixels)), like: u, " resized")]
        case "rotate":
            if FileKind.of(u) == .pdf { let d = try open(u), q = Int((o.degrees / 90).rounded()) * 90; return [try assemble(u, (0..<d.pageCount).map { ($0, q) }, suffix: " rotated")] }
            return [try save(rotated(load(u).0, o.degrees), like: u, " rotated")]
        case "frame": return [try save(framed(load(u).0), like: u, " framed")]
        case "cutout": return [try save(cutout(load(u).0), like: u, " cutout", alpha: true)]
        case "collage": let c = try collage(files); return [try deliver(u, suffix: " collage", ext: "jpg") { try write(c, .of("jpg"), $0) }]
        case "topdf": return [try deliver(u, suffix: files.count > 1 ? " and others" : "", ext: "pdf") { try imagesToPDF(files, $0) }]
        case "ocr": return [try ocr(u)]
        case "strip": return [try save(load(u).0, like: u, " clean")]
        case "merge":
            let m = PDFDocument(); for f in files { try cancel.check(); let d = try open(f); for k in 0..<d.pageCount { if let p = d.page(at: k)?.copy() as? PDFPage { m.insert(p, at: m.pageCount) } } }
            return [try deliver(u, suffix: " merged", ext: "pdf") { try write(m, $0) }]
        case "split": let d = try open(u); return try (0..<d.pageCount).map { try cancel.check(); return try assemble(u, [($0, 0)], suffix: " page \($0 + 1)") }
        case "extract":
            let d = try open(u), l = Self.pageList(o.pages, count: d.pageCount); guard !l.isEmpty else { throw ConvertError("Those pages aren't in the PDF") }
            return [try assemble(u, l.map { ($0 - 1, 0) }, suffix: " extract")]
        case "compress":
            if FileKind.of(u) == .video { return [try deliver(u, suffix: " smaller", ext: "mp4") { try export(AVURLAsset(url: u), AVAssetExportPresetMediumQuality, .mp4, $0) }] }
            let d = try open(u), was = (try Self.fm.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0
            return [try deliver(u, suffix: " smaller", ext: "pdf") { to in
                guard d.write(to: to, withOptions: [.saveImagesAsJPEGOption: true, .optimizeImagesForScreenOption: true]) else { throw ConvertError("The PDF could not be saved") }
                if let now = try Self.fm.attributesOfItem(atPath: to.path)[.size] as? Int, now >= was { throw ConvertError("This PDF is already as small as it gets") } }]
        case "trim", "cut":
            let (x, type, p) = mediaOut(u), a = AVURLAsset(url: u), d = try wait { try await a.load(.duration) }.seconds, ts = { CMTime(seconds: $0, preferredTimescale: 600) }
            if t.id == "cut" {
                guard o.seconds > 0, o.seconds < d else { throw ConvertError("Choose a time inside the file") }
                return try [(0, o.seconds, " part 1"), (o.seconds, d, " part 2")].map { s, e, n in try deliver(u, suffix: n, ext: x) { try export(a, p, type, $0, range: CMTimeRange(start: ts(s), end: ts(e))) } }
            }
            let e = min(d, o.end); guard o.seconds >= 0, e > o.seconds else { throw ConvertError("The end must come after the start") }
            return [try deliver(u, suffix: " trimmed", ext: x) { try export(a, p, type, $0, range: CMTimeRange(start: ts(o.seconds), end: ts(e))) }]
        case "join": let (x, type, p) = mediaOut(files.first { FileKind.of($0) == .video } ?? u), c = try timeline(files); return [try deliver(u, suffix: " joined", ext: x) { try export(c, p, type, $0) }]
        case "speed":
            let (x, type, p) = mediaOut(u), c = try timeline([u]), s = min(8, max(0.25, o.speed)), d = c.duration
            c.scaleTimeRange(CMTimeRange(start: .zero, duration: d), toDuration: CMTimeMultiplyByFloat64(d, multiplier: 1 / s))
            return [try deliver(u, suffix: String(format: " %gx", s), ext: x) { try export(c, p, type, $0) }]
        case "mute": let (x, type, p) = mediaOut(u), c = try timeline([u], sound: false); return [try deliver(u, suffix: " silent", ext: x) { try export(c, p, type, $0) }]
        case "still":
            let g = AVAssetImageGenerator(asset: AVURLAsset(url: u)); g.appliesPreferredTrackTransform = true; g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
            let i = try g.copyCGImage(at: CMTime(seconds: max(0, o.seconds), preferredTimescale: 600), actualTime: nil); return [try deliver(u, suffix: " frame", ext: "png") { try write(i, .of("png"), $0) }]
        case "vcrop":
            let n = o.crop.lowercased().split(separator: "x").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }; guard n.count == 2, n.allSatisfy({ $0 >= 16 && $0 <= 8192 }) else { throw ConvertError("Write the size as width x height") }
            return [try deliver(u, suffix: " cropped", ext: "mp4") { try ffmpeg(["-i", u.path, "-vf", "crop='min(iw,\(n[0] / 2 * 2))':'min(ih,\(n[1] / 2 * 2))'", "-c:v", "libx264", "-crf", "\(crf)", "-pix_fmt", "yuv420p", "-c:a", "aac", $0.path]) }]
        case "visual": return [try deliver(u, suffix: " visual", ext: "mp4") { try ffmpeg(["-i", u.path, "-filter_complex", "[0:a]showwaves=s=1280x720:mode=cline:colors=0x5aa9ff,format=yuv420p[v]", "-map", "[v]", "-map", "0:a", "-c:v", "libx264", "-c:a", "aac", $0.path]) }]
        case "level": return [try reshape(u, " level") { b in
            let n = Int(b.frameLength), c = (0..<Int(b.format.channelCount)).map { b.floatChannelData![$0] }
            let peak = c.reduce(Float(0)) { m, p in (0..<n).reduce(m) { max($0, abs(p[$1])) } }; guard peak > 0.0001 else { return }
            let k = 0.891 / peak; c.forEach { p in for i in 0..<n { p[i] *= k } } }]
        case "mono": return [try reshape(u, " mono", { b in
            let n = Int(b.frameLength), ch = Int(b.format.channelCount), p = b.floatChannelData!; guard ch > 1 else { return }
            for i in 0..<n { var s: Float = 0; for c in 0..<ch { s += p[c][i] }; p[0][i] = s / Float(ch) } }, mono: true)]
        case "swap": return [try reshape(u, " swapped") { b in guard b.format.channelCount == 2 else { return }; let p = b.floatChannelData!; for i in 0..<Int(b.frameLength) { let x = p[0][i]; p[0][i] = p[1][i]; p[1][i] = x } }]
        case "bleep":
            guard o.end > o.seconds, o.seconds >= 0 else { throw ConvertError("The end must come after the start") }
            return [try reshape(u, " bleeped") { b in let r = b.format.sampleRate, n = Int(b.frameLength), s = min(n, Int(o.seconds * r)), e = min(n, Int(o.end * r)); guard s < e else { return }
                for c in 0..<Int(b.format.channelCount) { let p = b.floatChannelData![c]; for i in s..<e { p[i] = Float(sin(Double(i) * 2 * .pi * 1000 / r)) * 0.25 } } }]
        default: throw ConvertError("That tool isn't available")
        }
    }
    func duplicate(_ u: URL) throws -> URL {
        var to = u, i = 1; let stem = u.deletingPathExtension().lastPathComponent, x = u.pathExtension
        repeat { to = u.deletingLastPathComponent().appendingPathComponent(stem + (i == 1 ? " copy" : " copy \(i)") + (x.isEmpty ? "" : "." + x)); i += 1 } while Self.fm.fileExists(atPath: to.path)
        try Self.fm.copyItem(at: u, to: to); return to
    }
    /// Reads the file in pieces, so large files don't fill memory.
    static func checksum(_ u: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: u); defer { try? h.close() }; var s = SHA256()
        while let d = try h.read(upToCount: 1 << 20), !d.isEmpty { s.update(data: d) }
        return s.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

struct Cue: Equatable {
    var start, end: Double, text: String
    static func time(_ s: String) -> Double? {
        let p = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".").split(separator: ":").map { Double($0) }
        guard (2...3).contains(p.count), !p.contains(where: { $0 == nil }) else { return nil }; return p.reduce(0) { $0 * 60 + $1! }
    }
    static func stamp(_ s: Double, _ dot: String) -> String { let m = Int((s * 1000).rounded()); return String(format: "%02d:%02d:%02d%@%03d", m / 3_600_000, m / 60000 % 60, m / 1000 % 60, dot, m % 1000) }
    static func parse(_ t: String) -> [Cue] {
        t.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n\n").compactMap { b in
            let l = b.split(separator: "\n").map(String.init); guard let k = l.firstIndex(where: { $0.contains("-->") }) else { return nil }
            let p = l[k].components(separatedBy: "-->"); guard p.count == 2, let s = time(p[0]), let e = time(p[1].trimmingCharacters(in: .whitespaces).components(separatedBy: " ")[0]) else { return nil }
            return Cue(start: s, end: e, text: l[(k + 1)...].joined(separator: "\n"))
        }
    }
    static func write(_ c: [Cue], _ f: String) -> String {
        switch f {
        case "srt": return c.enumerated().map { "\($0 + 1)\n\(stamp($1.start, ",")) --> \(stamp($1.end, ","))\n\($1.text)\n" }.joined(separator: "\n")
        case "vtt": return "WEBVTT\n\n" + c.map { "\(stamp($0.start, ".")) --> \(stamp($0.end, "."))\n\($0.text)\n" }.joined(separator: "\n")
        default: return c.map(\.text).joined(separator: "\n") + "\n"
        }
    }
}

// MARK: Jobs

final class Jobs: ObservableObject {
    static let shared = Jobs()
    struct Job: Identifiable {
        enum State { case running, done, failed, cancelled }
        let id = UUID()
        let title: String, total: Int
        var finished = 0, current = "", state = State.running, outputs: [URL] = [], problems: [String] = []
        fileprivate let cancel = Cancel()
        var progress: Double { total > 0 ? Double(finished) / Double(total) : 0 }
    }
    @Published private(set) var list: [Job] = []
    var active: Job? { list.first { $0.state == .running } }
    private let q: OperationQueue = { let q = OperationQueue(); q.maxConcurrentOperationCount = 2; q.qualityOfService = .userInitiated; return q }()

    func convert(_ files: [URL], to f: Format) { start("To \(f.title)", files.map { u in (u.lastPathComponent, { try $0.convert(u, to: f) }) }) }
    func use(_ t: Tool, _ files: [URL], _ o: ToolOptions = .init()) {
        if t.together { start(t.title, [(t.title, { try $0.run(t, files, o) })]) } else { start(t.title, files.map { u in (u.lastPathComponent, { try $0.run(t, [u], o) }) }) }
    }
    func start(_ title: String, _ steps: [(String, (Engine) throws -> [URL])]) {
        guard !steps.isEmpty else { return }
        let j = Job(title: title, total: steps.count), e = Engine(prefs: Prefs.shared.convert, cancel: j.cancel)
        list = Self.trim([j] + list)
        q.addOperation {
            for (n, work) in steps {
                if j.cancel.on { break }
                self.update(j.id) { $0.current = n }
                var out: [URL] = [], bad: String?
                autoreleasepool { do { out = try work(e) } catch { bad = "\(n): \(error.localizedDescription)" } }
                // One file that fails does not stop the rest.
                self.update(j.id) { $0.finished += 1; $0.outputs += out; if let bad, !j.cancel.on { $0.problems.append(bad) } }
            }
            DispatchQueue.main.async { self.finish(j.id) }
        }
    }
    /// Keeps the latest finished jobs, and every one still running.
    static func trim(_ l: [Job], _ most: Int = 12) -> [Job] { var n = 0; return l.filter { if $0.state == .running { return true }; n += 1; return n <= most } }
    private func update(_ id: UUID, _ f: @escaping (inout Job) -> Void) { DispatchQueue.main.async { if let i = self.list.firstIndex(where: { $0.id == id }) { f(&self.list[i]) } } }
    private func finish(_ id: UUID) {
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        list[i].state = list[i].cancel.on ? .cancelled : list[i].outputs.isEmpty ? .failed : .done
        let j = list[i], p = Prefs.shared.convert
        if j.state == .cancelled { return }
        if p.reveal, !j.outputs.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(j.outputs) }
        if p.addToShelf { Shelf.shared.add(j.outputs) }
        Activities.shared.present(.converted(j.state == .done ? (j.outputs.count == 1 ? j.outputs[0].lastPathComponent : "\(j.outputs.count) files") : "Not converted", failed: j.problems.count), for: j.problems.isEmpty ? 2.4 : 6)
    }
    func cancel(_ j: Job) { j.cancel.stop() }
    func clear() { list.removeAll { $0.state != .running } }

    func act(_ a: FileAction, _ files: [URL]) {
        let b = NSPasteboard.general
        switch a {
        case .reveal: NSWorkspace.shared.activateFileViewerSelecting(files)
        case .copy: b.clearContents(); b.writeObjects(files as [NSURL])
        case .paths: b.clearContents(); b.setString(files.map(\.path).joined(separator: "\n"), forType: .string)
        case .shelf: Shelf.shared.add(files)
        case .duplicate: start(a.title, files.map { u in (u.lastPathComponent, { [try $0.duplicate(u)] }) })
        case .checksum:
            DispatchQueue.global(qos: .userInitiated).async {
                let t = files.compactMap { u in (try? Engine.checksum(u)).map { files.count == 1 ? $0 : "\($0)  \(u.lastPathComponent)" } }.joined(separator: "\n")
                DispatchQueue.main.async { guard !t.isEmpty else { return }; b.clearContents(); b.setString(t, forType: .string); Activities.shared.present(.converted("Checksum copied", failed: 0), for: 2) }
            }
        }
        if [.copy, .paths, .shelf].contains(a) { Activities.shared.present(.converted(a == .shelf ? "Kept on the shelf" : "Copied", failed: 0), for: 1.6) }
    }
}
