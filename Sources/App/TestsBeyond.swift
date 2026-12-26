import AppKit
import AVFoundation
import CryptoKit
import SwiftUI
import Vision
import WebKit

/// The five tools that needed a way around: one display off, links that end, AirPlay for one app, moving covers and your face.
/// Nothing here touches a real display, the camera, your keychain items, this Mac's sound or anything outside it.
extension SelfTest {
    static func beyond(_ base: URL) { let b = base.appendingPathComponent("beyond"); try! FileManager.default.createDirectory(at: b, withIntermediateDirectories: true); screens(); links(b); storage(b); cast(b); covers(); door() }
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

    private static func door() {
        let me = CGRect(x: 0.4, y: 0.4, width: 0.3, height: 0.3), real = LivenessDecision.confirmed(by: .blink), fake = LivenessDecision.denied(by: .deviceDetected)
        func run(_ r: inout DoorRule, _ n: Int, from: Double = 0, _ m: FaceKey.Match?, _ p: LivenessDecision = .pending, box: CGRect? = nil) -> [DoorRule.Say] { (0..<n).map { r.see(.init(time: from + Double($0) * 0.1, box: box ?? me, match: m, proof: p)) } }
        var a = DoorRule(most: 3); check("your face opens it after two matches and a sign of life", run(&a, 3, .yes) == [.looking, .blink, .blink] && run(&a, 1, from: 0.3, .yes, real) == [.open])
        var b = DoorRule(most: 3); check("one match is never enough", run(&b, 1, .yes, real) == [.looking])
        var c = DoorRule(most: 3); check("a photo of you doesn't open it", !run(&c, 300, .yes).contains(.open) && run(&c, 9, from: 30, .yes, fake).allSatisfy { $0 == .photo } && run(&c, 1, from: 30.9, .yes, real) == [.looking])
        var d = DoorRule(most: 3); let s = run(&d, 80, .no, real); check("a stranger never opens it, and the Mac locks after a few tries", !s.contains(.open) && s.firstIndex(of: .stranger) == 20 && s.contains(.lock), "\(s.firstIndex(of: .stranger) ?? -1) \(s.firstIndex(of: .lock) ?? -1)")
        var e = DoorRule(most: 3); let maybe = run(&e, 200, .unsure, real); check("a face it can't be sure of neither opens it nor counts as a stranger", maybe.allSatisfy { $0 == .looking })
        var f = DoorRule(most: 3); _ = run(&f, 5, .yes); _ = run(&f, 1, from: 0.5, .unsure); check("one miss starts the count over", f.good == 0 && run(&f, 1, from: 0.6, .yes, real) == [.looking])
        var g = DoorRule(most: 3); _ = run(&g, 5, .yes); let far = CGRect(x: 0, y: 0, width: 0.2, height: 0.2); check("another face starts from nothing", run(&g, 1, from: 0.5, .yes, real, box: far) == [.looking]); _ = g.see(.init(time: 0.6)); check("and so does one that was away", g.good == 0)
        var h = DoorRule(most: 3); check("a face it can't compare doesn't open it", run(&h, 60, nil, real).allSatisfy { $0 == .looking })
        check("it says what would help", { var r = DoorRule(most: 3); return r.see(.init(time: 0, box: me, hint: .closer)) == .closer && r.see(.init(time: 0.1, box: me, hint: .light)) == .light && r.see(.init(time: 0.2)) == .nobody }())
        // A photo or a face. The head turns and its nose stands out; a photo's nose stays flat.
        func frame(_ i: Int, turn: Double = 0, flat: Bool = false, open: Double = 0.3, device: CGFloat? = nil) -> LivenessFrame {
            func at(_ x: Double, _ y: Double, _ z: Double) -> CGPoint { let k = 1 + (x * sin(turn)) / 900; return CGPoint(x: 320 + (x * cos(turn) + (flat ? 0 : z) * sin(turn)) * k, y: 240 + y * k) }
            var l: [LandmarkPoint] = []; func put(_ r: LandmarkRegion, _ p: [CGPoint]) { for (n, q) in p.enumerated() { l.append(LandmarkPoint(point: q, region: r, indexInRegion: n)) } }
            for (r, x) in [(LandmarkRegion.leftEye, -42.0), (.rightEye, 42)] { put(r, [at(x - 18, -40, 0), at(x, -46, 0), at(x + 18, -40, 0), at(x, -34, 0)]) }
            put(.leftEyebrow, [at(-62, -62, 0), at(-42, -68, 0), at(-22, -62, 0)]); put(.rightEyebrow, [at(22, -62, 0), at(42, -68, 0), at(62, -62, 0)]); put(.outerLips, [at(-32, 50, 0), at(0, 44, 0), at(32, 50, 0), at(0, 58, 0)]); put(.nose, [at(-12, 12, 20), at(0, 8, 42), at(12, 12, 20)]); put(.noseCrest, [at(0, -30, 12), at(0, -12, 28), at(0, 8, 42)])
            let eyes = 84 * cos(turn); return LivenessFrame(timestamp: Date(timeIntervalSinceReferenceDate: Double(i) * 0.1), landmarks: l, interocularDistance: eyes, yaw: Float(turn), leftEyeAspectRatio: open, rightEyeAspectRatio: open, noseOffsetRatio: flat ? 0.001 * CGFloat(i % 3) : 32 * sin(turn) / eyes, hasReliableLandmarks: true, deviceOverlapFraction: device)
        }
        func watch(_ careful: Bool, _ l: [LivenessFrame]) -> LivenessDecision { let w = LivenessAnalyzer(); w.modeProvider = { careful ? .heavy : .light }; l.forEach { w.observe($0) }; return w.lastSnapshot.decision }
        let still = (0..<60).map { frame($0) }, swing: (Bool) -> [LivenessFrame] = { f in (0..<40).map { frame($0, turn: 0.4 * sin(Double($0) * 0.25), flat: f) } }, wink = (0..<30).map { frame($0, open: (14...15).contains($0) ? 0.1 : 0.3) }
        check("a still picture never passes when careful", watch(true, still) == .pending); check("a tilted photo doesn't either", !watch(true, swing(true)).isConfirmed, "\(watch(true, swing(true)))")
        check("a turned head passes", watch(true, swing(false)).isConfirmed, "\(watch(true, swing(false)))"); check("a blink passes", watch(true, wink) == .confirmed(by: .blink)); check("closed eyes aren't a blink", watch(true, (0..<30).map { frame($0, open: $0 > 14 ? 0.1 : 0.3) }) == .pending)
        check("a phone held up is turned away, blink or not", watch(true, wink + (30..<40).map { frame($0, device: 0.9) }).isDenied && watch(false, (0..<10).map { frame($0, device: 0.9) }).isDenied); check("without the careful check it needs three pictures", watch(false, Array(still.prefix(2))) == .pending && watch(false, Array(still.prefix(3))).isConfirmed)
        // Learning a face: it always comes to an end, and a second person can't slip in.
        func look(_ t: Double, _ y: Double, _ p: Double = 0, who: UInt8 = 1) -> FaceSight.Look { .init(time: t, box: me, print: Data([who]), yaw: Float(y), pitch: Float(p)) }
        let alike: (Data, Data) -> Float = { $0 == $1 ? 0.9 : 0.1 }; var plan = FaceStudy.Plan(), at = 0.0
        func go(_ n: Int, _ y: Double = 0, _ p: Double = 0, who: UInt8 = 1) { for _ in 0..<n { at += 0.2; plan.see(look(at, y, p, who: who), alike: alike) } }
        go(3, 0.1, 0.1); let front = plan.step == 1; var n = 0; while !plan.over, n < 200 { n += 1; go(1, 0.1 + 0.36 * sin(Double(n) * 0.25), 0.1 + 0.25 * cos(Double(n) * 0.25)) }; let round = plan.sides.allSatisfy { $0 } && plan.all.count == 19
        check("a head that goes around once fills every side", front && round && n < 60, "\(n) looks, \(plan.all.count) kept")
        plan = .init(); n = 0; while !plan.over, n < 400 { n += 1; go(1) }; let stiff = plan.all.count; check("someone who can't turn their head is done too", plan.over && stiff >= FaceStudy.Plan.enough && n < 120, "\(n) looks, \(stiff) kept")
        plan = .init(); go(1, -0.4); let turned = plan.all.isEmpty; go(3); go(2, -0.4); check("a turn to the right fills the right side", turned && plan.sides == [false, false, true, false, false, false, false, false], "\(plan.sides)")
        plan = .init(); go(4); go(4, 0.1, who: 2); let kept = plan.all.count == 3; go(20, 0, who: 2); check("someone who steps in for a moment isn't mixed in", kept && Set(plan.all).count == 1)
        plan = .init(known: FaceKey(prints: [Data([1]), Data([1])], limit: 0.5)); go(12, 0, who: 2); let no = plan.all.isEmpty; go(40); check("another look has to be the same person", no && plan.over && plan.all.count == 8)
        // Two looks a known distance apart, as one number each.
        let line: (Data, Data) -> Float = { 1 - abs(Float($0[0]) - Float($1[0])) / 100 }, base = FaceKey(prints: (100..<114).map { Data([$0]) }, limit: 0.5)
        let same = base.learning(Data([110]), line), newer = base.learning(Data([150]), line), other = base.learning(Data([190]), line); var far2 = newer!; for x in stride(from: UInt8(156), to: 250, by: 6) { far2 = far2.learning(Data([x]), line) ?? far2 }
        check("it learns a new look of yours, and can't be led to someone else", same == nil && newer?.late?.count == 1 && other == nil && (far2.late ?? []).allSatisfy { $0[0] <= 163 }, "\(far2.late?.map { $0[0] } ?? [])")
        let u = FaceKey.pack([1, 0, 0]), v = FaceKey.pack([0, 1, 0]), w3 = FaceKey.pack([3, 0, 0]), key3 = FaceKey(prints: [u, u, u, u, u, v], limit: 0.5)
        check("faces are compared by their direction", FaceKey.alike(u, w3) == 1 && FaceKey.alike(u, v) == 0 && FaceKey.alike(u, Data()) == -1 && FaceKey.alike(FaceKey.pack([.nan, 0, 0]), u) == -1); check("one odd look among yours can't let someone in", key3.near(v) < 0.3 && key3.near(u) > 0.9 && key3.match(0.5) == .yes && key3.match(0.4) == .unsure && key3.match(0.2) == .no)
        check("the limit follows your face and stays strict", FaceKey.limit([0.9, 0.95]) == FaceKey.highest && abs(FaceKey.limit([0.8]) - 0.64) < 0.001 && FaceKey.limit([0.4]) == FaceKey.lowest && FaceKey.lowest >= 0.6 && FaceKey.other < FaceKey.lowest)
        // When it looks on the Lock Screen.
        var w = LockWatch(locked: 100); let soon = w.step(101, idle: 0.1), later = w.step(104, idle: 0.1), on1 = w.step(105, idle: 0.1), long = w.step(104 + LockWatch.long + 0.2, idle: 20), rest = w.step(120, idle: 30), back = w.step(130, idle: 0.2)
        check("the Lock Screen waits a moment after you lock, looks when you touch the Mac, and gives up by itself", soon == .rest && later == .look && on1 == .rest && long == .stop && rest == .rest && back == .look)
        w = LockWatch(locked: 100); w.slept(); let dark = w.step(103.5, idle: 60); w.woke(104); let lid = w.step(104.1, idle: 60); w.done(105); let after = w.step(105.1, idle: 3)
        check("opening the lid is enough to be looked for, once", dark == .rest && lid == .look && after == .rest)
        check("only macOS's own windows are ever given the password", FaceFill.apples("/System/Library/Frameworks/Security.framework/Versions/A/MachServices/SecurityAgent.bundle/Contents/MacOS/SecurityAgent") && !FaceFill.apples("/Applications/SecurityAgent.app/Contents/MacOS/SecurityAgent") && !FaceFill.apples("/System/Library/../../tmp/x") && !FaceFill.askers.contains("app.cove.Cove"))
        // Only a copy signed with Onset's certificate is let in. A test copy without it has to be turned away.
        let probe = Data("probe".utf8), wrote = Secrets.write(probe, "selftest"), back2 = Secrets.read("selftest"); if wrote { Secrets.write(nil, "selftest") }
        check("the key keeper lets in Onset and nobody else", wrote ? back2 == probe && Secrets.read("selftest") == nil : back2 == nil, wrote ? "let in" : "turned away")
        check("nothing is typed while the Mac is open", !Typist.locked && !Typist.type("never", while: { Typist.locked }))
        check("a wrong password is noticed", LoginWord.check("") == .wrong)
        check("the face model and both licenses are in the app", DoorEye.ready && ["glance", "SFace"].allSatisfy { Bundle.main.url(forResource: $0, withExtension: "txt", subdirectory: "Licenses") != nil })
        // Real people from the photos that come with macOS, so no one's own pictures are used. The same man and woman are in both, on different occasions.
        let album = "/System/Library/Templates/Data/Library/Application Support/Apple/Photos/Print Products/Previews/PhotoEssay-Large_Preview.pppreview/Contents/Resources/PhotoEssay-Large_"
        let pics = ["64F7F0B6-AD5E-4132-98E2-94868780CDA7", "E13C7BFB-77AE-4AB7-B4D1-2693B2774D42"].compactMap { NSImage(contentsOfFile: album + $0 + ".png")?.cgImage(forProposedRect: nil, context: nil, hints: nil) }
        if pics.count == 2, DoorEye.ready {
            // Each as a camera would see it: near enough to fill the picture, tilted, darker, brighter, softer, off to a side.
            let ink = CIContext(); func shot(_ c: CGImage, _ b: CGRect, _ turn: Double = 0, _ light: Double = 0, _ soft: Double = 0, _ size: Double = 1, _ x: Double = 0) -> CameraFrame? {
                let i = CIImage(cgImage: c), k = 460 * size / b.width, out = CGRect(x: 0, y: 0, width: 1280, height: 720), to = CGAffineTransform(translationX: -b.midX, y: -(CGFloat(c.height) - b.midY)).concatenating(.init(scaleX: k, y: k)).concatenating(.init(rotationAngle: turn * .pi / 180)).concatenating(.init(translationX: 640 + x, y: 360))
                // They stand cheek to cheek, so everyone but the one meant fades into a strong blur.
                let near = i.clampedToExtent().transformed(by: to), only = CIFilter(name: "CIRadialGradient", parameters: ["inputCenter": CIVector(x: 640 + x, y: 360), "inputRadius0": 290 * size, "inputRadius1": 350 * size, "inputColor0": CIColor.white, "inputColor1": CIColor.black])!.outputImage!.cropped(to: out)
                let one = near.cropped(to: out).applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: near.applyingGaussianBlur(sigma: 60).cropped(to: out), kCIInputMaskImageKey: only])
                return CameraFrames.make(one.clampedToExtent().applyingFilter("CIExposureAdjust", parameters: ["inputEV": light]).applyingGaussianBlur(sigma: soft).cropped(to: out), id: 1, ink)
            }
            let ways: [(Double, Double, Double, Double, Double)] = [(0, 0, 0, 1, 0), (8, 0, 0, 1, 40), (-10, 0, 1, 1, -50), (0, 0.6, 0, 0.9, 0), (0, -1.5, 1, 1, 0), (6, -0.8, 2, 0.8, 60), (-6, 0.4, 0, 0.8, -60), (0, 0, 3, 1, 0)]
            func people(_ c: CGImage) -> [CGRect] { ((try? FaceDetector.detectFaces(in: c)) ?? []).filter { $0.boundingBox.width > 50 && ($0.quality ?? 0) > 0.25 }.map(\.boundingBox) }
            func prints(_ c: CGImage, _ b: CGRect) -> [Data] { ways.compactMap { w in shot(c, b, w.0, w.1, w.2, w.3, w.4).flatMap { FaceSight(nil, careful: false).see($0, 0).print } } }
            let keys = people(pics[0]).compactMap { b in FaceKey.make(prints(pics[0], b)) }, later = people(pics[1]).map { (box: $0, near: prints(pics[1], $0).map { p in keys.map { $0.near(p) } }) }.filter { !$0.near.isEmpty }
            // Which of the people known each one is, and how much the next one falls short.
            let who = later.map { l in keys.indices.max { a, b in l.near[0][a] < l.near[0][b] } ?? -1 }, own = zip(later, who).flatMap { l, w in l.near.map { $0[w] } }.min() ?? 0, others = zip(later, who).flatMap { l, w in l.near.flatMap { n in n.indices.filter { $0 != w }.map { n[$0] } } }.max() ?? 1
            check("real people are known in another photo, and told apart", keys.count >= 3 && later.count >= 2 && Set(who).count == later.count && zip(later, who).allSatisfy { l, w in l.near.filter { $0[w] >= keys[w].limit }.count >= ways.count - 2 } && others < FaceKey.lowest - 0.15, String(format: "%d known, %d seen, same person from %.2f, limits %.2f to %.2f, another person up to %.2f", keys.count, later.count, own, keys.map(\.limit).min() ?? 0, keys.map(\.limit).max() ?? 0, others))
            if let w = who.first, w >= 0, let l = later.first {
                let k = keys[w], wrong = keys[(w + 1) % keys.count]; check("a face can be kept and read back", (try? JSONDecoder().decode(FaceKey.self, from: JSONEncoder().encode(k))) == k && FaceKey.make(Array(k.prints.prefix(3))) == nil)
                // From the first picture to the answer, the way the camera feeds it.
                func feed(_ k: FaceKey, _ careful: Bool) -> (Set<String>, Double) { let s = FaceSight(k, careful: careful); var r = DoorRule(most: 99), l2 = Set<String>(), t = [Double](); for i in 0..<16 { guard let f = shot(pics[1], l.box, Double(i % 3)) else { continue }; let a = CACurrentMediaTime(); l2.insert("\(r.see(s.see(f, Double(i) * 0.15)))"); t.append(CACurrentMediaTime() - a) }; return (l2, t.sorted()[t.count / 2] * 1000) }
                let quick = feed(k, false), held = feed(k, true), not = feed(wrong, false)
                check("the whole way from picture to answer works", quick.0.contains("open") && !held.0.contains("open") && !not.0.contains("open") && not.0.contains("stranger"), "\(quick.0.sorted()) \(held.0.sorted()) \(not.0.sorted()), \(Int(quick.1)) ms a picture")
            }
        } else { print("SKIP telling faces apart: this macOS has no sample photos") }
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
    /// Adding a face, links, AirPlay, moving covers and switching a display off.
    static func beyond(_ dir: URL) {
        func pic<V: View>(_ v: V, _ w: CGFloat, _ h: CGFloat, _ n: String, dark: Bool = true, wait: Double = 0.5) { shot(v, wait: wait, CGSize(width: w, height: h), dir.appendingPathComponent(n + ".png"), dark: dark) }
        let page = Color(nsColor: .windowBackgroundColor), wall = LinearGradient(colors: [Color(white: 0.3), Color(white: 0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
        for (i, x) in [(FaceStudy.Part.straight, 0.2, false), (.around, 0.5, false), (.done, 1, false), (.failed("Onset can't use a camera. Allow it in System Settings, or connect one."), 0, false), (.trying(.blink), 0, true), (.trying(.open), 0, true)].enumerated() { let s = FaceStudy(); s.pose(x.0, x.1); pic(FaceAdd(s: s, what: x.2 ? .trying : .new) {}.background(page), 416, 420, "z2-face-\(i)", dark: i % 2 == 0) }
        for (n, l, saved) in [("ready", 0, true), ("password", 1, false)] { FaceDoor.shared.pose(FaceKey(prints: [], limit: 0.5)); FaceLock.shared.pose(nil, saved: saved); let nav = Nav(); nav.page = .face; pic(Shell(nav: nav), 1000, 900, "z8-face-\(n)", dark: l == 0) }; FaceDoor.shared.pose(nil); FaceLock.shared.pose(nil)
        ScreenSwitch.shared.pose([.init(id: 9, name: "Studio Display", apart: true, light: nil)], 11); pic(KeepOffCard().padding(20).background(wall), 396, 164, "z3-keep-off", wait: 0.8); pic(VStack(alignment: .leading) { ScreensOff() }.padding(20).background(page), 620, 170, "z3-off-row"); ScreenSwitch.shared.pose([], 0)
        let f = { (n: String) in LinkDesk.Share.Item(path: "/tmp/" + n, name: n, size: 48_200_000) }, now = Date()
        LinkDesk.shared.pose([.init(id: "a", key: Data(), items: [f("Holiday film.mov")], made: now.addingTimeInterval(-900), until: now.addingTimeInterval(2700), uses: 0, far: false, link: "http://mac.local", object: nil), .init(id: "b", key: Data(), items: [f("a.png"), f("b.png"), f("c.png")], made: now.addingTimeInterval(-7200), until: now.addingTimeInterval(79200), uses: 1, far: true, link: "https://storage", object: nil)])
        pic(VStack(alignment: .leading, spacing: 12) { LinkOptions() }.padding(20).background(page), 620, 620, "z4-links"); pic(VStack(alignment: .leading, spacing: 12) { LinkOptions() }.padding(20).background(page), 620, 620, "z4-links-light", dark: false); LinkDesk.shared.pose([])
        AppCast.shared.pose(.init(id: "com.apple.Music", name: "Music", playing: true, processes: []), AVPlayer()); pic(CastRow().padding(20).background(page), 460, 170, "z5-cast"); AppCast.shared.pose(nil, nil)
        pic(VStack(alignment: .leading, spacing: 12) { CoverOptions(); CastOptions() }.padding(20).background(page), 620, 300, "z6-cover-options")
        let c = peak(); pic(LiveCover(image: c, front: nil).frame(width: 300, height: 300).clipShape(RoundedRectangle(cornerRadius: 16)), 320, 320, "z7-cover-early", wait: 0.4); pic(LiveCover(image: c, front: nil).frame(width: 300, height: 300).clipShape(RoundedRectangle(cornerRadius: 16)), 320, 320, "z7-cover-later", wait: 5)
    }
}
