import CryptoKit
import Foundation

/// Storage that belongs to you, from any provider that speaks the same language as Amazon S3. Cloudflare R2 and Backblaze B2 do too.
/// Onset asks for a signed address that stops working by itself, so nothing has to stay open on this Mac.
struct Storage: Equatable {
    let server: URL, bucket: String, region: String, user: String, secret: String
    /// The longest a signed address can last.
    static let longest = 7 * 24 * 3600, largest: Int64 = 5_000_000_000

    /// Nothing when a part is missing. Anything but HTTPS is refused, except on this Mac itself for the checks.
    init?(server s: String, bucket b: String, region r: String, user u: String, secret k: String) {
        func t(_ x: String) -> String { x.trimmingCharacters(in: .whitespacesAndNewlines) }
        var a = t(s); if !a.contains("://") { a = "https://" + a }; while a.hasSuffix("/") { a.removeLast() }
        guard let x = URL(string: a), let h = x.host, !h.isEmpty, x.scheme == "https" || (x.scheme == "http" && h == "127.0.0.1"), x.query == nil, x.user == nil, !t(u).isEmpty, !t(k).isEmpty else { return nil }
        // Some providers show the address with the bucket already on the end.
        let named = t(b), tail = x.pathComponents.filter { $0 != "/" }
        guard tail.isEmpty || (tail.count == 1 && (named.isEmpty || named == tail[0])) else { return nil }
        let place = named.isEmpty ? tail.first ?? "" : named; guard !place.contains("/") else { return nil }
        var c = URLComponents(); c.scheme = x.scheme; c.host = h; c.port = x.port; guard let root = c.url else { return nil }
        server = root; bucket = place; region = t(r).isEmpty ? "auto" : t(r); user = t(u); secret = t(k)
    }
    private static let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    static func safe(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: plain) ?? "" }
    private static func mac(_ k: Data, _ s: String) -> Data { Data(HMAC<SHA256>.authenticationCode(for: Data(s.utf8), using: SymmetricKey(data: k))) }
    private static func stamp(_ d: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"; return f.string(from: d) }

    /// An address that allows one thing with one file until the time is up. The signature covers all of it, so nothing in it can be changed.
    func address(_ method: String, _ object: String, seconds: Int, extra: [String: String] = [:], now: Date = Date()) -> URL? {
        guard let h = server.host else { return nil }; let host = h + (server.port.map { ":\($0)" } ?? ""), at = Self.stamp(now), day = String(at.prefix(8)), scope = "\(day)/\(region)/s3/aws4_request"
        let path = "/" + ([bucket] + object.split(separator: "/").map(String.init)).filter { !$0.isEmpty }.map(Self.safe).joined(separator: "/")
        var q = extra; q["X-Amz-Algorithm"] = "AWS4-HMAC-SHA256"; q["X-Amz-Credential"] = "\(user)/\(scope)"; q["X-Amz-Date"] = at; q["X-Amz-Expires"] = "\(min(max(1, seconds), Self.longest))"; q["X-Amz-SignedHeaders"] = "host"
        let query = q.map { (Self.safe($0.key), Self.safe($0.value)) }.sorted { $0.0 < $1.0 }.map { $0.0 + "=" + $0.1 }.joined(separator: "&")
        let ask = [method, path, query, "host:" + host, "", "host", "UNSIGNED-PAYLOAD"].joined(separator: "\n"), sum = PhoneSeal.hex(Data(SHA256.hash(data: Data(ask.utf8))))
        let key = ["s3", "aws4_request"].reduce(Self.mac(Self.mac(Data(("AWS4" + secret).utf8), day), region)) { Self.mac($0, $1) }
        let sign = PhoneSeal.hex(Self.mac(key, ["AWS4-HMAC-SHA256", at, scope, sum].joined(separator: "\n")))
        return URL(string: "\(server.scheme ?? "https")://\(host)\(path)?\(query)&X-Amz-Signature=\(sign)")
    }
    /// The address people open. The file arrives under its own name.
    func link(_ object: String, name: String, seconds: Int) -> URL? { address("GET", object, seconds: seconds, extra: ["response-content-disposition": "attachment; filename*=UTF-8''" + Self.safe(name)]) }

    private static let web: URLSession = { let c = URLSessionConfiguration.ephemeral; c.waitsForConnectivity = false; c.timeoutIntervalForRequest = 60; c.httpAdditionalHeaders = ["User-Agent": "Onset"]; return URLSession(configuration: c) }()
    /// Sends a file. The answer is nothing when it worked, or a few words about what went wrong.
    @discardableResult func send(_ f: URL, as object: String, _ part: @escaping (Double) -> Void = { _ in }, _ then: @escaping (String?) -> Void) -> URLSessionTask? {
        guard let u = address("PUT", object, seconds: 6 * 3600) else { then("That storage address isn't right."); return nil }
        var r = URLRequest(url: u); r.httpMethod = "PUT"; r.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 6 * 3600; var eye: NSKeyValueObservation?
        let t = Self.web.uploadTask(with: r, fromFile: f) { _, a, e in eye?.invalidate(); eye = nil; let w = Self.wrong(a, e); DispatchQueue.main.async { then(w) } }
        eye = t.progress.observe(\.fractionCompleted) { p, _ in let v = p.fractionCompleted; DispatchQueue.main.async { part(v) } }
        t.resume(); return t
    }
    /// Deletes a file. One that is already gone counts as deleted.
    func remove(_ object: String, _ then: @escaping (Bool) -> Void) {
        guard let u = address("DELETE", object, seconds: 600) else { then(false); return }; var r = URLRequest(url: u); r.httpMethod = "DELETE"
        Self.web.dataTask(with: r) { _, a, _ in let c = (a as? HTTPURLResponse)?.statusCode ?? 0; DispatchQueue.main.async { then((200..<300).contains(c) || c == 404) } }.resume()
    }
    /// Sends a small file, reads it back and deletes it.
    func check(_ then: @escaping (String?) -> Void) {
        let o = "onset/check-" + PhoneLink.secret(), f = FileManager.default.temporaryDirectory.appendingPathComponent("onset-link-" + UUID().uuidString), d = Data("Onset".utf8)
        guard (try? d.write(to: f)) != nil else { then("A test file couldn't be made."); return }
        send(f, as: o) { bad in
            try? FileManager.default.removeItem(at: f); guard bad == nil, let u = link(o, name: "check.txt", seconds: 300) else { then(bad ?? "That storage address isn't right."); return }
            Self.web.dataTask(with: u) { got, a, e in let w = Self.wrong(a, e) ?? (got == d ? nil : "The file didn't come back the same."); DispatchQueue.main.async { self.remove(o) { ok in then(w ?? (ok ? nil : "Files can be sent, but not deleted. Allow deleting for this key.")) } } }.resume()
        }
    }
    static func wrong(_ a: URLResponse?, _ e: Error?) -> String? {
        if let e { return e.localizedDescription }; let c = (a as? HTTPURLResponse)?.statusCode ?? 0
        switch c { case 200..<300: return nil; case 301, 307: return "The storage is in another region. Check the region."; case 403: return "The storage refused the key. Check the key, the secret and what they are allowed to do."; case 404: return "There is no bucket with that name."; default: return "The storage answered with error \(c)." }
    }
}
