import AVFoundation
import NaturalLanguage

/// Google turns speech into words and words into speech. This Mac only records and plays, so talking costs it next to nothing.
enum Speech {
    static let hears = "gemini-transcribe-1", says = "gemini-3.8-flash-lite-tts"
    /// One of Google's own voices: low and level, for a butler who is never surprised.
    static let voice = "Charon"
    static func words(_ s: [Int16], key: String) async throws -> String {
        let part: [String: Any] = ["inlineData": ["mimeType": "audio/wav", "data": wav(s).base64EncodedString()]]
        return heard(try await Wire.ask(.gemini, Wire.google(hears, "generateContent", key: key, ["contents": [["role": "user", "parts": [part]] as [String: Any]]])))
    }
    static func heard(_ o: [String: Any]) -> String {
        (parts(o)).compactMap { ($0["audioTranscription"] as? [String: Any])?["text"] as? String ?? $0["text"] as? String }.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private static func parts(_ o: [String: Any]) -> [[String: Any]] { ((o["candidates"] as? [[String: Any]])?.first?["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? [] }
    static func body(_ t: String) -> [String: Any] {
        let english = NLLanguageRecognizer.dominantLanguage(for: t) == .english, how = "low, calm, composed and precise, quietly confident and a little dry" + (english ? ", with a refined British accent" : "")
        return ["contents": [["role": "user", "parts": [["text": t, "speech_metadata": ["style": how]] as [String: Any]]] as [String: Any]], "generationConfig": ["responseModalities": ["AUDIO"], "speechConfig": ["voiceConfig": ["voice": voice]]] as [String: Any]]
    }
    /// The answer as sound, piece by piece, so it starts before all of it is made.
    static func sound(_ t: String, key: String, _ got: @escaping @MainActor (Data) -> Void) async throws {
        var r = Wire.google(says, "streamGenerateContent?alt=sse", key: key, body(t)); r.timeoutInterval = 20
        let (l, a) = try await Wire.session.bytes(for: r); guard (a as? HTTPURLResponse)?.statusCode == 200 else { throw Wire.Trouble(said: "Google didn't send a voice.") }
        for try await x in l.lines { try Task.checkCancellation(); let d = piece(x); if !d.isEmpty { await got(d) } }
    }
    /// The sound in one line of the stream: 16-bit samples, 24,000 a second.
    static func piece(_ l: String) -> Data {
        guard l.hasPrefix("data:"), let o = try? JSONSerialization.jsonObject(with: Data(l.dropFirst(5).utf8)) as? [String: Any] else { return Data() }
        return parts(o).compactMap { ($0["inlineData"] as? [String: Any])?["data"] as? String }.compactMap { Data(base64Encoded: $0) }.reduce(Data()) { $0 + ($1.starts(with: Data("RIFF".utf8)) ? $1.dropFirst(44) : $1) }
    }
    static func wav(_ s: [Int16], rate: Int = Catch.rate) -> Data {
        var d = Data("RIFF".utf8); func n(_ v: Int, _ bytes: Int) { for i in 0..<bytes { d.append(UInt8(truncatingIfNeeded: v >> (8 * i))) } }
        n(36 + s.count * 2, 4); d += Data("WAVEfmt ".utf8); n(16, 4); n(1, 2); n(1, 2); n(rate, 4); n(rate * 2, 4); n(2, 2); n(16, 2); d += Data("data".utf8); n(s.count * 2, 4)
        s.map(\.littleEndian).withUnsafeBytes { d.append(contentsOf: $0) }; return d
    }
}

/// Notices when somebody starts and stops speaking, from loudness alone. Silence is never sent anywhere.
struct Catch {
    static let rate = 16000, block = 320 // 20 milliseconds
    enum Now { case waiting, speaking, done, nothing }
    private(set) var kept: [Int16] = [], now = Now.waiting
    private var rest: [Float] = [], floor: Float?, loud = 0, quiet = 0, blocks = 0
    /// How long the level has hardly moved. A voice goes up and down all the time, and a fan doesn't.
    private var even = 0, about: Float = 0
    /// Decibels below the loudest a microphone can hear.
    static func level(_ s: ArraySlice<Float>) -> Float { var x: Float = 0; for v in s { x += v * v }; return 20 * log10(max(1e-6, (x / Float(max(1, s.count))).squareRoot())) }
    mutating func add(_ s: [Float]) -> Now {
        rest += s; var i = 0; defer { rest.removeFirst(min(i, rest.count)) }
        while rest.count - i >= Self.block, now == .waiting || now == .speaking { one(rest[i..<i + Self.block]); i += Self.block }
        return now
    }
    private mutating func one(_ b: ArraySlice<Float>) {
        let v = Self.level(b); var f = floor ?? min(v, -30); f = v < f ? f + (v - f) * 0.3 : min(v, f + (now == .speaking ? 0.01 : 0.08)); floor = f; blocks += 1
        kept += b.map { Int16(max(-1, min(1, $0)) * 32767) }; let line = max(f + 10, -48)
        if now == .waiting {
            loud = v > line ? loud + 1 : max(0, loud - 1); if loud >= 4 { now = .speaking; quiet = 0; blocks = 0; return }
            // A little from before the first word stays, so it isn't cut off.
            let most = 25 * Self.block; if kept.count > most { kept.removeFirst(kept.count - most) }; if blocks >= 300 { now = .nothing }
        } else {
            if abs(v - about) < 3 { even += 1; about += (v - about) * 0.1 } else { even = 1; about = v }
            if even >= 60 { kept.removeLast(min(kept.count, 45 * Self.block)); now = .done; return }
            quiet = v > line - 4 ? 0 : quiet + 1; if quiet >= 45 { kept.removeLast(min(kept.count, 30 * Self.block)); now = .done } else if blocks >= 3000 { now = .done }
        }
    }
}

/// Listens until you stop speaking, and has it turned into words.
final class Hearing {
    static let shared = Hearing()
    private let engine = AVAudioEngine(); private var tapped = false, turn = 0, caught = Catch(), job: Task<Void, Never>?
    private var heard: ((String) -> Void)?, done: ((String?) -> Void)?
    var key: () async -> String? = { nil }
    func start(heard: @escaping (String) -> Void, done: @escaping (String?) -> Void, began: @escaping () -> Void, level: ((CGFloat) -> Void)? = nil) {
        stop(); let mine = turn
        AVCaptureDevice.requestAccess(for: .audio) { ok in DispatchQueue.main.async { [self] in
            guard mine == turn else { return }; guard ok else { done("Allow Onset to use the microphone in System Settings, under Privacy."); return }
            let i = engine.inputNode, f = i.outputFormat(forBus: 0); guard f.sampleRate > 0, f.channelCount > 0, let to = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(Catch.rate), channels: 1, interleaved: false), let c = AVAudioConverter(from: f, to: to) else { done("No microphone was found."); return }
            begin(heard: heard, done: done); let live = turn; var tick = 0
            i.installTap(onBus: 0, bufferSize: 2048, format: f) { [weak self] b, _ in
                guard let self, let o = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * Double(Catch.rate) / f.sampleRate) + 64) else { return }
                var given = false, e: NSError?; c.convert(to: o, error: &e) { _, s in if given { s.pointee = .noDataNow; return nil }; given = true; s.pointee = .haveData; return b }
                guard e == nil, o.frameLength > 0, let d = o.floatChannelData?[0] else { return }; let l = Array(UnsafeBufferPointer(start: d, count: Int(o.frameLength))); tick += 1
                let loud: CGFloat? = level != nil && tick % 2 == 0 ? Self.loud(l) : nil
                DispatchQueue.main.async { guard live == self.turn, self.job == nil else { return }; if let v = loud { level?(v) }; self.push(l); if self.job != nil { level?(0) } }
            }; tapped = true; engine.prepare()
            do { try engine.start() } catch { stop(); done("The microphone didn't start."); return }; began()
        } }
    }
    /// From 0 to 1, the way an ear hears it.
    static func loud(_ l: [Float]) -> CGFloat { CGFloat(min(1, max(0, (Catch.level(l[...]) + 52) / 38))) }
    /// A new turn, without the microphone. Sound comes in through `push`.
    func begin(heard: @escaping (String) -> Void, done: @escaping (String?) -> Void) { stop(); self.heard = heard; self.done = done; caught = Catch() }
    func push(_ s: [Float]) {
        guard done != nil, job == nil else { return }
        switch caught.add(s) {
        case .waiting, .speaking: break
        case .nothing: end(nil)
        case .done:
            rest(); let mine = turn, said = caught.kept; caught = Catch()
            job = Task { @MainActor [weak self] in
                guard let self else { return }; var why: String?, w = ""
                do { guard let k = await key() else { throw Wire.Trouble(said: "Your key is missing. Connect Gemini again.") }; w = try await Speech.words(said, key: k) } catch { why = (error as? Wire.Trouble)?.said ?? "Google didn't hear that. Try again." }
                guard mine == turn else { return }; if !w.isEmpty { heard?(w) }; end(why)
            }
        }
    }
    func stop() { turn += 1; heard = nil; done = nil; job?.cancel(); job = nil; caught = Catch(); rest() }
    /// The microphone closes the moment you stop speaking.
    private func rest() { if engine.isRunning { engine.stop() }; if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false } }
    private func end(_ why: String?) { let d = done; stop(); d?(why) }
}

/// Reads answers aloud with Google's voice. When that can't be had, such as past the free limit, macOS reads instead, so a call never falls silent.
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    private lazy var mac: AVSpeechSynthesizer = { let s = AVSpeechSynthesizer(); s.delegate = self; return s }(); private var macBusy = false
    private var done: (() -> Void)?, turn = 0, job: Task<Void, Never>?, engine: AVAudioEngine?, player: AVAudioPlayerNode?, left = 0, whole = false, odd = Data()
    var key: () async -> String? = { nil }
    private static let form = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24000, channels: 1, interleaved: false)!
    func say(_ t: String, then d: @escaping () -> Void) {
        stop(); let p = Self.plain(t); guard !KeyTap.quiet, !p.isEmpty else { d(); return }; done = d; let mine = turn
        job = Task { @MainActor [weak self] in
            guard let self else { return }; var some = false
            do { guard let k = await key() else { throw Wire.Trouble(said: "") }; try await Speech.sound(p, key: k) { x in if mine == self.turn, self.play(x, mine) { some = true } } } catch {}
            guard mine == turn else { return }; if some { whole = true; if left == 0 { finish() } } else { aloud(p) }
        }
    }
    func stop() { turn += 1; done = nil; job?.cancel(); job = nil; whole = false; left = 0; odd = Data(); quietly(); if macBusy { macBusy = false; mac.stopSpeaking(at: .immediate) } }
    private func quietly() { player?.stop(); engine?.stop(); player = nil; engine = nil }
    private func finish() { let d = done; stop(); d?() }
    static func samples(_ d: Data) -> [Float] { d.withUnsafeBytes { r in (0..<d.count / 2).map { Float(Int16(littleEndian: r.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self))) / 32768 } } }
    private func play(_ d: Data, _ mine: Int) -> Bool {
        if engine == nil { let e = AVAudioEngine(), p = AVAudioPlayerNode(); e.attach(p); e.connect(p, to: e.mainMixerNode, format: Self.form); do { try e.start() } catch { return false }; guard onset_play(p) else { e.stop(); return false }; engine = e; player = p }
        // A sample can be split over two pieces.
        odd += d; let n = odd.count / 2 * 2; let s = Self.samples(Data(odd.prefix(n))); odd = Data(odd.dropFirst(n)); guard !s.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: Self.form, frameCapacity: AVAudioFrameCount(s.count)) else { return left > 0 }
        b.frameLength = b.frameCapacity; s.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: s.count) }; left += 1
        player?.scheduleBuffer(b, completionCallbackType: .dataPlayedBack) { [weak self] _ in DispatchQueue.main.async { guard let self, mine == self.turn else { return }; self.left -= 1; if self.whole, self.left == 0 { self.finish() } } }; return true
    }
    private func aloud(_ p: String) { let u = AVSpeechUtterance(string: p); u.voice = Self.pick(p); u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.04; macBusy = true; mac.speak(u) }
    func speechSynthesizer(_ y: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { DispatchQueue.main.async { guard self.macBusy else { return }; self.macBusy = false; self.finish() } }
    /// Signs that are only there for the eye aren't read out, and a link becomes a word.
    static func plain(_ t: String) -> String {
        var x = t.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
        x = x.replacingOccurrences(of: #"https?://\S+"#, with: "the link", options: .regularExpression).replacingOccurrences(of: #"[*_`#>|]+"#, with: "", options: .regularExpression)
        return x.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// The best voice installed for the language of the answer: the Mac's own region first, then the more natural ones.
    static func pick(_ t: String) -> AVSpeechSynthesisVoice? {
        let mine = Locale.preferredLanguages.first ?? "en-US", said = t.count > 24 ? NLLanguageRecognizer.dominantLanguage(for: t)?.rawValue ?? mine : mine, lang = String(said.prefix(2))
        let l = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(lang) && !$0.voiceTraits.contains(.isNoveltyVoice) }
        return l.max { score($0, mine) < score($1, mine) } ?? AVSpeechSynthesisVoice(language: mine)
    }
    private static func score(_ v: AVSpeechSynthesisVoice, _ mine: String) -> Int { v.quality.rawValue * 10 + (v.language == mine ? 5 : 0) + (v.identifier == AVSpeechSynthesisVoice(language: v.language)?.identifier ? 2 : 0) }
    /// A spoken yes or no. Anything that holds a no counts as no, and anything else is asked again.
    static func yes(_ t: String) -> Bool? {
        let w = Set(t.lowercased().replacingOccurrences(of: "’", with: "'").components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: "'")).inverted))
        if !w.isDisjoint(with: ["no", "nope", "nah", "not", "don't", "dont", "never", "stop", "cancel", "wait", "non", "nein", "nee"]) { return false }
        return w.isDisjoint(with: ["yes", "yeah", "yep", "yup", "sure", "ok", "okay", "please", "oui", "ja", "si", "sí"]) ? nil : true
    }
}
