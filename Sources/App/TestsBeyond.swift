import AppKit
import AVFoundation
import CryptoKit
import SwiftUI
import Vision
import WebKit

/// The four tools that needed a way around: one display off, links that end, AirPlay for one app and moving covers.
/// Nothing here touches a real display, your keychain items, this Mac's sound or anything outside it.
extension SelfTest {
    static func beyond(_ base: URL) { let b = base.appendingPathComponent("beyond"); try! FileManager.default.createDirectory(at: b, withIntermediateDirectories: true); screens(); links(b); storage(b); cast(b); covers(); keeper() }
    private static func until(_ s: Double = 6, _ ok: () -> Bool) { let end = Date() + s; while !ok(), Date() < end { Snapshots.pump(0.05) } }

    private static func screens() {
        let a = ScreenRule.Seen(id: 1, lit: true), b = ScreenRule.Seen(id: 2, lit: true), dark = ScreenRule.Seen(id: 2, lit: false)
        check("the last lit display can't be switched off", ScreenRule.may(1, [a, b]) && !ScreenRule.may(1, [a]) && !ScreenRule.may(1, [a, dark]) && !ScreenRule.may(2, [a, dark]) && !ScreenRule.may(9, [a, b]))
        check("displays come back when none is lit", ScreenRule.stranded([dark]) && ScreenRule.stranded([]) && !ScreenRule.stranded([a, dark]))
        check("the guard only knows its own three jobs", Sentry.read("screen:5") == .screen(5) && Sentry.read("light:5:0.6") == .light(5, 0.6) && Sentry.read("light:5:9") == .light(5, 1) && Sentry.read("lock") == .lock && ["", "screen", "screen:x", "light:5", "lock:1", "rm:/", "screen:-1", "light:5:0.6:7"].allSatisfy { Sentry.read($0) == nil })
        // A job it doesn't know, so it does nothing here but wait and leave.
        let s = Sentry(["nothing"]); Snapshots.pump(0.4); let was = s?.alive == true; s?.dismiss(); until(3) { s?.alive == false }; check("the guard waits, and leaves when all is well", was && s?.alive == false)
        let p = Process(), way = Pipe(); p.executableURL = Bundle.main.executableURL; p.arguments = ["--sentry"]; p.standardInput = way; try? p.run(); Snapshots.pump(0.4); let on = p.isRunning; try? way.fileHandleForWriting.close(); until(3) { !p.isRunning }; check("the guard notices when Onset is gone", on && !p.isRunning)
        let q = Process(); q.executableURL = Bundle.main.executableURL; q.arguments = ["--display", "on", "nothing"]; try? q.run(); until(3) { !q.isRunning }; check("the display helper leaves when it isn't told which display", !q.isRunning && q.terminationStatus == 2); if q.isRunning { q.terminate() }
        ScreenSwitch.shared.turnOff(CGMainDisplayID(), name: "Main"); check("checks never switch a real display off", ScreenSwitch.shared.off.isEmpty)
    }

    private static func links(_ base: URL) {
        let fm = FileManager.default, d = LinkDesk(store: nil, host: "127.0.0.1", account: { nil }), big = base.appendingPathComponent("Holiday film é.mov"), small = base.appendingPathComponent("Note.txt"), box = base.appendingPathComponent("A folder")
        let bytes = Data((0..<4_300_000).map { UInt8(truncatingIfNeeded: $0 &* 13) }); try! bytes.write(to: big); try! Data("hello".utf8).write(to: small); try! fm.createDirectory(at: box, withIntermediateDirectories: true); try! Data("x".utf8).write(to: box.appendingPathComponent("x"))
        let post = base.appendingPathComponent("post")
        func curl(_ u: String, _ more: [String] = []) -> (Int, Data) { let o = Onset.run("/usr/bin/curl", ["-s", "--max-time", "8", "-w", "\n%{http_code}"] + more + [u]).out; guard let c = o.lastIndex(of: 10) else { return (0, Data()) }; return (Int(String(decoding: o[(c + 1)...], as: UTF8.self)) ?? 0, Data(o[..<c])) }
        func at(_ s: LinkDesk.Share) -> String { String(s.link.split(separator: "#")[0]) }
        func ask(_ s: LinkDesk.Share, _ h: [String: Any], key: Data? = nil) -> (code: Int, head: [String: Any], body: Data) {
            let k = key ?? s.key, m = Seal.close(Seal.pack(h), k, "link:ask")!; try! m.write(to: post); let r = curl(at(s) + "/box", ["-X", "POST", "-H", "Expect:", "--data-binary", "@" + post.path])
            guard r.0 == 200, let (o, b) = Seal.open(r.1, k, "link:answer:" + Seal.hex(m.prefix(12))).flatMap(Seal.unpack) else { return (r.0, [:], Data()) }; return (r.0, o, b)
        }
        func who(_ n: Int) -> String { String(format: "%016x", n) }
        Tools.shared.clip.share.uses = 0; d.share([big, small, box], minutes: 60, far: false); until { d.open.count == 1 }
        guard let s = d.open.first else { check("makes a link", false, d.problem ?? "timed out"); return }
        check("a link lists its files, with folders zipped", s.items.map(\.name) == ["Holiday film é.mov", "Note.txt", "A folder.zip"] && s.id.count == 32 && s.key.count == 32)
        let page = curl(at(s)); check("the link opens a page", page.0 == 200 && String(decoding: page.1, as: UTF8.self).contains("<html") && !String(decoding: page.1, as: UTF8.self).contains(Seal.words(s.key)))
        let root = at(s).replacingOccurrences(of: "/" + s.id, with: ""); check("nobody gets in without the whole link", curl(root).0 == 404 && curl(root + "/" + Net.secret()).0 == 404 && curl(at(s) + "/x").0 == 404 && ask(s, ["k": "list"], key: Seal.key()).code == 403 && curl(at(s) + "/box").0 == 404)
        let list = ask(s, ["k": "list"]).head; check("the page is told what there is and how long it lasts", (list["files"] as? [[String: Any]])?.count == 3 && (list["left"] as? Double).map { $0 > 3590 && $0 <= 3600 } == true && list["whole"] as? Double == 3600, "\(list)")
        let parts = (0..<3).map { ask(s, ["k": "get", "f": 0, "i": $0, "who": who(1)]) }; check("a large file arrives whole", parts.map(\.body).reduce(Data(), +) == bytes && parts.map { $0.head["last"] as? Bool } == [false, false, true])
        check("nothing else on the Mac can be asked for", ["order", "order", "order", "gone"] == [["k": "get", "f": 9, "i": 0, "who": who(1)], ["k": "get", "f": -1, "i": 0, "who": who(1)], ["k": "get", "f": 0, "i": 0, "who": "x"], ["k": "get", "f": 1, "i": 7, "who": who(1)]].map { ask(s, $0).head["e"] as? String ?? "" })
        until { d.open.first?.taken == 1 }; check("finished downloads are counted", d.open.first?.taken == 1)

        // One download only.
        Tools.shared.clip.share.uses = 1; d.share([big], minutes: 10, far: false); until { d.open.count == 2 }; let one = d.open[0]
        let first = ask(one, ["k": "get", "f": 0, "i": 0, "who": who(1)]).head, second = ask(one, ["k": "get", "f": 0, "i": 0, "who": who(2)]).head, rest = (1..<3).map { ask(one, ["k": "get", "f": 0, "i": $0, "who": who(1)]).body.count }.reduce(0, +), late = ask(one, ["k": "get", "f": 0, "i": 0, "who": who(3)]).head
        check("a link for one download serves one person", first["e"] == nil && second["e"] as? String == "used" && rest == 2_300_000 && late["e"] as? String == "used", "\(second) \(rest) \(late)")
        Tools.shared.clip.share.uses = 0

        // The real page, in the engine Safari uses.
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 390, height: 760)); func js(_ s: String) -> Any? { var out: Any?, done = false; web.evaluateJavaScript(s) { v, _ in out = v; done = true }; until { done }; return out }
        web.load(URLRequest(url: URL(string: s.link)!)); until { js("document.querySelectorAll('#list button').length") as? Int == 3 }
        check("the page shows the files and the time left", js("document.getElementById('say').textContent") as? String == "3 files" && (js("document.getElementById('more').textContent") as? String)?.hasPrefix("This link ends in 59 minutes") == true, js("document.getElementById('say').textContent + ' / ' + document.getElementById('more').textContent") as? String ?? "")
        _ = js("(() => { const make = URL.createObjectURL; URL.createObjectURL = b => { b.arrayBuffer().then(x => { const a = new Uint8Array(x); window.sum = a.length + ':' + a.every((v, i) => v === (i * 13 & 255)) }); return make.call(URL, b) }; HTMLAnchorElement.prototype.click = function () { window.saved = this.download } })(); document.querySelector('#list button').click(); 1")
        until(10) { js("window.sum || ''") as? String != "" }; check("the page saves a file whole, under its own name", js("window.sum + ' ' + window.saved") as? String == "4300000:true Holiday film é.mov", js("window.sum + ' ' + window.saved + ' ' + document.getElementById('list').textContent") as? String ?? "")
        web.load(URLRequest(url: URL(string: at(s) + "?x")!)); until { js("document.getElementById('say').textContent") as? String == "Part of this link is missing" }; check("a link cut short says so", js("document.getElementById('say').textContent") as? String == "Part of this link is missing")

        try! fm.removeItem(at: small); check("a file that was deleted is gone from the link", ask(s, ["k": "get", "f": 1, "i": 0, "who": who(4)]).head["e"] as? String == "gone")
        d.end(s); Snapshots.pump(0.2); let after = curl(at(s)); check("ending a link shuts it", after.0 == 404 && String(decoding: after.1, as: UTF8.self).contains("This link has ended") && ask(s, ["k": "list"]).code == 404 && d.open.count == 1)
        check("the zip made for a link goes with it", !fm.fileExists(atPath: s.items[2].path)); web.stopLoading()
        d.stop(); Snapshots.pump(0.3); check("with no links left, nothing listens", curl(root).0 == 0 && d.open.isEmpty)
        // One kept from before, that ends by itself while this one runs.
        let kept = "onset-test-links", book = UserDefaults(suiteName: kept)!; defer { book.removePersistentDomain(forName: kept); try? fm.removeItem(at: fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences/\(kept).plist")) }
        let old = LinkDesk.Share(id: Net.secret(), key: Seal.key(), items: [.init(path: big.path, name: "a.mov", size: 1)], made: Date(), until: Date() + 3, uses: 0, far: false, link: "http://old/x", object: nil), stale = LinkDesk.Share(id: Net.secret(), key: Seal.key(), items: [], made: Date() - 60, until: Date() - 1, uses: 0, far: false, link: "http://old/y", object: nil)
        book.set(try? JSONEncoder().encode([old, stale]), forKey: "links.open"); let e = LinkDesk(store: book, host: "127.0.0.1", account: { nil }); e.start(); until(2) { e.moved.contains(old.id) }
        let back = e.open.first; check("links survive a relaunch, except those that ended", e.open.count == 1 && back?.id == old.id && back.map { ask($0, ["k": "list"]).code } == 200); until(6) { e.open.isEmpty }; check("a link ends by itself when its time is up", back != nil && e.open.isEmpty && book.data(forKey: "links.open") == nil); e.stop()
        check("lengths of time read well", [10, 60, 120, 1440, 10080].map(LinkDesk.span) == ["10 minutes", "1 hour", "2 hours", "1 day", "7 days"])
    }

    /// Storage that lives in this process. It works out every signature again by itself and refuses what doesn't match.
    private static func storage(_ base: URL) {
        // The example Amazon publishes with its documentation. These keys are made up by Amazon and open nothing.
        let day = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: TimeZone(identifier: "UTC"), year: 2013, month: 5, day: 24).date!, demo = Storage(server: "https://examplebucket.s3.amazonaws.com", bucket: "", region: "us-east-1", user: "AKIAIOSFODNN7EXAMPLE", secret: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY")
        let sign = demo?.address("GET", "test.txt", seconds: 86400, now: day)?.absoluteString ?? ""; check("signs addresses exactly as Amazon's own example does", sign.hasSuffix("X-Amz-Signature=aeeed9bbccd4d02ee5c0109b86d86835f995330da4c265957d157751f604d404") && sign.contains("X-Amz-Credential=AKIAIOSFODNN7EXAMPLE%2F20130524%2Fus-east-1%2Fs3%2Faws4_request"), sign)
        func made(_ s: String, _ b: String = "b", _ u: String = "u", _ k: String = "k") -> Storage? { Storage(server: s, bucket: b, region: "", user: u, secret: k) }
        check("a storage address must be safe and complete", made("http://example.com") == nil && made("") == nil && made("https://x.com", "b", "") == nil && made("https://x.com", "b", "u", "") == nil && made("https://x.com/b/c") == nil && made("https://x.com/other") == nil && made("https://x.com?a=b") == nil && made("https://me@x.com") == nil && made(" x.r2.cloudflarestorage.com/b/ ")?.server.absoluteString == "https://x.r2.cloudflarestorage.com" && made("https://x.com/b", "")?.bucket == "b" && made("https://x.com")?.region == "auto")
        check("a signed address lasts seven days at most", demo?.address("GET", "a", seconds: 9_999_999)?.absoluteString.contains("X-Amz-Expires=604800&") == true)
        var kept: [String: Data] = [:], port: UInt16 = 0, deny = false; let key = "a made-up secret"
        func right(_ a: WebAsk) -> Bool { // worked out from what arrived, not from what was sent
            guard let sig = a.query["X-Amz-Signature"], let at = a.query["X-Amz-Date"], a.query["X-Amz-Credential"] == "tester/\(at.prefix(8))/auto/s3/aws4_request" else { return false }
            let q = a.query.filter { $0.key != "X-Amz-Signature" }.map { Storage.safe($0.key) + "=" + Storage.safe($0.value) }.sorted().joined(separator: "&"), c = [a.method, "/" + a.path.map(Storage.safe).joined(separator: "/"), q, "host:127.0.0.1:\(port)\n", "host", "UNSIGNED-PAYLOAD"].joined(separator: "\n")
            func mac(_ k: Data, _ s: String) -> Data { Data(HMAC<SHA256>.authenticationCode(for: Data(s.utf8), using: SymmetricKey(data: k))) }
            let k = ["auto", "s3", "aws4_request"].reduce(mac(Data(("AWS4" + key).utf8), String(at.prefix(8)))) { mac($0, $1) }; return Seal.hex(mac(k, "AWS4-HMAC-SHA256\n\(at)\n\(at.prefix(8))/auto/s3/aws4_request\n" + Seal.hex(Data(SHA256.hash(data: Data(c.utf8)))))) == sig
        }
        let shop = Porter(limit: 20_000_000) { a, d in
            guard right(a), !deny, a.path.first == "files" else { return .init(code: 403) }; let n = a.path.dropFirst().joined(separator: "/")
            switch a.method { case "PUT": kept[n] = d; return .init(); case "GET": return kept[n].map { .init(type: a.query["response-content-disposition"] ?? "", body: $0) } ?? .init(code: 404); case "DELETE": kept[n] = nil; return .init(); default: return .init(code: 400) }
        }
        shop.open(inside: true) { port = $0 ?? 0 }; until { port != 0 }; let acct = Storage(server: "http://127.0.0.1:\(port)", bucket: "files", region: "", user: "tester", secret: key)
        var said: String?? = nil; acct?.check { said = .some($0) }; until { said != nil }; check("the storage check sends, reads and deletes a file", said == .some(.none) && kept.isEmpty, "\(said ?? "no answer")")
        said = nil; Storage(server: "http://127.0.0.1:\(port)", bucket: "files", region: "", user: "tester", secret: "wrong")?.check { said = .some($0) }; until { said != nil }; check("a wrong secret is refused and explained", (said ?? nil)?.contains("refused the key") == true)
        let d = LinkDesk(store: nil, host: "127.0.0.1", account: { acct }), f = base.appendingPathComponent("Überblick 2026 (final).pdf"), g = base.appendingPathComponent("b.txt"); try! Data("pdf".utf8).write(to: f); try! Data("b".utf8).write(to: g)
        d.share([f], minutes: 60, far: true); until { !d.open.isEmpty }; let s = d.open.first, got = s.map { Onset.run("/usr/bin/curl", ["-s", "-i", "--max-time", "8", $0.link]).out } ?? Data(), text = String(decoding: got, as: UTF8.self)
        check("a link through your storage works for anyone", s?.far == true && s?.link.contains("X-Amz-Expires=3600&") == true && text.hasSuffix("pdf") && text.contains("attachment; filename*=UTF-8''%C3%9Cberblick%202026%20%28final%29.pdf"), text)
        check("a changed link is refused", s.map { String(decoding: Onset.run("/usr/bin/curl", ["-s", "-i", "--max-time", "8", $0.link.replacingOccurrences(of: "Expires=3600", with: "Expires=9600")]).out, as: UTF8.self) }?.contains("403") == true)
        if let s { d.end(s) }; until { kept.isEmpty }; check("the file leaves the storage when the link ends", kept.isEmpty)
        d.share([f, g], minutes: 60, far: true); until { !d.open.isEmpty }; check("several files go up as one zip", kept.count == 1 && kept.keys.first?.hasSuffix("/Files.zip") == true && kept.values.first?.prefix(2) == Data("PK".utf8)); d.stop(); until { kept.isEmpty }
        deny = true; d.share([f], minutes: 60, far: true); until { d.problem != nil }; check("a failed upload makes no link", d.open.isEmpty && d.problem?.contains("refused") == true); shop.close()
    }

    private static func cast(_ base: URL) {
        let p = SoundPipe(); var a = [Float](repeating: 0, count: 2000), out = [Float](repeating: 0, count: 2000), fine = true, n: Float = 0
        for _ in 0..<400 { for i in 0..<1000 { a[2 * i] = n + Float(i); a[2 * i + 1] = -n - Float(i) }; p.put(a, frames: 1000, channels: 2); fine = fine && p.take(&out, 1000) == 1000 && out == a; n += 1000 }
        check("sound passes between threads in order", fine && p.waiting == 0 && p.take(&out, 10) == 0); p.put(a, frames: 300, channels: 1); check("one channel becomes two", p.take(&out, 300) == 300 && out[0] == out[1] && out[2] == a[1] && out[3] == a[1])
        for _ in 0..<200 { p.put(a, frames: 1000, channels: 2) }; check("a full pipe drops sound instead of breaking", p.waiting <= SoundPipe.room && p.waiting > SoundPipe.room - 1001)
        let l = CastStream.list([(7, 1.0), (8, 1.02)]); check("the list of pieces is one a player can read", l.contains("#EXT-X-MEDIA-SEQUENCE:7\n") && l.contains("#EXT-X-TARGETDURATION:2\n") && l.contains("#EXTINF:1.02000,\n8.m4s") && !l.contains("ENDLIST"))
        // A made-up tone goes in, and a muted player plays it. Nothing is heard.
        let s = CastStream(rate: 48000); var u: URL?, bad = false; s.ready = { u = $0; bad = $0 == nil }; guard s.start() else { check("the stream starts", false); return }
        var at = 0; let t0 = CACurrentMediaTime(), feed = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { _ in while Double(at) / 48000 < CACurrentMediaTime() - t0 { for i in 0..<480 { let v = Float(0.3 * sin(2 * .pi * 440 * Double(at + i) / 48000)); a[2 * i] = v; a[2 * i + 1] = v }; s.pipe.put(a, frames: 480, channels: 2); at += 480 } }
        until(8) { u != nil || bad }; guard let u else { feed.invalidate(); check("the stream starts", false); s.stop(); return }
        check("only this Mac can open the stream", u.host == "127.0.0.1" && Onset.run("/usr/bin/curl", ["-s", "-o", "/dev/null", "-w", "%{http_code}", u.absoluteString.replacingOccurrences(of: u.pathComponents[1], with: Net.secret())]).out == Data("404".utf8))
        let q = AppCast.play(u, volume: 1); until(10) { q.currentTime().seconds > 2 }; let went = q.currentTime().seconds, stalls = q.currentItem?.accessLog()?.events.last?.numberOfStalls ?? -1
        check("one app's sound plays as a live stream", went > 2 && q.isMuted && !q.allowsExternalPlayback && stalls <= 0, String(format: "%.1f s played, %d stalls, %@", went, stalls, q.currentItem?.error?.localizedDescription ?? "no error"))
        feed.invalidate(); q.pause(); q.replaceCurrentItem(with: nil); let f = base.appendingPathComponent("cast.mp4"); try! s.heard.write(to: f); s.stop()
        if let r = try? AVAudioFile(forReading: f), let b = AVAudioPCMBuffer(pcmFormat: r.processingFormat, frameCapacity: 96000), (try? r.read(into: b)) != nil, let m = b.floatChannelData?[0], b.frameLength > 90000 { var x = 0, top: Float = 0; for i in 24001..<72001 { if m[i] >= 0, m[i - 1] < 0 { x += 1 }; top = max(top, abs(m[i])) }; check("the tone comes out as it went in", abs(x - 440) <= 2 && top > 0.27 && top < 0.33, "\(x) Hz at \(top)") } else { check("the tone comes out as it went in", false, "unreadable") }
        AppCast.shared.start(.init(id: "x", name: "Sample", playing: true, processes: [1])); check("checks never catch another app's sound", AppCast.shared.app == nil && AppCast.shared.problem != nil)
    }

    private static func covers() {
        func search(_ l: [[String: Any]]) -> Data { try! JSONSerialization.data(withJSONObject: ["results": l]) }
        let all = search([["artistName": "Someone Else", "collectionName": "First Light", "collectionViewUrl": "https://music.apple.com/us/album/a/1?uo=4"], ["artistName": "Sample Artist", "collectionName": "First Light (Deluxe)", "collectionViewUrl": "https://music.apple.com/us/album/b/2?uo=4"], ["artistName": "Sample Artist", "collectionName": "First Light", "collectionViewUrl": "https://music.apple.com/us/album/c/3?uo=4"]])
        check("finds the right album", MovingCovers.pick(all, artist: "Sample Artist", album: "First Light")?.absoluteString == "https://music.apple.com/us/album/c/3" && MovingCovers.pick(all, artist: "Sample Artist", album: "First Light (Deluxe)")?.path == "/us/album/b/2" && MovingCovers.pick(all, artist: "Nobody", album: "First Light") == nil && MovingCovers.pick(all, artist: "Sample Artist", album: "Other") == nil && MovingCovers.pick(Data("x".utf8), artist: "a", album: "b") == nil)
        check("an album page anywhere else is ignored", MovingCovers.pick(search([["artistName": "A", "collectionName": "B", "collectionViewUrl": "https://example.com/a"]]), artist: "A", album: "B") == nil)
        check("only Apple's own video server counts", MovingCovers.video(#"<x src="https://mvod.itunes.apple.com/itunes-assets/HLS/v4/1f/P5_default.m3u8" y>"#)?.path == "/itunes-assets/HLS/v4/1f/P5_default.m3u8" && MovingCovers.video("https://mvod.itunes.apple.com.example.com/a.m3u8") == nil && MovingCovers.video("https://example.com/mvod.itunes.apple.com/a.m3u8") == nil && MovingCovers.video("") == nil)
        let z = CGSize(width: 100, height: 100), p = LiveCover.Pane.path(z, 1, deep: false), q = LiveCover.Pane.path(z, 1, deep: true)
        // Wherever it drifts, the picture still covers its frame, and it ends where it began.
        let full = (p + q).allSatisfy { m in let half = 50 * m.m11; return half - abs(m.m41) >= 49.99 && half - abs(m.m42) >= 49.99 }; check("a drifting cover never shows an edge, and has no jump", full && CATransform3DEqualToTransform(p[0], p[4]) && CATransform3DEqualToTransform(q[0], q[4]))
        check("a speck or a full cover isn't split", MovingCovers.fits(0.3) && !MovingCovers.fits(0.01) && !MovingCovers.fits(0.9))
        let c = peak().cgImage(forProposedRect: nil, context: nil, hints: nil)!; if let l = MovingCovers.split(c), let f = l.front.cgImage(forProposedRect: nil, context: nil, hints: nil), let b = l.back.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let fb = NSBitmapImageRep(cgImage: f), bb = NSBitmapImageRep(cgImage: b); var clear = 0, holes = 0, n = 0; for y in stride(from: 4, to: fb.pixelsHigh - 4, by: 9) { for x in stride(from: 4, to: fb.pixelsWide - 4, by: 9) { n += 1; if (fb.colorAt(x: x, y: y)?.alphaComponent ?? 1) < 0.1 { clear += 1 }; if (bb.colorAt(x: x, y: y)?.alphaComponent ?? 0) < 0.99 { holes += 1 } } }
            check("a cover is split into someone in front and a whole background", clear > n / 5 && clear < n && holes == 0 && f.width == c.width && b.width == c.width, "\(clear) of \(n) clear, \(holes) holes"); if let d = pictures { try? bb.representation(using: .png, properties: [:])?.write(to: d.appendingPathComponent("cover-back.png")); try? fb.representation(using: .png, properties: [:])?.write(to: d.appendingPathComponent("cover-front.png")) }
        } else { print("SKIP splitting a cover: this Mac's Vision found nothing in front") }
    }

    private static func keeper() {
        // Only a copy signed with Onset's certificate is let in. A test copy without it has to be turned away.
        let probe = Data("probe".utf8), wrote = Secrets.write(probe, "selftest"), back2 = Secrets.read("selftest"); if wrote { Secrets.write(nil, "selftest") }
        check("the key keeper lets in Onset and nobody else", wrote ? back2 == probe && Secrets.read("selftest") == nil : back2 == nil, wrote ? "let in" : "turned away")
        // A copy of its own, with settings of its own. Never the one people use, because this really deletes.
        if wrote, Bundle.main.bundleIdentifier != "app.cove.Cove" {
            let d = UserDefaults(suiteName: "app.cove.facegone")!; d.set(true, forKey: "face.login"); Secrets.write(probe, "face2"); Secrets.write(probe, "login"); Secrets.write(probe, "selftest")
            let had = Secrets.read("face2") == probe && Secrets.read("login") == probe, gone = Secrets.dropFace(d), again = Secrets.dropFace(d)
            check("a face and password kept by an older version are deleted, and nothing else", had && gone && again && Secrets.read("face2") == nil && Secrets.read("login") == nil && Secrets.read("selftest") == probe && d.object(forKey: "face.login") == nil)
            Secrets.write(nil, "selftest"); d.removePersistentDomain(forName: "app.cove.facegone")
        } else { print("SKIP deleting an old face: this copy isn't signed with Onset's certificate") }
        if ProcessInfo.processInfo.environment["ONSET_KEYCHAIN_TEST"] != nil { let n = "check"; check("secrets are kept, changed and deleted", Secrets.write(Data("one".utf8), n) && Secrets.write(Data("two".utf8), n) && Secrets.read(n) == Data("two".utf8) && Secrets.write(nil, n) && Secrets.read(n) == nil) }
    }
}

/// `Onset --screen-check <way>` switches a pretend display off and back on. A real one is never touched, and without a pretend one it does nothing.
/// The ways: `back` turns it on again, `wait` lets the 15 seconds run out, and `die` ends Onset in the middle, so the guard has to do it. `replug` waits for the pretend display to go and come back.
enum ScreenCheck {
    /// The numbers a pretend display made for this check carries.
    static func pretend(_ d: CGDirectDisplayID) -> Bool { CGDisplayVendorNumber(d) == 0x3456 && CGDisplayModelNumber(d) == 0x1234 && CGDisplayIsBuiltin(d) == 0 }
    static var active: [CGDirectDisplayID] { var n: UInt32 = 0, l = [CGDirectDisplayID](repeating: 0, count: 16); CGGetActiveDisplayList(16, &l, &n); return Array(l.prefix(Int(n))) }
    static func run(_ way: String) -> Never {
        NSApp.setActivationPolicy(.accessory); let pump = Snapshots.pump, s = ScreenSwitch.shared; pump(0.3)
        guard let d = active.first(where: pretend) else { print("SKIP screen check: there is no pretend display"); exit(0) }; var bad = 0
        func ck(_ n: String, _ ok: Bool) { print(ok ? "PASS" : "FAIL", way, n); if !ok { bad += 1 } }
        for apart in way == "back" ? [true, false] : [true] {
            Tools.shared.energy.apart = apart; let n = active.count; let t0 = CACurrentMediaTime(); s.turnOff(d, name: "Pretend"); ck("Onset keeps running meanwhile", CACurrentMediaTime() - t0 < 0.5); pump(0.8); for _ in 0..<50 where apart && active.count == n { pump(0.2) }; pump(0.4)
            ck(apart ? "a display is really disconnected" : "a display goes black", apart ? active.count == n - 1 && s.off.first?.apart == true : active.count == n && NSApp.windows.contains { $0.isVisible && $0.backgroundColor == .black }); ck("it asks whether to keep it off", s.asking != nil && NSApp.windows.contains { $0.isVisible && $0.frame.width == 356 })
            if way == "die" { print("PASS die ended Onset on purpose"); fflush(stdout); kill(getpid(), SIGKILL) }
            if way == "replug" {
                func here() -> CGDirectDisplayID? { var n: UInt32 = 0, l = [CGDirectDisplayID](repeating: 0, count: 16); CGGetOnlineDisplayList(16, &l, &n); return l.prefix(Int(n)).first(where: pretend) }
                func wait(_ t: Double, _ ok: () -> Bool) -> Bool { let end = Date() + t; while !ok(), Date() < end { pump(0.2) }; return ok() }
                s.keep(); print("INFO unplug it now"); fflush(stdout); ck("it can be unplugged while it is off", wait(20) { here() == nil }); s.all(); ck("Onset notes that it is still owed", UserDefaults.standard.stringArray(forKey: "screens.owed")?.count == 1); print("INFO plug it in now"); fflush(stdout)
                ck("it comes back lit when it is plugged in again", wait(20) { here().map { CGDisplayIsActive($0) != 0 } == true }); let t1 = Date(), gone = wait(8) { UserDefaults.standard.stringArray(forKey: "screens.owed") == nil }; print("INFO note after", String(format: "%.1f s", Date().timeIntervalSince(t1)), "display there", here() != nil, "noted", UserDefaults.standard.stringArray(forKey: "screens.owed") ?? [], "is", here().flatMap { CGDisplayCreateUUIDFromDisplayID($0) }.map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? "gone"); ck("and the note is gone", gone); exit(bad == 0 ? 0 : 1)
            }
            if way == "wait" { for _ in 0..<130 where active.count != n || !s.off.isEmpty { pump(0.2) } } else { s.keep(); pump(0.4); ck("it stays off once you say so", s.asking == nil && s.off.count == 1); s.all(); pump(1); for _ in 0..<50 where active.count != n { pump(0.2) } }
            ck("the display comes back", active.count == n && s.off.isEmpty)
        }
        exit(bad == 0 ? 0 : 1)
    }
}

extension Snapshots {
    /// Links, AirPlay, moving covers and switching a display off.
    static func beyond(_ dir: URL) {
        func pic<V: View>(_ v: V, _ w: CGFloat, _ h: CGFloat, _ n: String, dark: Bool = true, wait: Double = 0.5) { shot(v, wait: wait, CGSize(width: w, height: h), dir.appendingPathComponent(n + ".png"), dark: dark) }
        let page = Color(nsColor: .windowBackgroundColor), wall = LinearGradient(colors: [.indigo, .orange], startPoint: .topLeading, endPoint: .bottomTrailing)
        ScreenSwitch.shared.pose([.init(id: 9, name: "Studio Display", apart: true, light: nil)], 11); pic(KeepOffCard().padding(20).background(wall), 396, 164, "z3-keep-off", wait: 0.8); pic(VStack(alignment: .leading) { ScreensOff() }.padding(20).background(page), 620, 170, "z3-off-row"); ScreenSwitch.shared.pose([], 0)
        let f = { (n: String) in LinkDesk.Share.Item(path: "/tmp/" + n, name: n, size: 48_200_000) }, now = Date()
        LinkDesk.shared.pose([.init(id: "a", key: Data(), items: [f("Holiday film.mov")], made: now.addingTimeInterval(-900), until: now.addingTimeInterval(2700), uses: 0, far: false, link: "http://mac.local", object: nil), .init(id: "b", key: Data(), items: [f("a.png"), f("b.png"), f("c.png")], made: now.addingTimeInterval(-7200), until: now.addingTimeInterval(79200), uses: 1, far: true, link: "https://storage", object: nil)])
        pic(VStack(alignment: .leading, spacing: 12) { LinkOptions() }.padding(20).background(page), 620, 620, "z4-links"); pic(VStack(alignment: .leading, spacing: 12) { LinkOptions() }.padding(20).background(page), 620, 620, "z4-links-light", dark: false); LinkDesk.shared.pose([])
        AppCast.shared.pose(.init(id: "com.apple.Music", name: "Music", playing: true, processes: []), AVPlayer()); pic(CastRow().padding(20).background(page), 460, 170, "z5-cast"); AppCast.shared.pose(nil, nil)
        pic(VStack(alignment: .leading, spacing: 12) { CoverOptions(); CastOptions() }.padding(20).background(page), 620, 300, "z6-cover-options")
        let c = peak(); pic(LiveCover(image: c, front: nil).frame(width: 300, height: 300).clipShape(RoundedRectangle(cornerRadius: 16)), 320, 320, "z7-cover-early", wait: 0.4); pic(LiveCover(image: c, front: nil).frame(width: 300, height: 300).clipShape(RoundedRectangle(cornerRadius: 16)), 320, 320, "z7-cover-later", wait: 5)
    }
}
