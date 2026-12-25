import AppKit
import SwiftUI

/// Links to files that stop working by themselves. Either this Mac hands the files over on your own Wi-Fi, sealed, or your own storage does it for anyone.
final class LinkDesk: ObservableObject {
    static let shared = LinkDesk()
    struct Share: Codable, Identifiable, Equatable {
        struct Item: Codable, Equatable { let path: String, name: String, size: Int64 }
        let id: String, key: Data, items: [Item], made: Date, until: Date, uses: Int, far: Bool
        var link: String, object: String?, taken = 0
        var title: String { items.count == 1 ? items[0].name : "\(items.count) files" }
    }
    static let spans = [10, 60, 1440, 10080]
    static func span(_ m: Int) -> String { switch m { case ..<60: return "\(m) minutes"; case 60: return "1 hour"; case ..<1440: return "\(m / 60) hours"; case 1440: return "1 day"; default: return "\(m / 1440) days" } }
    static let port: UInt16 = 47611, piece = 2_000_000

    @Published private(set) var open: [Share] = []
    /// How much of a file has reached the storage, from 0 to 1.
    @Published private(set) var sending: Double?
    @Published private(set) var problem: String?
    /// Links whose address changed because this Mac joined another network.
    @Published private(set) var moved: Set<String> = []
    private let store: UserDefaults?, fixed: String?, account: () -> Storage?
    private var porter: Porter?, at: (host: String, port: UInt16)?, clock: Timer?, upload: URLSessionTask?, waiting: [() -> Void] = []
    /// Files in the storage that still have to be deleted.
    private var ending: [String]
    // These belong to the porter's queue.
    private struct Taker { var last: Date, done: Bool }
    private var mine: [String: Share] = [:], takers: [String: [String: Taker]] = [:]

    /// A host of its own and no store are only for the checks.
    init(store: UserDefaults? = .standard, host: String? = nil, account: @escaping () -> Storage? = LinkDesk.saved) {
        self.store = store; fixed = host; self.account = account; ending = store?.stringArray(forKey: "links.ending") ?? []
    }
    /// Reads the secret from the keychain, so only when a link needs it.
    static func saved() -> Storage? { let s = Tools.shared.clip.share; return Storage(server: s.server, bucket: s.bucket, region: s.region, user: s.user, secret: Secrets.read("storage").map { String(decoding: $0, as: UTF8.self) } ?? "") }
    private var folder: URL { store == nil ? FileManager.default.temporaryDirectory.appendingPathComponent("onset-links", isDirectory: true) : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Onset/Links", isDirectory: true) }

    // MARK: Opening and closing

    func start() {
        guard open.isEmpty, let d = store?.data(forKey: "links.open"), let l = try? JSONDecoder().decode([Share].self, from: d) else { sweep(); return }
        open = l; tick(); if open.contains(where: { !$0.far }) { ready {} }; sweep()
    }
    /// Switching the tool off ends every link.
    func stop() { upload?.cancel(); upload = nil; sending = nil; problem = nil; open.forEach(end); shut() }
    private func shut() { porter?.close(); porter = nil; at = nil; moved = [] }

    /// Makes a link and copies it.
    func share(_ files: [URL], minutes: Int? = nil, far: Bool? = nil) {
        let s = Tools.shared.clip.share, fm = FileManager.default, l = files.filter { $0.isFileURL && fm.fileExists(atPath: $0.path) }, far = far ?? s.far, m = minutes ?? s.minutes
        guard !l.isEmpty else { if store != nil { Banner.shared.show("There is nothing on the shelf", symbol: "link") }; return }
        guard sending == nil else { return }; problem = nil; let id = PhoneLink.secret(), box = folder.appendingPathComponent(id, isDirectory: true); if far { sending = 0 }
        DispatchQueue.global(qos: .userInitiated).async {
            let got = Self.pack(l, box, one: far); DispatchQueue.main.async {
                guard let got else { self.fail("Those files couldn't be packed.", box); return }
                far ? self.lend(got, id, m, box) : self.give(got, id, m, s.uses, box)
            }
        }
    }
    /// Folders travel as a zip, and so does more than one file when there can only be one.
    static func pack(_ l: [URL], _ box: URL, one: Bool) -> [Share.Item]? {
        let fm = FileManager.default; func folder(_ u: URL) -> Bool { (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false }
        func item(_ u: URL) -> Share.Item { .init(path: u.path, name: u.lastPathComponent.precomposedStringWithCanonicalMapping, size: Int64((try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)) }
        func zip(_ from: URL, _ name: String) -> URL? {
            var z = box.appendingPathComponent(name + ".zip"), n = 2; while fm.fileExists(atPath: z.path) { z = box.appendingPathComponent("\(name) \(n).zip"); n += 1 }
            guard (try? fm.createDirectory(at: box, withIntermediateDirectories: true)) != nil else { return nil }
            return run("/usr/bin/ditto", ["-ck", "--sequesterRsrc", "--keepParent", from.path, z.path]).code == 0 ? z : nil
        }
        guard one, l.count > 1 else { var out: [Share.Item] = []; for u in l { if folder(u) { guard let z = zip(u, u.lastPathComponent) else { return nil }; out.append(item(z)) } else { out.append(item(u)) } }; return out }
        let all = box.appendingPathComponent("Files"); guard (try? fm.createDirectory(at: all, withIntermediateDirectories: true)) != nil else { return nil }
        for u in l { do { try fm.copyItem(at: u, to: FinderHelp.free(u.lastPathComponent, in: all)) } catch { return nil } }
        guard let z = zip(all, "Files") else { return nil }; try? fm.removeItem(at: all); return [item(z)]
    }
    private func fail(_ s: String, _ box: URL) { sending = nil; upload = nil; problem = s; try? FileManager.default.removeItem(at: box); if store != nil { Activities.shared.present(.notice("link", "No link was made", "Check Features", warn: true), for: 4) } }

    // MARK: On the same Wi-Fi

    private func give(_ items: [Share.Item], _ id: String, _ m: Int, _ uses: Int, _ box: URL) {
        ready { [self] in
            guard let a = at else { fail("This Mac isn't on a network right now.", box); return }; let k = PhoneSeal.key(), now = Date()
            add(Share(id: id, key: k, items: items, made: now, until: now + Double(m) * 60, uses: uses, far: false, link: Self.near(a, id, k), object: nil), m)
        }
    }
    static func near(_ a: (host: String, port: UInt16), _ id: String, _ k: Data) -> String { "http://\(a.host):\(a.port)/\(id)#\(PhoneSeal.words(k))" }
    /// Opens the way in, once.
    private func ready(_ then: @escaping () -> Void) {
        if at != nil { then(); return }; waiting.append(then); guard porter == nil else { return }
        func go() { let l = waiting; waiting = []; l.forEach { $0() } }
        guard let h = fixed ?? PhoneLink.address() else { go(); return }
        let p = Porter(limit: 4096) { [weak self] a, d in self?.answer(a, d) ?? .init(code: 404) }; porter = p
        p.open(inside: h == "127.0.0.1", port: fixed == nil ? Self.port : nil) { [weak self] n in guard let self, self.porter === p else { return }; if let n { self.at = (h, n); self.rename() } else { self.porter = nil }; go() }
    }
    /// Links kept from before, or made on another network, get the address this Mac has now.
    private func rename() {
        guard let a = at else { return }
        for i in open.indices where !open[i].far { let n = Self.near(a, open[i].id, open[i].key); if open[i].link != n { open[i].link = n; moved.insert(open[i].id) } }; hand()
    }
    private func hand() { let l = Dictionary(uniqueKeysWithValues: open.filter { !$0.far }.map { ($0.id, $0) }); porter?.q.async { self.mine = l; self.takers = self.takers.filter { k, _ in l[String(k.prefix(32))] != nil } }; keep() }
    private func keep() { guard let store else { return }; if open.isEmpty { store.removeObject(forKey: "links.open") } else if let j = try? JSONEncoder().encode(open) { store.set(j, forKey: "links.open") }; store.set(ending, forKey: "links.ending") }

    /// Runs on the porter's queue. The files themselves only ever leave sealed, with the key that is in the link.
    private func answer(_ a: PhoneAsk, _ d: Data) -> Porter.Reply {
        guard let t = a.path.first, t.count == 32 else { return .init(code: 404) }; let gone = Porter.Reply(code: 404, type: Porter.html, body: Data(LinkPage.ended.utf8), more: Porter.strict)
        guard let s = mine[t], s.until > Date() else { return a.method == "GET" ? gone : .init(code: 404) }
        if a.method == "GET", a.path.count == 1 { return .init(type: Porter.html, body: Data(LinkPage.html.utf8), more: Porter.strict) }
        guard a.method == "POST", a.path.count == 2, a.path[1] == "box" else { return .init(code: 404) }
        guard let (h, _) = PhoneSeal.open(d, s.key, "link:ask").flatMap(PhoneSeal.unpack) else { return .init(code: 403) }; let mark = "link:answer:" + PhoneSeal.hex(d.prefix(12))
        func say(_ o: [String: Any], _ b: Data = Data()) -> Porter.Reply { PhoneSeal.close(PhoneSeal.pack(o, b), s.key, mark).map { .init(type: "application/octet-stream", body: $0) } ?? .init(code: 400) }
        switch h["k"] as? String {
        case "list": return say(["files": s.items.map { ["name": $0.name, "size": $0.size] as [String: Any] }, "left": max(0, s.until.timeIntervalSinceNow), "whole": s.until.timeIntervalSince(s.made)])
        case "get":
            guard let f = h["f"] as? Int, s.items.indices.contains(f), let i = h["i"] as? Int, i >= 0, let w = h["who"] as? String, w.count == 16 else { return say(["e": "order"]) }
            guard take(s, f, w) else { return say(["e": "used"]) }
            guard let (d, last) = Self.read(s.items[f].path, i) else { return say(["e": "gone"]) }
            if last { done(s, f, w) }; let kind = PhonePageKinds.of(s.items[f].name); return say(["last": last, "type": kind], d)
        default: return say(["e": "order"])
        }
    }
    static func read(_ path: String, _ i: Int) -> (Data, Bool)? {
        guard let f = FileHandle(forReadingAtPath: path) else { return nil }; defer { try? f.close() }; let from = UInt64(i) * UInt64(piece)
        guard let n = try? f.seekToEnd(), from <= n, (try? f.seek(toOffset: from)) != nil else { return nil }; return ((try? f.read(upToCount: piece)) ?? Data(), from + UInt64(piece) >= n)
    }
    /// Whoever starts a download holds a place, so two people can't both be the only one. A download that stops for ten minutes gives its place back.
    private func take(_ s: Share, _ f: Int, _ who: String) -> Bool {
        let k = s.id + ".\(f)", now = Date(); var l = (takers[k] ?? [:]).filter { $0.value.done || now.timeIntervalSince($0.value.last) < 600 }
        if l[who] == nil { guard s.uses == 0 || l.count < s.uses, l.count < 10_000 else { takers[k] = l; return false }; l[who] = Taker(last: now, done: false) } else { l[who]?.last = now }
        takers[k] = l; return true
    }
    private func done(_ s: Share, _ f: Int, _ who: String) {
        let k = s.id + ".\(f)"; guard takers[k]?[who]?.done == false else { return }; takers[k]?[who]?.done = true
        let full = s.uses > 0 && s.items.indices.allSatisfy { i in (takers[s.id + ".\(i)"] ?? [:]).values.filter(\.done).count >= s.uses }
        DispatchQueue.main.async { if let i = self.open.firstIndex(where: { $0.id == s.id }) { self.open[i].taken += 1; self.keep() }
            // A moment longer, in case the last piece has to be sent again.
            if full { DispatchQueue.main.asyncAfter(deadline: .now() + 20) { if let x = self.open.first(where: { $0.id == s.id }) { self.end(x) } } } }
    }

    // MARK: From your own storage

    private func lend(_ items: [Share.Item], _ id: String, _ m: Int, _ box: URL) {
        guard let a = account() else { fail("Add your storage first, under Links that expire.", box); return }
        guard let f = items.first, f.size <= Storage.largest else { fail("That is more than 5 GB, the most one upload can be.", box); return }
        let o = "onset/\(id)/\(f.name)", now = Date()
        // Written down first, so a file never stays behind if Onset closes halfway.
        ending.append(o); keep()
        upload = a.send(URL(fileURLWithPath: f.path), as: o, { self.sending = $0 }) { [self] bad in
            guard sending != nil else { sweep(); return }; let secs = min(m * 60, Storage.longest)
            guard bad == nil, let u = a.link(o, name: f.name, seconds: secs) else { fail(bad ?? "That storage address isn't right.", box); sweep(); return }
            sending = nil; upload = nil; ending.removeAll { $0 == o }; try? FileManager.default.removeItem(at: box)
            add(Share(id: id, key: Data(), items: items, made: now, until: Date() + Double(secs), uses: 0, far: true, link: u.absoluteString, object: o), m)
        }
    }
    func cancel() { sending = nil; upload?.cancel(); upload = nil }
    /// Deletes what should be gone from the storage. Whatever fails is tried again later.
    private func sweep() {
        guard !ending.isEmpty, sending == nil, let a = account() else { return }
        for o in ending { a.remove(o) { ok in if ok { self.ending.removeAll { $0 == o }; self.keep() } } }
    }

    // MARK: The list

    private func add(_ s: Share, _ m: Int) {
        open.insert(s, at: 0); hand(); copy(s); if clock == nil { tick() }
        if store != nil { Activities.shared.present(.notice("link", "Link copied", Self.span(m), warn: false), for: 3.5) }
    }
    func copy(_ s: Share) { guard store != nil else { return }; NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s.link, forType: .string); moved.remove(s.id) }
    func end(_ s: Share) {
        open.removeAll { $0.id == s.id }; moved.remove(s.id); try? FileManager.default.removeItem(at: folder.appendingPathComponent(s.id)); if let o = s.object { ending.append(o) }; hand(); if s.object != nil { sweep() }
        if !open.contains(where: { !$0.far }) { shut() }; if open.isEmpty { clock?.invalidate(); clock = nil }
    }
    private func tick() {
        for s in open where s.until <= Date() { end(s) }; clock?.invalidate(); clock = nil; guard !open.isEmpty || !ending.isEmpty else { return }
        if fixed == nil, let a = at, let h = PhoneLink.address(), h != a.host { at = (h, a.port); rename() } else if at == nil, open.contains(where: { !$0.far }) { ready {} }
        let next = min(60, max(1, open.map(\.until.timeIntervalSinceNow).min() ?? 60)); clock = Timer.scheduledTimer(withTimeInterval: next, repeats: false) { [weak self] _ in self?.tick() }; clock?.tolerance = next > 10 ? 2 : 0.2
    }
    /// For pictures only.
    func pose(_ l: [Share]) { open = l }
}
enum PhonePageKinds { static func of(_ n: String) -> String { ["jpg": "image/jpeg", "jpeg": "image/jpeg", "png": "image/png", "gif": "image/gif", "heic": "image/heic", "webp": "image/webp", "pdf": "application/pdf"][(n as NSString).pathExtension.lowercased()] ?? "application/octet-stream" } }

/// The word on the shelf that makes a link, with how long it should last.
struct LinkWord: View {
    @ObservedObject var l = LinkDesk.shared
    @ObservedObject var s = Shelf.shared
    var body: some View {
        if let p = l.sending { Word("Sending \(Int(p * 100))%") { l.cancel() }.help("Click to stop") }
        else {
            Menu { ForEach(LinkDesk.spans, id: \.self) { m in Button("For \(LinkDesk.span(m))") { l.share(s.files, minutes: m) } }
                if !l.open.isEmpty { Divider(); ForEach(l.open) { x in Menu(x.title) { Button("Copy again") { l.copy(x) }; Button("End now") { l.end(x) } } } }
            } label: { Text("Link").font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.accent) }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().help("Copy a link that expires").accessibilityLabel("Copy a link that expires")
        }
    }
}
struct LinkOptions: View {
    @ObservedObject var t = Tools.shared
    @ObservedObject var l = LinkDesk.shared
    @State private var secret = ""
    @State private var known = false
    @State private var said: String?
    @State private var checking = false
    private func small(_ s: String) -> some View { Text(s).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    private func line(_ n: String, _ v: WritableKeyPath<ClipPrefs.Share, String>, _ hint: String) -> some View { HStack { Text(n).font(.system(size: 12.5)); Spacer(); TextField(hint, text: Binding(get: { t.clip.share[keyPath: v] }, set: { t.clip.share[keyPath: v] = $0 })).textFieldStyle(.roundedBorder).frame(width: 270).controlSize(.small).accessibilityLabel(n) } }
    var body: some View {
        if !l.open.isEmpty { VStack(alignment: .leading, spacing: 9) { ForEach(l.open) { x in LinkRow(s: x) } } }
        if let p = l.sending { HStack { ProgressView(value: p); Button("Stop") { l.cancel() }.controlSize(.small) } }
        if let p = l.problem { Text(p).font(.system(size: 12)).foregroundStyle(Theme.ember).fixedSize(horizontal: false, vertical: true) }
        HStack { Text("Works for").font(.system(size: 12.5)); Spacer(); Picker("Works for", selection: $t.clip.share.far) { Text("People on the same Wi-Fi").tag(false); Text("Anyone, through your storage").tag(true) }.labelsHidden().frame(width: 230, alignment: .trailing).controlSize(.small) }
        HStack { Text("Usually ends after").font(.system(size: 12.5)); Spacer(); Picker("Usually ends after", selection: $t.clip.share.minutes) { ForEach(LinkDesk.spans, id: \.self) { Text(LinkDesk.span($0)).tag($0) } }.labelsHidden().frame(width: 130, alignment: .trailing).controlSize(.small) }
        if !t.clip.share.far {
            HStack { Text("Downloads of each file").font(.system(size: 12.5)); Spacer(); Picker("Downloads of each file", selection: $t.clip.share.uses) { Text("No limit").tag(0); ForEach([1, 2, 5, 10], id: \.self) { Text("\($0)").tag($0) } }.labelsHidden().frame(width: 130, alignment: .trailing).controlSize(.small) }
            small("This Mac hands the files over itself, encrypted. It has to be awake, with Onset open, and the other person on the same Wi-Fi.")
        } else {
            line("Server", \.server, "https://….r2.cloudflarestorage.com"); line("Bucket", \.bucket, "my-files"); line("Region", \.region, "auto"); line("Access key", \.user, "")
            HStack { Text("Secret key").font(.system(size: 12.5)); Spacer(); SecureField(known ? "Saved in your keychain" : "", text: $secret).textFieldStyle(.roundedBorder).frame(width: 200).controlSize(.small).onSubmit(save); Button(known && secret.isEmpty ? "Forget" : "Save") { known && secret.isEmpty ? forget() : save() }.controlSize(.small).frame(width: 62, alignment: .trailing) }
            HStack { if let s = said { Text(s).font(.system(size: 12)).foregroundStyle(s == Self.fine ? AnyShapeStyle(Theme.accentDeep) : AnyShapeStyle(Theme.ember)).fixedSize(horizontal: false, vertical: true) }; Spacer(); Button(checking ? "Checking…" : "Check") { check() }.controlSize(.small).disabled(checking || !known) }
            small("Any storage that works like Amazon S3, such as Cloudflare R2 or Backblaze B2. The file goes from this Mac to your storage, so the link works while the Mac sleeps. Anyone with the link can open it. Onset deletes the file once the link ends, the next time this Mac is awake.").onAppear { known = t.clip.share.user.isEmpty ? false : UserDefaults.standard.bool(forKey: "links.secret") }
        }
    }
    private static let fine = "Your storage works."
    private func save() { guard !secret.isEmpty else { return }; if Secrets.write(Data(secret.utf8), "storage") { UserDefaults.standard.set(true, forKey: "links.secret"); known = true; secret = ""; said = nil } else { said = "Your keychain didn't save it." } }
    private func forget() { Secrets.write(nil, "storage"); UserDefaults.standard.removeObject(forKey: "links.secret"); known = false; said = nil }
    private func check() { guard let a = LinkDesk.saved() else { said = "Fill in the server, the bucket and both keys."; return }; checking = true; said = nil; a.check { bad in checking = false; said = bad ?? Self.fine } }
}
struct LinkRow: View {
    let s: LinkDesk.Share
    @ObservedObject var l = LinkDesk.shared
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: s.far ? "globe" : "wifi").foregroundStyle(.secondary).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.title).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 4) { Text("Ends"); Text(s.until, style: .relative); if !s.far { Text("· \(s.taken) downloaded") }; if l.moved.contains(s.id) { Text("· The address changed, copy it again").foregroundStyle(Theme.ember) } }.font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8); Button("Copy") { l.copy(s) }.controlSize(.small); Button("End now") { l.end(s) }.controlSize(.small)
        }
    }
}
