import Foundation
import Network
import Security

/// A very small web server with one purpose at a time. It answers this Mac, or devices on the same home network, and nobody else.
final class Porter {
    struct Reply { var code = 200, type = "text/plain; charset=utf-8", body = Data(), more = "" }
    static let html = "text/html; charset=utf-8"
    /// What the pages Onset serves may do: run their own script and talk to this Mac, and nothing else.
    static let strict = "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; img-src 'self' data: blob:; form-action 'none'; base-uri 'none'\r\nX-Frame-Options: DENY\r\n"
    let q = DispatchQueue(label: "app.cove.porter", qos: .userInitiated)
    fileprivate let answer: (WebAsk, Data) -> Reply, limit: Int, most: Int
    private var l: NWListener?, guests: [ObjectIdentifier: Guest] = [:]
    /// `answer` runs on the queue. `limit` is the most one request may carry.
    init(limit: Int, most: Int = 24, _ answer: @escaping (WebAsk, Data) -> Reply) { self.limit = limit; self.most = most; self.answer = answer }

    /// Says which port it got, or nothing when it couldn't open.
    func open(inside: Bool, port: UInt16? = nil, _ then: @escaping (UInt16?) -> Void) {
        let how = NWParameters.tcp; how.allowLocalEndpointReuse = true; if inside { how.requiredInterfaceType = .loopback }
        (how.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        guard let n = try? NWListener(using: how, on: port.flatMap { NWEndpoint.Port(rawValue: $0) } ?? .any) else { then(nil); return }
        l = n
        n.stateUpdateHandler = { [weak self, weak n] s in DispatchQueue.main.async {
            guard let self, let n, self.l === n else { return }
            switch s { case .ready: then(n.port?.rawValue)
            case .failed: n.cancel(); self.l = nil; if port != nil { self.open(inside: inside, then) } else { then(nil) }
            default: break }
        } }
        n.newConnectionHandler = { [weak self] c in
            guard let self, self.guests.count < self.most, case .hostPort(let h, _) = c.endpoint, Net.nearby(h) else { c.cancel(); return }
            let g = Guest(c, self); self.guests[ObjectIdentifier(g)] = g; g.start()
        }
        n.start(queue: q)
    }
    func close() { l?.cancel(); l = nil; q.async { Array(self.guests.values).forEach { $0.leave() } } }
    fileprivate func left(_ g: Guest) { guests[ObjectIdentifier(g)] = nil }
}

/// One visitor: one question, one answer.
private final class Guest {
    private let c: NWConnection; private unowned let home: Porter
    private var got = Data(), quiet: DispatchWorkItem?, over = false
    init(_ c: NWConnection, _ h: Porter) { self.c = c; home = h }
    func start() { c.stateUpdateHandler = { [weak self] s in switch s { case .failed, .cancelled: self?.leave(); default: break } }; c.start(queue: home.q); listen() }
    func leave() { guard !over else { return }; over = true; quiet?.cancel(); c.stateUpdateHandler = nil; c.cancel(); home.left(self) }
    private func wait() { quiet?.cancel(); let w = DispatchWorkItem { [weak self] in self?.leave() }; quiet = w; home.q.asyncAfter(deadline: .now() + 45, execute: w) }
    private func listen() {
        wait()
        c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 18) { [weak self] d, _, done, e in
            guard let self, !self.over else { return }; if let d { self.got.append(d) }
            if let r = self.got.range(of: Data([13, 10, 13, 10])) {
                guard let a = WebAsk(Data(self.got[..<r.lowerBound])) else { self.say(.init(code: 400)); return }; let rest = Data(self.got[r.upperBound...]); self.got = Data()
                if a.method == "GET" { self.say(self.home.answer(a, Data())) } else if let n = a.length { n <= self.home.limit ? self.body(a, rest, Int(n)) : self.say(.init(code: 413)) } else { self.say(.init(code: 411)) }
            } else if done || e != nil || self.got.count > 16_384 { self.leave() } else { self.listen() }
        }
    }
    private func body(_ a: WebAsk, _ d: Data, _ n: Int) {
        if d.count >= n { say(home.answer(a, Data(d.prefix(n)))); return }; wait()
        c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] x, _, _, _ in guard let self, !self.over else { return }; if let x, !x.isEmpty { self.body(a, d + x, n) } else { self.leave() } }
    }
    private func say(_ r: Porter.Reply) {
        guard !over else { return }; wait(); let words = [200: "OK", 400: "Bad Request", 403: "Forbidden", 404: "Not Found", 411: "Length Required", 413: "Content Too Large"]
        let top = "HTTP/1.1 \(r.code) \(words[r.code] ?? "Error")\r\nContent-Type: \(r.type)\r\nContent-Length: \(r.body.count)\r\n\(r.more)Cache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n"
        c.send(content: Data(top.utf8) + r.body, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] _ in self?.leave() })
    }
}

/// Small secrets, kept in this Mac's own keychain. They never sync and never land in exported settings.
/// A small program of its own keeps them (see Sources/Key). It stays the same from version to version, so macOS never asks for a password after an update.
enum Secrets {
    private static let line: NSXPCConnection = { let c = NSXPCConnection(serviceName: "app.cove.key"); c.remoteObjectInterface = NSXPCInterface(with: OnsetKeys.self); c.resume(); return c }()
    private static func name(_ n: String) -> String { (Bundle.main.bundleIdentifier ?? "app.cove.Cove") + "." + n }
    private static func ask(_ f: (OnsetKeys) -> Void) { if let k = line.synchronousRemoteObjectProxyWithErrorHandler({ _ in }) as? OnsetKeys { f(k) } }
    static func read(_ n: String) -> Data? { var d: Data?; ask { $0.read(name(n)) { d = $0 } }; return d }
    @discardableResult static func write(_ d: Data?, _ n: String) -> Bool { var ok = false; ask { $0.write(d, name: name(n)) { ok = $0 } }; return ok }
    /// Before 3.0.3 Onset kept them itself. What macOS hands over without a question moves along, and the rest is left to be entered again.
    static func move() {
        guard !KeyTap.quiet, !UserDefaults.standard.bool(forKey: "secrets.moved") else { return }
        DispatchQueue.global(qos: .utility).async {
            if let d = onset_old_secret(name("storage")) { write(d, "storage") } else if UserDefaults.standard.bool(forKey: "links.secret"), read("storage") == nil { UserDefaults.standard.removeObject(forKey: "links.secret") }
            onset_drop_old_secret(name("storage")); onset_drop_old_secret(name("face")); UserDefaults.standard.set(true, forKey: "secrets.moved")
        }
    }
    /// Face Unlock was in Onset until 3.0.3. The face and the Mac's password it may have kept go away for good, and it tries again at the next start if the keychain says no.
    static func forgetFace(_ d: UserDefaults = .standard) {
        guard !KeyTap.quiet, !d.bool(forKey: "face.gone") else { return }
        DispatchQueue.global(qos: .utility).async { if dropFace(d) { d.set(true, forKey: "face.gone") } }
    }
    static func dropFace(_ d: UserDefaults) -> Bool {
        let a = write(nil, "face2"), b = write(nil, "login"); for k in ["t.face", "face.login"] { d.removeObject(forKey: k) }
        try? FileManager.default.removeItem(at: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Onset/face.log")); return a && b
    }
}
