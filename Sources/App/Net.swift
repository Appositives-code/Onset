import AppKit
import CryptoKit
import Network
import SwiftUI

/// Small things the link pages and the local streams share.
enum Net {
    static func secret() -> String { (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined() }
    /// Only home and office networks. Anything reaching this Mac from the internet is turned away.
    static func nearby(_ h: NWEndpoint.Host) -> Bool {
        guard case .ipv4(let a) = h else { return false }
        let b = [UInt8](a.rawValue)
        return b[0] == 10 || b[0] == 127 || (b[0] == 172 && (16...31).contains(b[1])) || (b[0] == 192 && b[1] == 168) || (b[0] == 169 && b[1] == 254)
    }
    static func thumb(_ u: URL) -> NSImage? {
        guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let c = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 160] as CFDictionary) else { return nil }
        return NSImage(cgImage: c, size: NSSize(width: c.width, height: c.height))
    }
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

/// A message only someone with the key can read or make: ChaCha20-Poly1305, with a random number of its own each time.
/// Browsers reach the Mac over plain HTTP, where browsers switch their own encryption off, so the page brings the same cipher along.
enum Seal {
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

/// One request from a browser.
struct WebAsk: Equatable {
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


/// What the pages behind Onset's links are made of.
enum WebPage {
    /// The look they share.
    static let look = #"""
    :root { color-scheme: dark; --rise: 0; --sun: #f58c45; --sky: #5aa9ff }
    * { box-sizing: border-box; -webkit-tap-highlight-color: transparent }
    body { margin: 0; min-height: 100dvh; background: #060a13; color: #f2f5fa; font: 17px/1.4 -apple-system, system-ui, sans-serif }
    .sky { position: relative; height: 36dvh; min-height: 200px; overflow: hidden; background: linear-gradient(#060a13, #132a52); border-bottom: 1px solid rgba(255, 255, 255, .3) }
    .sky::before { content: ""; position: absolute; inset: 0; background: radial-gradient(70% 90% at 50% 100%, rgba(245, 140, 69, .75), rgba(245, 140, 69, 0)); opacity: calc(.35 + var(--rise) * .65); transition: opacity .4s }
    .sun { position: absolute; left: 50%; bottom: -92px; width: 92px; height: 92px; margin-left: -46px; border-radius: 50%; background: var(--sun); box-shadow: 0 0 80px 10px rgba(245, 140, 69, .55); transform: translateY(calc(-30px - var(--rise) * 118px)); transition: transform .45s cubic-bezier(.2, .8, .3, 1) }
    main { max-width: 520px; margin: 0 auto; padding: 26px 22px calc(28px + env(safe-area-inset-bottom)) }
    h1 { margin: 0; font-size: 28px; line-height: 1.15; letter-spacing: -.02em }
    p { margin: 6px 0 22px; color: #a9b4c6 }
    .go, button { display: block; width: 100%; min-height: 54px; padding: 15px 18px; border: 0; border-radius: 18px; font: inherit; font-weight: 650; text-align: center; background: var(--sky); color: #04101f }
    .go:active, button:active { opacity: .75 }
    .busy .go, .busy button { opacity: .45; pointer-events: none }
    #pick { position: absolute; opacity: 0; width: 1px; height: 1px }
    #pick:focus-visible + .go, input:focus-visible, button:focus-visible, a:focus-visible { outline: 3px solid var(--sun); outline-offset: 3px }
    form { display: flex; gap: 10px; margin-top: 14px }
    form input { flex: 1; min-width: 0; min-height: 54px; padding: 0 16px; border: 1px solid rgba(255, 255, 255, .16); border-radius: 18px; background: rgba(255, 255, 255, .07); color: inherit; font: inherit }
    form button { width: auto; background: rgba(255, 255, 255, .14); color: inherit }
    h2 { margin: 30px 0 8px; font-size: 17px }
    ul { margin: 0; padding: 0; list-style: none }
    li a, li button { display: flex; justify-content: space-between; gap: 14px; min-height: 0; padding: 14px 2px; border-radius: 0; border-bottom: 1px solid rgba(255, 255, 255, .1); background: none; color: inherit; font-weight: 400; text-align: left; text-decoration: none }
    li img { display: block; width: 100%; margin-top: 12px; border-radius: 18px }
    li span:first-child { overflow: hidden; text-overflow: ellipsis; white-space: nowrap }
    li span:last-child { color: #a9b4c6; flex: none }
    .got span:last-child { color: var(--sky); font-weight: 650 }
    @media (prefers-reduced-motion: reduce) { .sun, .sky::before { transition: none } }
    """#
        static let cipher = #"""
    // Sealing: ChaCha20-Poly1305 (RFC 8439). The key comes from the code on the Mac and never crosses the network.
    const words = b => new Uint32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length));
    function stream(key, nonce, count, data) {
      const k = words(key), n = words(nonce), out = new Uint8Array(data.length), b = new Uint32Array(16), bytes = new Uint8Array(b.buffer);
      const s = [0x61707865, 0x3320646e, 0x79622d32, 0x6b206574, ...k, count, ...n].map(v => v | 0);
      for (let p = 0; p < data.length; p += 64) {
        let x0 = s[0], x1 = s[1], x2 = s[2], x3 = s[3], x4 = s[4], x5 = s[5], x6 = s[6], x7 = s[7], x8 = s[8], x9 = s[9], x10 = s[10], x11 = s[11], x12 = s[12], x13 = s[13], x14 = s[14], x15 = s[15];
        for (let r = 0; r < 10; r++) {
      x0=x0+x4|0;x12^=x0;x12=x12<<16|x12>>>16;x8=x8+x12|0;x4^=x8;x4=x4<<12|x4>>>20;x0=x0+x4|0;x12^=x0;x12=x12<<8|x12>>>24;x8=x8+x12|0;x4^=x8;x4=x4<<7|x4>>>25;
      x1=x1+x5|0;x13^=x1;x13=x13<<16|x13>>>16;x9=x9+x13|0;x5^=x9;x5=x5<<12|x5>>>20;x1=x1+x5|0;x13^=x1;x13=x13<<8|x13>>>24;x9=x9+x13|0;x5^=x9;x5=x5<<7|x5>>>25;
      x2=x2+x6|0;x14^=x2;x14=x14<<16|x14>>>16;x10=x10+x14|0;x6^=x10;x6=x6<<12|x6>>>20;x2=x2+x6|0;x14^=x2;x14=x14<<8|x14>>>24;x10=x10+x14|0;x6^=x10;x6=x6<<7|x6>>>25;
      x3=x3+x7|0;x15^=x3;x15=x15<<16|x15>>>16;x11=x11+x15|0;x7^=x11;x7=x7<<12|x7>>>20;x3=x3+x7|0;x15^=x3;x15=x15<<8|x15>>>24;x11=x11+x15|0;x7^=x11;x7=x7<<7|x7>>>25;
      x0=x0+x5|0;x15^=x0;x15=x15<<16|x15>>>16;x10=x10+x15|0;x5^=x10;x5=x5<<12|x5>>>20;x0=x0+x5|0;x15^=x0;x15=x15<<8|x15>>>24;x10=x10+x15|0;x5^=x10;x5=x5<<7|x5>>>25;
      x1=x1+x6|0;x12^=x1;x12=x12<<16|x12>>>16;x11=x11+x12|0;x6^=x11;x6=x6<<12|x6>>>20;x1=x1+x6|0;x12^=x1;x12=x12<<8|x12>>>24;x11=x11+x12|0;x6^=x11;x6=x6<<7|x6>>>25;
      x2=x2+x7|0;x13^=x2;x13=x13<<16|x13>>>16;x8=x8+x13|0;x7^=x8;x7=x7<<12|x7>>>20;x2=x2+x7|0;x13^=x2;x13=x13<<8|x13>>>24;x8=x8+x13|0;x7^=x8;x7=x7<<7|x7>>>25;
      x3=x3+x4|0;x14^=x3;x14=x14<<16|x14>>>16;x9=x9+x14|0;x4^=x9;x4=x4<<12|x4>>>20;x3=x3+x4|0;x14^=x3;x14=x14<<8|x14>>>24;x9=x9+x14|0;x4^=x9;x4=x4<<7|x4>>>25;
        }
        b[0] = x0 + s[0]; b[1] = x1 + s[1]; b[2] = x2 + s[2]; b[3] = x3 + s[3]; b[4] = x4 + s[4]; b[5] = x5 + s[5]; b[6] = x6 + s[6]; b[7] = x7 + s[7]; b[8] = x8 + s[8]; b[9] = x9 + s[9]; b[10] = x10 + s[10]; b[11] = x11 + s[11]; b[12] = x12 + s[12]; b[13] = x13 + s[13]; b[14] = x14 + s[14]; b[15] = x15 + s[15];
        const end = Math.min(64, data.length - p); for (let i = 0; i < end; i++) out[p + i] = data[p + i] ^ bytes[i];
        s[12] = s[12] + 1 | 0;
      }
      return out;
    }
    function tag(key, blocks) {
      const le = b => b.reduceRight((n, v) => n << 8n | BigInt(v), 0n), r = le(key.subarray(0, 16)) & 0x0ffffffc0ffffffc0ffffffc0fffffffn;
      const [r0, r1, r2, r3, r4, r5, r6, r7, r8, r9] = Array.from({ length: 10 }, (_, i) => Number(r >> BigInt(13 * i) & 8191n)), f1 = r1 * 5, f2 = r2 * 5, f3 = r3 * 5, f4 = r4 * 5, f5 = r5 * 5, f6 = r6 * 5, f7 = r7 * 5, f8 = r8 * 5, f9 = r9 * 5;
      let h0 = 0, h1 = 0, h2 = 0, h3 = 0, h4 = 0, h5 = 0, h6 = 0, h7 = 0, h8 = 0, h9 = 0;
      for (const m of blocks) for (let p = 0; p < m.length; p += 16) {
        const t0 = m[p + 0] | m[p + 1] << 8, t1 = m[p + 2] | m[p + 3] << 8, t2 = m[p + 4] | m[p + 5] << 8, t3 = m[p + 6] | m[p + 7] << 8, t4 = m[p + 8] | m[p + 9] << 8, t5 = m[p + 10] | m[p + 11] << 8, t6 = m[p + 12] | m[p + 13] << 8, t7 = m[p + 14] | m[p + 15] << 8;
        h0 += t0 & 8191; h1 += (t0 >>> 13 | t1 << 3) & 8191; h2 += (t1 >>> 10 | t2 << 6) & 8191; h3 += (t2 >>> 7 | t3 << 9) & 8191; h4 += (t3 >>> 4 | t4 << 12) & 8191;
        h5 += t4 >>> 1 & 8191; h6 += (t4 >>> 14 | t5 << 2) & 8191; h7 += (t5 >>> 11 | t6 << 5) & 8191; h8 += (t6 >>> 8 | t7 << 8) & 8191; h9 += t7 >>> 5 | 2048;
        let c;
        c = h0*r0 + h1*f9 + h2*f8 + h3*f7 + h4*f6 + h5*f5 + h6*f4 + h7*f3 + h8*f2 + h9*f1; const d0 = c & 8191;
        c = (c >>> 13) + h0*r1 + h1*r0 + h2*f9 + h3*f8 + h4*f7 + h5*f6 + h6*f5 + h7*f4 + h8*f3 + h9*f2; const d1 = c & 8191;
        c = (c >>> 13) + h0*r2 + h1*r1 + h2*r0 + h3*f9 + h4*f8 + h5*f7 + h6*f6 + h7*f5 + h8*f4 + h9*f3; const d2 = c & 8191;
        c = (c >>> 13) + h0*r3 + h1*r2 + h2*r1 + h3*r0 + h4*f9 + h5*f8 + h6*f7 + h7*f6 + h8*f5 + h9*f4; const d3 = c & 8191;
        c = (c >>> 13) + h0*r4 + h1*r3 + h2*r2 + h3*r1 + h4*r0 + h5*f9 + h6*f8 + h7*f7 + h8*f6 + h9*f5; const d4 = c & 8191;
        c = (c >>> 13) + h0*r5 + h1*r4 + h2*r3 + h3*r2 + h4*r1 + h5*r0 + h6*f9 + h7*f8 + h8*f7 + h9*f6; const d5 = c & 8191;
        c = (c >>> 13) + h0*r6 + h1*r5 + h2*r4 + h3*r3 + h4*r2 + h5*r1 + h6*r0 + h7*f9 + h8*f8 + h9*f7; const d6 = c & 8191;
        c = (c >>> 13) + h0*r7 + h1*r6 + h2*r5 + h3*r4 + h4*r3 + h5*r2 + h6*r1 + h7*r0 + h8*f9 + h9*f8; const d7 = c & 8191;
        c = (c >>> 13) + h0*r8 + h1*r7 + h2*r6 + h3*r5 + h4*r4 + h5*r3 + h6*r2 + h7*r1 + h8*r0 + h9*f9; const d8 = c & 8191;
        c = (c >>> 13) + h0*r9 + h1*r8 + h2*r7 + h3*r6 + h4*r5 + h5*r4 + h6*r3 + h7*r2 + h8*r1 + h9*r0; const d9 = c & 8191;
        c = d0 + (c >>> 13) * 5; h0 = c & 8191; h1 = d1 + (c >>> 13); h2 = d2; h3 = d3; h4 = d4; h5 = d5; h6 = d6; h7 = d7; h8 = d8; h9 = d9;
      }
      let h = 0n; [h0, h1, h2, h3, h4, h5, h6, h7, h8, h9].forEach((v, i) => h += BigInt(v) << BigInt(13 * i));
      h = h % ((1n << 130n) - 5n) + le(key.subarray(16, 32));
      return Uint8Array.from({ length: 16 }, (_, i) => Number(h >> BigInt(8 * i) & 255n));
    }
    const join = (...l) => { const o = new Uint8Array(l.reduce((n, a) => n + a.length, 0)); let p = 0; for (const a of l) { o.set(a, p); p += a.length } return o };
    const text = s => new TextEncoder().encode(s), even = b => b.length % 16 ? join(b, new Uint8Array(16 - b.length % 16)) : b;
    function mark(key, nonce, about, body) {
      const n = new Uint8Array(16), v = new DataView(n.buffer); v.setUint32(0, about.length, true); v.setUint32(8, body.length, true);
      return tag(stream(key, nonce, 0, new Uint8Array(32)), [even(about), even(body), n]);
    }
    function seal(key, data, about, nonce = crypto.getRandomValues(new Uint8Array(12))) {
      const body = stream(key, nonce, 1, data); return join(nonce, body, mark(key, nonce, text(about), body));
    }
    function unseal(key, box, about) {
      if (box.length < 28) return null;
      const nonce = box.slice(0, 12), body = box.slice(12, -16), a = mark(key, nonce, text(about), body), b = box.subarray(-16);
      return a.reduce((n, v, i) => n | v ^ b[i], 0) ? null : stream(key, nonce, 1, body);
    }
    """#
}
