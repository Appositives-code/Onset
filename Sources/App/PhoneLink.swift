import AppKit
import CoreImage.CIFilterBuiltins
import CryptoKit
import Network
import SwiftUI
import SystemConfiguration

struct PhonePrefs: Codable, Equatable {
    var folder = "", shelf = true, reveal = false, openLinks = false, keep = false, edge = true
    var copy = false, jpeg = false, left = false, zone = 1.0, reach = 70.0, arrival = Arrival.dawn
}

/// A message only someone with the key can read or make: ChaCha20-Poly1305, with a random number of its own each time.
/// Phones reach the Mac over plain HTTP, where browsers switch their own encryption off, so the page brings the same cipher along.
enum PhoneSeal {
    static func key() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }
    static func close(_ d: Data, _ k: Data, _ about: String) -> Data? { try? ChaChaPoly.seal(d, using: SymmetricKey(data: k), authenticating: Data(about.utf8)).combined }
    static func open(_ d: Data, _ k: Data, _ about: String) -> Data? { guard k.count == 32, let b = try? ChaChaPoly.SealedBox(combined: d) else { return nil }; return try? ChaChaPoly.open(b, using: SymmetricKey(data: k), authenticating: Data(about.utf8)) }
    /// What it is on the first line, then the bytes it is about.
    static func pack(_ o: [String: Any], _ body: Data = Data()) -> Data { ((try? JSONSerialization.data(withJSONObject: o)) ?? Data("{}".utf8)) + Data([10]) + body }
    static func unpack(_ d: Data) -> (head: [String: Any], body: Data)? { guard let i = d.firstIndex(of: 10), let o = try? JSONSerialization.jsonObject(with: d[..<i]) as? [String: Any] else { return nil }; return (o, Data(d[(i + 1)...])) }
    /// Letters that are safe in an address.
    static func words(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    static func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }
}
/// A phone that has scanned the code. Each one has a key of its own, so one can be removed without the others noticing.
struct PhoneDevice: Codable, Equatable, Identifiable { let id: String, name: String, key: Data; var last: Date }

/// One request from the phone's browser.
struct PhoneAsk: Equatable {
    let method: String, path: [String], query: [String: String], length: Int64?
    init?(_ head: Data) {
        var lines = String(decoding: head, as: UTF8.self).components(separatedBy: "\r\n")
        let first = lines.removeFirst().split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard first.count == 3, first[2].hasPrefix("HTTP/1."), first[1].hasPrefix("/"), let u = URLComponents(string: first[1]) else { return nil }
        method = first[0]; path = u.path.split(separator: "/").map(String.init)
        query = Dictionary((u.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        let sizes = lines.filter { $0.lowercased().hasPrefix("content-length:") }.map { Int64($0.dropFirst(15).trimmingCharacters(in: .whitespaces)) }
        // Two different lengths, or one that isn't a number, means the request can't be trusted.
        length = sizes.count == 1 ? sizes[0].flatMap { $0 >= 0 ? $0 : nil } : nil
    }
}

/// Passes photos, files and links between a phone and this Mac over the home network.
/// The phone opens a page served by this Mac, so there is nothing to install on it.
final class PhoneLink: ObservableObject {
    static let shared = PhoneLink()
    struct Offer: Identifiable, Equatable { let id: Int, url: URL, size: Int64; var name: String { url.lastPathComponent } }
    struct Coming: Equatable { let name: String, share: Double }
    /// Used only when the same address is kept between launches.
    static let port: UInt16 = 47610
    /// Seconds the way in stays open after the phone last used it.
    static let patience = 600.0

    @Published private(set) var address: URL?
    @Published private(set) var code: NSImage?
    @Published private(set) var problem: String?
    /// What the code says: the address, and the key that only the camera sees.
    private(set) var scanned = ""
    @Published private(set) var offers: [Offer] = []
    @Published private(set) var coming: Coming?
    @Published private(set) var visited = false
    /// A small picture of the last thing that arrived.
    @Published private(set) var picture: NSImage?
    @Published private(set) var arrivals: [URL] = []
    @Published private(set) var devices: [PhoneDevice] = []
    /// The most one sealed message holds, and how a large file is cut.
    static let box = 2_200_000, piece = 2_000_000

    fileprivate let q = DispatchQueue(label: "app.cove.phone", qos: .userInitiated)
    private let fixed: URL?
    private var listener: NWListener?, next = 1, used = Date(), idle: Timer?
    // These belong to the queue.
    fileprivate var token = "", handed: [Offer] = [], saveTo = FileManager.default.temporaryDirectory
    /// The key in the code. It lets one phone in, and then a new one takes its place.
    fileprivate var scan = Data(), known: [String: PhoneDevice] = [:]
    private var spent: Set<Data> = [], order: [Data] = [], moves: [String: Move] = [:], done: [String] = []
    private struct Move { let file: FileHandle, temp: URL, name: String, size: Int64, nth: Int, of: Int; var next = 0, got: Int64 = 0, at = Date(), told = Date.distantPast }
    private var visits: [ObjectIdentifier: Visit] = [:]

    /// A fixed folder is only for the checks, which must not touch the shelf or show anything.
    init(fixed: URL? = nil) { self.fixed = fixed }
    var folder: URL {
        if let fixed { return fixed }
        // A folder that has gone, such as one on a disk that isn't plugged in, gives way to Downloads.
        let p = Tools.shared.phone.folder, fm = FileManager.default
        return p.isEmpty || !fm.fileExists(atPath: p) ? fm.urls(for: .downloadsDirectory, in: .userDomainMask)[0] : URL(fileURLWithPath: p, isDirectory: true)
    }
    var listening: Bool { listener != nil }

    // MARK: Opening and closing

    func open(host: String? = nil) {
        used = Date(); guard listener == nil else { return }
        let keep = fixed == nil && Tools.shared.phone.keep; problem = nil
        guard let h = host ?? (keep ? Self.localName() : Self.address()) else { problem = "This Mac isn't on a network right now."; return }
        listen(h, keep ? Self.keptSecret() : Self.secret(), port: keep ? Self.port : nil)
    }
    func close() {
        idle?.invalidate(); idle = nil; listener?.cancel(); listener = nil
        address = nil; code = nil; visited = false; coming = nil; offers = []
        q.async { self.token = ""; self.scan = Data(); self.handed = []; Array(self.visits.values).forEach { $0.leave() }; Array(self.moves.keys).forEach(self.drop) }
    }
    /// Starts again after a setting that changes the address.
    func restart() { guard listening else { return }; let o = offers; close(); offers = o; q.async { self.handed = o }; open() }
    func folderChanged() { let f = folder; q.async { self.saveTo = f } }

    private func listen(_ host: String, _ secret: String, port: UInt16?) {
        let how = NWParameters.tcp; how.allowLocalEndpointReuse = true
        if host == "127.0.0.1" { how.requiredInterfaceType = .loopback }
        (how.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        guard let l = try? NWListener(using: how, on: port.flatMap { NWEndpoint.Port(rawValue: $0) } ?? .any) else { problem = "Onset couldn't open a way in for your phone."; return }
        listener = l; let f = folder, key = PhoneSeal.key()
        if fixed == nil, Tools.shared.phone.keep, devices.isEmpty { devices = Self.kept() }; let mates = Dictionary(devices.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        q.async { self.token = secret; self.scan = key; self.saveTo = f; self.known = mates }
        l.stateUpdateHandler = { [weak self, weak l] s in
            DispatchQueue.main.async {
                guard let self, let l, self.listener === l else { return }
                switch s {
                case .ready:
                    guard let n = l.port?.rawValue, let u = URL(string: "http://\(host):\(n)/\(secret)") else { return }
                    self.code = Self.code(u.absoluteString + "#" + PhoneSeal.words(key)); self.scanned = u.absoluteString + "#" + PhoneSeal.words(key); self.address = u; self.watch()
                case .failed:
                    l.cancel(); self.listener = nil
                    if port != nil { self.listen(host, secret, port: nil) } else { self.problem = "Onset couldn't open a way in for your phone." }
                default: break
                }
            }
        }
        l.newConnectionHandler = { [weak self] c in
            guard let self, self.visits.count < 16, case .hostPort(let h, _) = c.endpoint, Self.nearby(h) else { c.cancel(); return }
            let v = Visit(c, self); self.visits[ObjectIdentifier(v)] = v; v.start()
        }
        l.start(queue: q)
    }
    private func watch() {
        idle?.invalidate()
        idle = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            guard let self else { return }; self.q.async { for (k, m) in self.moves where Date().timeIntervalSince(m.at) > 60 { self.drop(k) } }
            guard self.fixed == nil, !Tools.shared.phone.keep, self.coming == nil else { return }
            if Date().timeIntervalSince(self.used) > Self.patience { self.close() }
            // Another network means another address, so the old code would lead nowhere.
            else if let a = Self.address(), a != self.address?.host { self.restart() }
        }
        idle?.tolerance = 10
    }

    // MARK: From the Mac to the phone

    func offer(_ urls: [URL]) {
        used = Date()
        for u in urls where u.isFileURL {
            var folder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: u.path, isDirectory: &folder) else { continue }
            if folder.boolValue { q.async { if let z = Self.pack(u) { DispatchQueue.main.async { self.add(z) } } } } else { add(u) }
        }
        open()
    }
    private func add(_ u: URL) {
        guard !offers.contains(where: { $0.url == u }) else { return }
        let n = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        withAnimation(Theme.spring) { offers.append(Offer(id: next, url: u, size: Int64(n))) }; next += 1; share()
    }
    func withdraw(_ o: Offer) { withAnimation(Theme.spring) { offers.removeAll { $0.id == o.id } }; share() }
    private func share() { let o = offers; q.async { self.handed = o } }
    /// Folders and apps travel as one zip file.
    static func pack(_ u: URL) -> URL? {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("onset-pack-" + UUID().uuidString), z = d.appendingPathComponent(u.lastPathComponent + ".zip")
        guard (try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)) != nil else { return nil }
        return run("/usr/bin/ditto", ["-ck", "--sequesterRsrc", "--keepParent", u.path, z.path]).code == 0 ? z : nil
    }

    // MARK: From the phone to the Mac, called on the queue

    fileprivate func left(_ v: Visit) { visits[ObjectIdentifier(v)] = nil }
    fileprivate func seen(_ id: String) {
        known[id]?.last = Date()
        DispatchQueue.main.async { self.used = Date(); if !self.visited { withAnimation(Theme.spring) { self.visited = true } }
            if let i = self.devices.firstIndex(where: { $0.id == id }), Date().timeIntervalSince(self.devices[i].last) > 60 { self.devices[i].last = Date(); self.remember() } }
    }
    /// Lets a phone in with a key of its own, and changes the code so a photo of it is worth nothing.
    fileprivate func pair(_ name: String) -> PhoneDevice {
        let d = PhoneDevice(id: PhoneSeal.hex(PhoneSeal.key().prefix(6)), name: String(name.filter { !$0.isNewline }.prefix(40)), key: PhoneSeal.key(), last: Date()), next = PhoneSeal.key()
        known[d.id] = d; scan = next
        DispatchQueue.main.async { withAnimation(Theme.spring) { self.devices.append(d) }; self.remember(); if let u = self.address { self.scanned = u.absoluteString + "#" + PhoneSeal.words(next); self.code = Self.code(self.scanned) } }
        return d
    }
    func remove(_ d: PhoneDevice) { withAnimation(Theme.spring) { devices.removeAll { $0.id == d.id } }; remember(); q.async { self.known[d.id] = nil } }
    /// Only when the address is kept. They stay out of exported settings.
    private func remember() { guard fixed == nil else { return }; if Tools.shared.phone.keep, let j = try? JSONEncoder().encode(devices) { UserDefaults.standard.set(j, forKey: "phone.devices") } else { UserDefaults.standard.removeObject(forKey: "phone.devices") } }
    private static func kept() -> [PhoneDevice] { UserDefaults.standard.data(forKey: "phone.devices").flatMap { try? JSONDecoder().decode([PhoneDevice].self, from: $0) } ?? [] }
    /// A message that was recorded and played back is refused.
    fileprivate func fresh(_ n: Data) -> Bool { guard spent.insert(n).inserted else { return false }; order.append(n); if order.count > 20_000 { spent.remove(order.removeFirst()) }; return true }
    fileprivate func drop(_ k: String) { guard let m = moves.removeValue(forKey: k) else { return }; try? m.file.close(); try? FileManager.default.removeItem(at: m.temp); progress(nil) }
    /// One piece of a file. Says what went wrong, or nothing.
    fileprivate func take(_ who: String, _ h: [String: Any], _ d: Data) -> String? {
        let x = who + ":" + (h["x"] as? String ?? ""), i = h["i"] as? Int ?? -1; for (k, m) in moves where Date().timeIntervalSince(m.at) > 60 { drop(k) }
        if done.contains(x) { return nil } // the phone missed the answer and asked again
        if i == 0, moves[x] == nil {
            guard let n = (h["size"] as? NSNumber)?.int64Value, n >= 0 else { return "order" }; guard n < room(), moves.count < 8 else { return "space" }
            let t = FileManager.default.temporaryDirectory.appendingPathComponent("onset-phone-" + UUID().uuidString)
            guard FileManager.default.createFile(atPath: t.path, contents: nil), let f = try? FileHandle(forWritingTo: t) else { return "space" }
            moves[x] = Move(file: f, temp: t, name: Self.safeName(h["name"] as? String ?? ""), size: n, nth: h["n"] as? Int ?? 1, of: h["of"] as? Int ?? 1)
        }
        guard var m = moves[x] else { return "order" }; if i == m.next - 1 { return nil }
        guard i == m.next, m.got + Int64(d.count) <= m.size else { drop(x); return "order" }
        guard (try? m.file.write(contentsOf: d)) != nil else { drop(x); return "space" }
        m.next += 1; m.got += Int64(d.count); m.at = Date(); if m.at.timeIntervalSince(m.told) > 0.1 { m.told = m.at; progress(.init(name: m.name, share: m.size > 0 ? Double(m.got) / Double(m.size) : 1)) }; moves[x] = m
        guard h["last"] as? Bool == true else { return nil }
        guard m.got == m.size else { drop(x); return "order" }; try? m.file.close()
        guard let u = Self.place(m.temp, named: m.name, in: saveTo) else { drop(x); return "space" }
        moves[x] = nil; done.append(x); if done.count > 200 { done.removeFirst() }; received(u, m.nth, m.of); return nil
    }
    /// One piece of a file on its way to the phone.
    fileprivate func give(_ id: Int, _ i: Int) -> ([String: Any], Data)? {
        guard i >= 0, let o = handed.first(where: { $0.id == id }), let f = try? FileHandle(forReadingFrom: o.url) else { return nil }; defer { try? f.close() }
        guard let n = try? f.seekToEnd(), UInt64(i) * UInt64(Self.piece) <= n, (try? f.seek(toOffset: UInt64(i) * UInt64(Self.piece))) != nil else { return nil }; let d = (try? f.read(upToCount: Self.piece)) ?? Data()
        let shown = ["jpg": "image/jpeg", "jpeg": "image/jpeg", "png": "image/png", "gif": "image/gif", "heic": "image/heic", "webp": "image/webp", "pdf": "application/pdf"][o.url.pathExtension.lowercased()]
        return (["last": UInt64(i + 1) * UInt64(Self.piece) >= n, "size": n, "type": shown ?? "application/octet-stream"], d)
    }
    fileprivate func progress(_ c: Coming?) { DispatchQueue.main.async { self.used = Date(); withAnimation(.easeOut(duration: 0.15)) { self.coming = c } } }
    fileprivate func room() -> Int64 {
        // Free space can only be read from a folder that is there.
        try? FileManager.default.createDirectory(at: saveTo, withIntermediateDirectories: true)
        let v = try? saveTo.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return max(0, (v?.volumeAvailableCapacityForImportantUsage ?? 0) - 500_000_000)
    }
    fileprivate func received(_ first: URL, _ n: Int, _ of: Int) {
        var u = first; let kind = u.pathExtension.lowercased()
        if fixed == nil, Tools.shared.phone.jpeg, ["heic", "heif"].contains(kind), let j = try? Engine(prefs: ConvertPrefs(), cancel: Cancel()).convert(u, to: .of("jpg")).first { try? FileManager.default.trashItem(at: u, resultingItemURL: nil); u = j }
        let small = Self.thumb(u)
        DispatchQueue.main.async {
            self.coming = nil; self.picture = small; self.arrivals = n <= 1 ? [u] : self.arrivals + [u]
            guard self.fixed == nil else { return }
            let p = Tools.shared.phone, all = self.arrivals
            if p.shelf { Shelf.shared.add([u]) }
            if p.copy { NSPasteboard.general.clearContents(); NSPasteboard.general.writeObjects(all as [NSURL]) }
            Activities.shared.present(.arrived(u, count: all.count), for: 6)
            if p.reveal, n >= of { NSWorkspace.shared.activateFileViewerSelecting(all) }
        }
    }
    fileprivate func said(_ s: String) {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty, fixed == nil else { return }
        DispatchQueue.main.async {
            if let u = Self.link(t) {
                if Tools.shared.phone.openLinks { NSWorkspace.shared.open(u); Activities.shared.present(.notice("link", u.host ?? "Link", "Opened", warn: false), for: 3) } else { Activities.shared.present(.link(u), for: 9) }
            } else {
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string)
                Activities.shared.present(.notice("doc.on.clipboard", "From your phone", "Copied", warn: false), for: 4)
            }
        }
    }

    // MARK: Rules, kept apart so they can be checked

    static func secret() -> String { (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined() }
    /// Stays out of exported settings, because anyone who has it can send files here.
    private static func keptSecret() -> String {
        if let s = UserDefaults.standard.string(forKey: "phone.secret"), s.count == 32 { return s }
        let s = secret(); UserDefaults.standard.set(s, forKey: "phone.secret"); return s
    }
    static func forgetSecret() { ["phone.secret", "phone.devices"].forEach(UserDefaults.standard.removeObject); shared.devices = []; shared.restart() }
    /// Only home and office networks. Anything reaching this Mac from the internet is turned away.
    static func nearby(_ h: NWEndpoint.Host) -> Bool {
        guard case .ipv4(let a) = h else { return false }
        let b = [UInt8](a.rawValue)
        return b[0] == 10 || b[0] == 127 || (b[0] == 172 && (16...31).contains(b[1])) || (b[0] == 192 && b[1] == 168) || (b[0] == 169 && b[1] == 254)
    }
    /// A web link and nothing else.
    static func link(_ s: String) -> URL? {
        guard s.count < 4000, !s.contains(where: \.isWhitespace), let u = URL(string: s), ["http", "https"].contains(u.scheme?.lowercased() ?? ""), !(u.host ?? "").isEmpty else { return nil }
        return u
    }
    /// A name that can't leave the folder, hide itself or disguise what kind of file it is.
    static func safeName(_ s: String) -> String {
        let bad = CharacterSet.controlCharacters.union(.newlines).union(CharacterSet(charactersIn: "/:\\"))
        var n = s.components(separatedBy: bad).joined(separator: "-").trimmingCharacters(in: .whitespaces)
        while n.hasPrefix(".") { n.removeFirst() }
        let ext = String((n as NSString).pathExtension.prefix(12)), base = String((n as NSString).deletingPathExtension.trimmingCharacters(in: .whitespaces).prefix(100))
        return (base.isEmpty ? "From your phone" : base) + (ext.isEmpty ? "" : "." + ext)
    }
    /// Moves a finished file into place without ever replacing another, and marks it as coming from elsewhere so macOS checks it before it opens.
    static func place(_ t: URL, named n: String, in d: URL) -> URL? {
        let fm = FileManager.default, base = (n as NSString).deletingPathExtension, ext = (n as NSString).pathExtension
        try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        for i in 1...999 {
            let u = d.appendingPathComponent(i == 1 ? n : ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)")
            if fm.fileExists(atPath: u.path) { continue }
            do { try fm.moveItem(at: t, to: u) } catch { if fm.fileExists(atPath: u.path) { continue }; return nil }
            var x = u, v = URLResourceValues()
            v.quarantineProperties = [kLSQuarantineAgentNameKey as String: "Onset", kLSQuarantineTypeKey as String: kLSQuarantineTypeOtherDownload as String]
            try? x.setResourceValues(v); return u
        }
        return nil
    }
    static func thumb(_ u: URL) -> NSImage? {
        guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let c = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 160] as CFDictionary) else { return nil }
        return NSImage(cgImage: c, size: NSSize(width: c.width, height: c.height))
    }
    static func code(_ s: String) -> NSImage? {
        let f = CIFilter.qrCodeGenerator(); f.message = Data(s.utf8); f.correctionLevel = "M"
        guard let i = f.outputImage, let c = CIContext().createCGImage(i, from: i.extent) else { return nil }
        return NSImage(cgImage: c, size: i.extent.size)
    }
    static func localName() -> String? { (SCDynamicStoreCopyLocalHostName(nil) as String?).map { $0 + ".local" } }
    /// This Mac's address on Wi-Fi or Ethernet, leaving out VPNs.
    static func address() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?; guard getifaddrs(&list) == 0 else { return nil }; defer { freeifaddrs(list) }
        var found: [(String, String)] = [], at = list
        while let i = at {
            at = i.pointee.ifa_next
            let f = Int32(bitPattern: i.pointee.ifa_flags), name = String(cString: i.pointee.ifa_name)
            guard f & IFF_UP != 0, f & IFF_RUNNING != 0, name.hasPrefix("en"), let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(a, socklen_t(a.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let s = String(cString: host); if !s.hasPrefix("169.254") { found.append((name, s)) }
        }
        return found.min { $0.0.localizedStandardCompare($1.0) == .orderedAscending }?.1
    }
}

/// One connection from the phone. Everything here runs on the link's queue.
private final class Visit {
    private let c: NWConnection, link: PhoneLink
    private var head = Data(), quiet: DispatchWorkItem?, want: Int64 = 0, got: Int64 = 0, over = false
    init(_ c: NWConnection, _ l: PhoneLink) { self.c = c; link = l }
    func start() {
        c.stateUpdateHandler = { [weak self] s in switch s { case .failed, .cancelled: self?.leave(); default: break } }
        c.start(queue: link.q); listen()
    }
    func leave() {
        guard !over else { return }; over = true; quiet?.cancel()
        c.stateUpdateHandler = nil; c.cancel(); link.left(self)
    }
    /// A phone that goes silent is let go.
    private func wait() { quiet?.cancel(); let w = DispatchWorkItem { [weak self] in self?.leave() }; quiet = w; link.q.asyncAfter(deadline: .now() + 45, execute: w) }

    private func listen() {
        wait()
        c.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [self] d, _, done, e in
            guard !over else { return }
            if let d { head.append(d) }
            if let r = head.range(of: Data([13, 10, 13, 10])) {
                let rest = Data(head[r.upperBound...]), a = PhoneAsk(Data(head[..<r.lowerBound])); head = Data()
                if let a { answer(a, rest) } else { reply(400) }
            } else if done || e != nil || head.count > 16_384 { leave() } else { listen() }
        }
    }
    private func answer(_ a: PhoneAsk, _ rest: Data) {
        guard !link.token.isEmpty, a.path.first == link.token else { reply(404); return }
        switch a.method + " " + a.path.dropFirst().prefix(1).joined() {
        case "GET ": reply(200, "text/html; charset=utf-8", Data(PhonePage.html.utf8))
        case "POST box":
            guard let n = a.length else { reply(411); return }; guard n <= PhoneLink.box else { reply(413); return }
            var all = Data(); want = n
            body(rest, { all.append($0); return true }) { [self] in sealed(all, a.query["d"] ?? "") }
        default: reply(404)
        }
    }
    /// Everything but the empty page is sealed, both ways. What can't be opened was not sent by a phone that scanned the code.
    private func sealed(_ d: Data, _ who: String) {
        guard let key = who.isEmpty ? link.scan : link.known[who]?.key, let (h, bytes) = PhoneSeal.open(d, key, "ask:" + who).flatMap(PhoneSeal.unpack) else { reply(403); return }
        let mine = d.prefix(12)
        func say(_ o: [String: Any], _ b: Data = Data()) { if let s = PhoneSeal.close(PhoneSeal.pack(o, b), key, "answer:" + who + ":" + PhoneSeal.hex(mine)) { reply(200, "application/octet-stream", s) } else { leave() } }
        let kind = h["k"] as? String ?? ""
        if who.isEmpty { guard kind == "pair" else { reply(403); return }; let p = link.pair(h["name"] as? String ?? "Phone"); link.seen(p.id); say(["id": p.id, "key": PhoneSeal.words(p.key)]); return }
        link.seen(who)
        switch kind {
        case "list": say(["files": link.handed.map { ["id": $0.id, "name": $0.name, "size": $0.size] as [String: Any] }])
        case "get": if let (o, b) = link.give(h["id"] as? Int ?? -1, h["i"] as? Int ?? 0) { say(o, b) } else { say(["e": "gone"]) }
        case "part": guard link.fresh(mine) else { reply(403); return }; if let e = link.take(who, h, bytes) { say(["e": e]) } else { say([:]) }
        case "text": guard link.fresh(mine) else { reply(403); return }; link.said(String(decoding: bytes, as: UTF8.self)); say([:])
        default: say(["e": "order"])
        }
    }
    /// Reads exactly as much as the phone said it would send.
    private func body(_ first: Data, _ use: @escaping (Data) -> Bool, _ end: @escaping () -> Void) {
        guard !over else { return }
        let part = Data(first.prefix(Int(min(Int64(first.count), want - got))))
        if !part.isEmpty { got += Int64(part.count); guard use(part) else { reply(507); return } }
        if got >= want { end(); return }
        wait()
        c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [self] d, _, _, _ in if let d, !d.isEmpty { body(d, use, end) } else { leave() } }
    }

    private static func top(_ code: Int, _ type: String, _ size: Int64, _ extra: String = "") -> Data {
        let words = [200: "OK", 400: "Bad Request", 403: "Forbidden", 404: "Not Found", 411: "Length Required", 413: "Content Too Large", 507: "Insufficient Storage"]
        return Data(("HTTP/1.1 \(code) \(words[code] ?? "Error")\r\nContent-Type: \(type)\r\nContent-Length: \(size)\r\n" + extra
            + "Cache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nX-Content-Type-Options: nosniff\r\nX-Frame-Options: DENY\r\nContent-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; img-src 'self' data: blob:; form-action 'none'; base-uri 'none'\r\nConnection: close\r\n\r\n").utf8)
    }
    private func reply(_ code: Int, _ type: String = "text/plain; charset=utf-8", _ d: Data = Data()) {
        guard !over else { return }
        c.send(content: Self.top(code, type, Int64(d.count)) + d, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [self] _ in leave() })
    }
}

// MARK: In the notch

/// How something from the phone makes its entrance.
enum Arrival: String, Codable, CaseIterable, Identifiable {
    case dawn, splash, unfold, calm
    var id: String { rawValue }
    var title: String { ["dawn": "Sunrise", "splash": "Splash", "unfold": "Unfold", "calm": "No animation"][rawValue]! }
}
/// The picture that arrived, coming up over the horizon, dropping into water, or opening like a letter.
struct Entrance: View {
    let style: Arrival, picture: NSImage?, icon: NSImage
    @State private var t = 0.0
    var body: some View {
        let k = style == .calm || Island.calm ? 1 : t
        ZStack(alignment: .bottom) {
            switch style {
            case .dawn: Circle().fill(RadialGradient(colors: [Theme.ember.opacity(0.7), .clear], center: .center, startRadius: 0, endRadius: 34)).frame(width: 68, height: 68).offset(y: 22)
            case .splash: ForEach(0..<2, id: \.self) { i in Ellipse().stroke(Theme.accent.opacity(0.75 * (1 - k)), lineWidth: 1.5).frame(width: 14 + CGFloat(k) * CGFloat(48 - i * 16), height: 5 + CGFloat(k) * CGFloat(14 - i * 5)).offset(y: 3) }
            case .unfold, .calm: EmptyView()
            }
            Group { if let i = picture { Image(nsImage: i).resizable().aspectRatio(contentMode: .fill) } else { Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit) } }
                .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .rotation3DEffect(.degrees(style == .unfold ? (1 - k) * -92 : 0), axis: (1, 0, 0), anchor: .top, perspective: 0.6)
                .offset(y: -4 + CGFloat(1 - k) * (style == .dawn ? 50 : style == .splash ? -58 : 0)).opacity(style == .unfold ? min(1, k * 3) : 1)
            if style == .dawn { Rectangle().fill(Theme.ink.opacity(0.35)).frame(height: 1) }
        }.frame(width: 60, height: 52).clipped().onAppear { withAnimation(.spring(response: style == .splash ? 0.5 : 0.6, dampingFraction: style == .splash ? 0.62 : 0.8).delay(0.12)) { t = 1 } }
    }
}
struct ArrivalCard: View {
    let url: URL, count: Int
    @ObservedObject var p = PhoneLink.shared
    var body: some View {
        HStack(spacing: 12) {
            Entrance(style: Tools.shared.phone.arrival, picture: p.picture, icon: NSWorkspace.shared.icon(forFile: url.path))
            VStack(alignment: .leading, spacing: 1) { Text(count > 1 ? "\(count) things arrived" : url.lastPathComponent).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle); Text("From your phone").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }
            Spacer(minLength: 0)
        }.frame(height: 54).accessibilityElement(children: .ignore).accessibilityLabel(count > 1 ? "\(count) things arrived from your phone" : "\(url.lastPathComponent) arrived from your phone").accessibilityAddTraits(.isButton)
    }
}

/// A spot at one side of the screen that slides out while files are dragged there, for passing them to the phone.
final class EdgeDrop {
    static let shared = EdgeDrop()
    private var panel: NSPanel?
    private static var size: NSSize { NSSize(width: 132, height: (190 * min(1.8, max(0.7, Tools.shared.phone.zone))).rounded()) }
    /// Close enough to the side for the spot to come out.
    static func near(_ at: NSPoint, _ f: NSRect, left: Bool, reach: Double, zone: Double) -> Bool { (left ? at.x - f.minX : f.maxX - at.x) < CGFloat(reach) && abs(at.y - f.midY) < 95 * CGFloat(zone) + 165 }
    func dragged(_ at: NSPoint) {
        guard Tools.shared.has(.phone), Tools.shared.phone.edge, let s = NSScreen.screens.first(where: { $0.frame.contains(at) }) else { return }
        let f = s.frame, p = Tools.shared.phone, near = Self.near(at, f, left: p.left, reach: p.reach, zone: p.zone)
        if near, panel == nil { show(f) } else if !near, panel != nil, (p.left ? at.x - f.minX : f.maxX - at.x) > Self.size.width + 60 { hide() }
    }
    private func show(_ f: NSRect) {
        let z = Self.size, r = NSRect(x: Tools.shared.phone.left ? f.minX : f.maxX - z.width, y: f.midY - z.height / 2, width: z.width, height: z.height)
        let w = NotchPanel(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.level = .statusBar; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        w.contentView = NotchHost(rootView: EdgeDropView()); w.orderFrontRegardless(); panel = w
    }
    func hide() { panel?.orderOut(nil); panel?.close(); panel = nil }
}
struct EdgeDropView: View {
    @State private var out = false
    @State private var over = false
    var body: some View {
        let left = Tools.shared.phone.left, shape = UnevenRoundedRectangle(topLeadingRadius: left ? 0 : 28, bottomLeadingRadius: left ? 0 : 28, bottomTrailingRadius: left ? 28 : 0, topTrailingRadius: left ? 28 : 0, style: .continuous)
        VStack(spacing: 8) { Image(systemName: "iphone").font(.system(size: 30, weight: .light)); Text(over ? "Let go" : "To your phone").font(.system(size: 12, weight: .semibold)) }
            .foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { ZStack { Glass(clear: false, corner: 28); Color.black.opacity(0.45); if over { Theme.ember.opacity(0.35) } }.clipShape(shape) }
            .overlay { shape.stroke(over ? Theme.ember : .white.opacity(0.25), lineWidth: 1.5) }
            .padding(left ? .trailing : .leading, 6).padding(.vertical, 6).offset(x: out ? 0 : left ? -140 : 140)
            .onAppear { withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { out = true } }
            .onDrop(of: [.fileURL], isTargeted: $over) { l in
                for p in l where p.canLoadObject(ofClass: URL.self) { _ = p.loadObject(ofClass: URL.self) { u, _ in if let u { DispatchQueue.main.async { PhoneLink.shared.offer([u]); if !PhoneLink.shared.visited { NotchManager.shared.open(.phone) } } } } }
                EdgeDrop.shared.hide(); return true
            }.environment(\.colorScheme, .dark)
    }
}

/// The choices on the Phone page and the Features page.
struct PhoneOptions: View {
    @ObservedObject var t = Tools.shared
    @ObservedObject var l = PhoneLink.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack { Text("Save to"); Spacer(); Text(l.folder.lastPathComponent).foregroundStyle(.secondary); Button("Choose…") { choose() }.controlSize(.small) }
            Toggle("Put what arrives on the shelf", isOn: $t.phone.shelf)
            Toggle("Show what arrives in Finder", isOn: $t.phone.reveal)
            Toggle("Copy what arrives, ready to paste", isOn: $t.phone.copy)
            Toggle(isOn: $t.phone.jpeg) { label("Turn HEIC photos into JPEG", "Opens in more apps. The HEIC goes to the Trash") }
            Toggle("Open links straight away", isOn: $t.phone.openLinks)
            HStack { Text("Entrance"); Spacer(); Picker("Entrance", selection: $t.phone.arrival) { ForEach(Arrival.allCases) { Text($0.title).tag($0) } }.labelsHidden().fixedSize() }
            Divider()
            Toggle(isOn: $t.phone.edge) { label("Drop spot at the edge", "Drag files to the side of the screen to pass them to your phone") }
            if t.phone.edge {
                HStack { Text("Side"); Spacer(); Picker("Side", selection: $t.phone.left) { Text("Left").tag(true); Text("Right").tag(false) }.pickerStyle(.segmented).labelsHidden().fixedSize() }
                slide("Height", $t.phone.zone, 0.7...1.8, "\(Int(t.phone.zone * 100))%"); slide("Comes out within", $t.phone.reach, 20...200, "\(Int(t.phone.reach)) pt")
            }
            Divider()
            Toggle(isOn: $t.phone.keep) { label("Remember my phones", "Works from a Home Screen bookmark whenever Onset is open. Otherwise the code changes each time and closes after 10 quiet minutes") }
            ForEach(l.devices) { d in HStack(spacing: 10) { Image(systemName: d.name.contains("iPad") ? "ipad" : "iphone").foregroundStyle(.secondary).frame(width: 18); label(d.name, "Last used \(d.last.formatted(.relative(presentation: .named)))"); Spacer(); Button("Remove") { l.remove(d) }.controlSize(.small) } }
            if t.phone.keep { Button("Make a new code and forget every phone") { PhoneLink.forgetSecret() }.controlSize(.small) }
            Text("Files go straight between your phone and this Mac, encrypted with a key that is only in the code you scan. Use a network you trust: someone in control of the Wi-Fi itself could change the page your phone opens.").font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.font(.system(size: 13))
    }
    private func choose() { let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true; p.directoryURL = l.folder; if p.runModal() == .OK, let u = p.url { t.phone.folder = u.path } }
}
