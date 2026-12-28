import AVFoundation
import os

/// One open line to Google for a whole call. Sound goes there while you speak and comes back while it answers, so there is no waiting for a recording to be sent, written down and read out. Google works out when you have finished, and you can talk over it.
final class Phone {
    /// Something that carries messages. Checks use one without a network.
    protocol Cord: AnyObject { func open(_ u: URL, got: @escaping (Data) -> Void, closed: @escaping (Int, String) -> Void); func send(_ s: String); func close() }
    enum Event { case ready, heard(String), says(String), sound(Data), cut, over, wants([Wire.Call]), withdrew([String]), ended(String?), useOldWay }

    /// The one Google recommends, and the one before it.
    static let models = ["gemini-live-1", "gemini-4-live"]
    static let host = "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent"
    static var cord: () -> Cord = { Wired() }
    private static let log = Logger(subsystem: "app.cove.Cove", category: "call")
    private var line: Cord?, turn = 0, at = 0, tries = 0, key = "", system = "", skills: [Skill] = [], wait: [String] = []
    /// With this a new line goes on where the last one was.
    private(set) var handle: String?
    private(set) var ready = false
    private let tell: (Event) -> Void
    init(_ t: @escaping (Event) -> Void) { tell = t }

    /// Names that are easily misheard. A fixed list, so nothing about this Mac goes along.
    static let names = ["Orson", "Onset", "YouTube", "Google Chrome", "Safari", "Gmail", "Google Docs", "Spotify", "Apple Music", "Netflix", "Discord", "WhatsApp", "Telegram", "Slack", "Zoom", "Obsidian", "Notion", "Finder", "System Settings", "App Store", "Terminal", "Xcode", "Visual Studio Code", "GitHub", "Claude", "ChatGPT", "Gemini", "DaVinci Resolve", "Final Cut Pro", "After Effects", "Premiere Pro", "Photoshop", "Figma", "Blender", "CapCut", "OBS Studio", "Minecraft", "Roblox", "Steam", "Reddit", "TikTok", "Instagram", "Twitch", "Wikipedia", "Amazon", "VLC", "Downloads folder", "Trash", "screenshot", "wallpaper", "dark mode"]
    /// Whether Google takes the languages and the names as a help. If it ever refuses them, calls go on without.
    static var hints = true
    static func setup(_ model: String, _ system: String, _ skills: [Skill], _ handle: String?) -> [String: Any] {
        // Without a language Google gives its voices an American accent, whatever they are asked for.
        var speech: [String: Any] = ["voiceConfig": ["prebuiltVoiceConfig": ["voiceName": Speech.voice]]]; if hints, Locale.preferredLanguages.first?.hasPrefix("en") != false { speech["languageCode"] = "en-GB" }
        let help: [String: Any] = hints ? ["languageCodes": Array(Locale.preferredLanguages.prefix(4)), "customVocabulary": names] : [:]
        let tools = skills.map { s -> [String: Any] in var f: [String: Any] = ["name": s.id, "description": s.what, "behavior": "BLOCKING"]; if !s.parts.isEmpty { var p = s.schema; p["additionalProperties"] = nil; f["parameters"] = p }; return f }
        return ["setup": ["model": "models/" + model, "generationConfig": ["responseModalities": ["AUDIO"], "speechConfig": speech] as [String: Any],
                          "systemInstruction": ["parts": [["text": system]]], "tools": [["functionDeclarations": tools]],
                          "realtimeInputConfig": ["automaticActivityDetection": ["endOfSpeechSensitivity": "END_SENSITIVITY_LOW", "prefixPaddingMs": 500, "silenceDurationMs": 700] as [String: Any]],
                          "inputAudioTranscription": help, "outputAudioTranscription": [String: Any](), "sessionResumption": handle.map { ["handle": $0] } ?? [String: Any](), "contextWindowCompression": ["slidingWindow": [String: Any]()]] as [String: Any]]
    }
    func open(key k: String, system s: String, skills l: [Skill], handle h: String? = nil) { key = k; system = s; skills = l; at = 0; tries = 0; handle = h; connect() }
    private func connect() {
        turn += 1; let mine = turn; ready = false; line?.close(); let c = Self.cord(); line = c
        var u = URLComponents(string: Self.host)!; u.queryItems = [URLQueryItem(name: "key", value: key)]; guard let url = u.url else { return }
        c.open(url, got: { [weak self] d in DispatchQueue.main.async { guard let self, mine == self.turn else { return }; self.take(d) } }, closed: { [weak self] n, why in DispatchQueue.main.async { guard let self, mine == self.turn else { return }; self.fell(n, why) } })
        c.send(Self.text(Self.setup(Self.models[at], system, skills, handle)))
        DispatchQueue.main.asyncAfter(deadline: .now() + 9) { [weak self] in guard let self, mine == self.turn, !self.ready else { return }; self.fell(0, "") }
    }
    static func text(_ o: [String: Any]) -> String { (try? JSONSerialization.data(withJSONObject: o)).map { String(decoding: $0, as: UTF8.self) } ?? "{}" }

    private func send(_ o: [String: Any]) { let t = Self.text(o); if ready { line?.send(t) } else { wait.append(t); if wait.count > 220 { wait.removeFirst() } } }
    /// What you say while the line is still being made is kept for a moment, so the first words count.
    func sound(_ s: [Int16]) { let d = s.map(\.littleEndian).withUnsafeBytes { Data($0) }; send(["realtimeInput": ["audio": ["data": d.base64EncodedString(), "mimeType": "audio/pcm;rate=16000"]]]) }
    func silent() { send(["realtimeInput": ["audioStreamEnd": true]]) }
    /// A picture of the app it is working in.
    func see(_ d: Data) { send(["realtimeInput": ["video": ["data": d.base64EncodedString(), "mimeType": "image/jpeg"]]]) }
    /// Words from Onset itself, about something that happened after the assistant had been answered.
    func note(_ t: String) { send(["realtimeInput": ["text": t]]) }
    func answer(_ c: Wire.Call, _ t: String) { send(["toolResponse": ["functionResponses": [["id": c.id, "name": c.name, "response": ["result": t]] as [String: Any]]]]) }
    func close() { turn += 1; line?.close(); line = nil; ready = false; wait = []; key = ""; handle = nil }

    private func take(_ d: Data) {
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
        if o["setupComplete"] != nil { ready = true; let l = wait; wait = []; l.forEach { line?.send($0) }; tell(.ready) }
        if let r = o["sessionResumptionUpdate"] as? [String: Any], let h = r["newHandle"] as? String, !h.isEmpty, r["resumable"] as? Bool == true { handle = h }
        if let c = o["serverContent"] as? [String: Any] {
            tries = 0
            if c["interrupted"] as? Bool == true { tell(.cut) }
            if let t = (c["inputTranscription"] as? [String: Any])?["text"] as? String, !t.isEmpty { tell(.heard(t)) }
            for p in (c["modelTurn"] as? [String: Any])?["parts"] as? [[String: Any]] ?? [] { if let i = p["inlineData"] as? [String: Any], (i["mimeType"] as? String ?? "audio/pcm").hasPrefix("audio/"), let s = (i["data"] as? String).flatMap({ Data(base64Encoded: $0) }) { tell(.sound(s)) } }
            if let t = (c["outputTranscription"] as? [String: Any])?["text"] as? String, !t.isEmpty { tell(.says(t)) }
            if c["turnComplete"] as? Bool == true { tell(.over) }
        }
        if let l = (o["toolCall"] as? [String: Any])?["functionCalls"] as? [[String: Any]] { tell(.wants(l.compactMap { f in guard let i = f["id"] as? String, let n = f["name"] as? String else { return nil }; return Wire.Call(id: i, name: n, input: f["args"] as? [String: Any] ?? [:]) })) }
        if let l = (o["toolCallCancellation"] as? [String: Any])?["ids"] as? [String] { tell(.withdrew(l)) }
        // Google is about to close this line, so a new one takes over and goes on where this one was.
        if o["goAway"] != nil, handle != nil { connect() }
    }
    /// The line is gone. Most of the time a new one can go on with the same conversation.
    private func fell(_ n: Int, _ why: String) {
        let l = why.lowercased(), was = ready; ready = false; Self.log.notice("the line closed: \(n, privacy: .public) \(why, privacy: .private)")
        if l.contains("api key") || l.contains("api_key") || n == 400 || n == 401 { finish(Wire.words(.gemini, 400, "api key")); return }
        if l.contains("quota") || l.contains("resource_exhausted") || l.contains("resource exhausted") || l.contains("rate limit") || n == 429 { finish(Wire.words(.gemini, 429, "")); return }
        if l.contains("inactivity") { finish(nil); return }
        if n == 403 || l.contains("permission") { finish(Wire.words(.gemini, 403, "")); return }
        if !was, Self.hints, n == 1007 || l.contains("invalid argument") || l.contains("unknown name") { Self.hints = false; connect(); return }
        // A model that is gone, not offered to this account, or that wants to be spoken to differently by now.
        if !was, n == 404 || n == 1007 || l.contains("not found") || l.contains("not supported") || l.contains("not available") { if at + 1 < Self.models.count { at += 1; handle = nil; connect() } else { line = nil; tell(.useOldWay) }; return }
        // An old conversation may be too old to go on with. Then a new one starts.
        if !was { handle = nil }
        tries += 1; guard tries <= 3 else { finish("The connection to Gemini was lost. Check your internet connection."); return }
        turn += 1; let mine = turn; DispatchQueue.main.asyncAfter(deadline: .now() + [0.2, 1, 2][tries - 1]) { [weak self] in guard let self, mine == self.turn else { return }; self.connect() }
    }
    private func finish(_ why: String?) { close(); tell(.ended(why)) }

    /// The real thing. The address holds the key, so nothing about it is ever written down.
    final class Wired: NSObject, Cord, URLSessionWebSocketDelegate {
        private var session: URLSession?, task: URLSessionWebSocketTask?, gone: ((Int, String) -> Void)?
        func open(_ u: URL, got: @escaping (Data) -> Void, closed: @escaping (Int, String) -> Void) {
            let c = URLSessionConfiguration.ephemeral; c.urlCache = nil; c.httpCookieStorage = nil; c.timeoutIntervalForRequest = 60; c.networkServiceType = .avStreaming
            let s = URLSession(configuration: c, delegate: self, delegateQueue: nil), t = s.webSocketTask(with: u); t.maximumMessageSize = 16 << 20; session = s; task = t; gone = closed; t.resume(); listen(t, got)
        }
        private func listen(_ t: URLSessionWebSocketTask, _ got: @escaping (Data) -> Void) {
            t.receive { [weak self] r in switch r { case .success(.data(let d)): got(d); self?.listen(t, got); case .success(.string(let s)): got(Data(s.utf8)); self?.listen(t, got); case .success: self?.listen(t, got); case .failure: DispatchQueue.global().asyncAfter(deadline: .now() + 0.15) { self?.end((t.response as? HTTPURLResponse).map { $0.statusCode == 101 ? 0 : $0.statusCode } ?? 0, "") } } }
        }
        func urlSession(_ s: URLSession, webSocketTask t: URLSessionWebSocketTask, didCloseWith c: URLSessionWebSocketTask.CloseCode, reason: Data?) { end(c.rawValue, reason.map { String(decoding: $0, as: UTF8.self) } ?? "") }
        private let lock = NSLock()
        private func end(_ n: Int, _ why: String) { lock.lock(); let g = gone; gone = nil; lock.unlock(); g?(n, why); session?.finishTasksAndInvalidate() }
        func send(_ s: String) { task?.send(.string(s)) { _ in } }
        func close() { lock.lock(); gone = nil; lock.unlock(); task?.cancel(with: .normalClosure, reason: nil); session?.invalidateAndCancel(); session = nil; task = nil }
    }
}

/// The microphone and the speaker of a call, in one engine, so macOS can take the assistant's own voice out of what the microphone hears.
final class Talker {
    /// What the microphone heard, sixteen thousand samples a second, and how loud it was. On the main thread, like the rest.
    var heard: (([Int16], CGFloat) -> Void)?, silent: (() -> Void)?, trouble: ((String) -> Void)?, began: (() -> Void)?
    /// Whether you can talk over it. Without macOS's help it would hear itself, so then it only listens while it is quiet.
    private(set) var over = false
    private let q = DispatchQueue(label: "app.cove.talk", qos: .userInteractive)
    private var engine: AVAudioEngine?, player: AVAudioPlayerNode?, turn = 0, words = 0, left = 0, odd = Data(), alive = false, told = false, change: NSObjectProtocol?
    /// What went on with the microphone, never what was said.
    private static let log = Logger(subsystem: "app.cove.Cove", category: "call")
    private static let form = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24000, channels: 1, interleaved: false)!
    var playing: Bool { left > 0 }

    func start() {
        turn += 1; let mine = turn
        AVCaptureDevice.requestAccess(for: .audio) { ok in DispatchQueue.main.async { [weak self] in
            guard let self, mine == self.turn else { return }; guard ok else { self.trouble?("Allow Onset to use the microphone in System Settings, under Privacy."); return }; self.told = false; self.build(mine, 0)
        } }
    }
    func stop() { turn += 1; words += 1; left = 0; odd = Data(); alive = false; q.async { [self] in tear() } }
    private func tear() { if let c = change { NotificationCenter.default.removeObserver(c); change = nil }; if let e = engine { _ = onset_try { e.inputNode.removeTap(onBus: 0); self.player?.stop(); e.stop() } }; engine = nil; player = nil }

    /// Three times with macOS's help against echo and noise, and then without, for microphones that can't do it.
    private func build(_ mine: Int, _ go: Int) {
        alive = false; left = 0; let clean = go < 3
        q.async { [weak self] in
            guard let self else { return }; tear(); let e = AVAudioEngine(), p = AVAudioPlayerNode(), i = e.inputNode; var tidy = false, fine = false
            func fail() { tear(); DispatchQueue.main.async { if mine == self.turn { clean ? self.build(mine, go + 1) : self.trouble?("The microphone didn't start.") } } }
            if clean { _ = onset_try { tidy = (try? i.setVoiceProcessingEnabled(true)) != nil }; if tidy { i.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min) } }
            guard i.outputFormat(forBus: 0).sampleRate > 0, i.outputFormat(forBus: 0).channelCount > 0 else { DispatchQueue.main.async { if mine == self.turn { clean ? self.build(mine, 3) : self.trouble?("No microphone was found.") } }; return }
            // The way to the speaker needs the rate of the microphone. Left to itself macOS takes 44100, and then its help against echo refuses to start.
            let rate = i.outputFormat(forBus: 0).sampleRate, ear = Ear()
            let why = onset_try {
                e.attach(p); e.connect(p, to: e.mainMixerNode, format: Self.form); e.connect(e.mainMixerNode, to: e.outputNode, format: AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2))
                i.installTap(onBus: 0, bufferSize: 2400, format: nil) { [weak self] b, _ in let l = ear.take(b); guard !l.isEmpty else { return }; let loud = Hearing.loud(l), s = l.map { Int16(max(-1, min(1, $0)) * 32767) }; DispatchQueue.main.async { guard let self, mine == self.turn else { return }; if !self.alive { self.alive = true; if !self.told { self.told = true; self.began?() } }; self.heard?(s, loud) } }
            }
            engine = e; player = p
            // macOS often stops the engine once, right after its start, and then it only has to go on. Headphones that connect in the middle of a call change everything underneath, so then it starts again with those.
            change = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: e, queue: nil) { [weak self] _ in self?.q.async { self?.again(mine, rate) } }
            if why == nil { _ = onset_try { e.prepare(); fine = (try? e.start()) != nil } }
            Self.log.notice("microphone \(fine ? "on" : "failed", privacy: .public), against echo \(tidy, privacy: .public), try \(go, privacy: .public), rate \(rate, privacy: .public)")
            // macOS may stop the engine in the very next moment. The player then starts with the first words instead.
            guard fine else { fail(); return }; _ = onset_play(p)
            DispatchQueue.main.async { guard mine == self.turn else { return }; self.over = tidy
                // Some microphones stay silent with macOS's help. Then it does without.
                if clean { DispatchQueue.main.asyncAfter(deadline: .now() + 1 + Double(go) * 0.75) { if mine == self.turn, !self.alive { Self.log.notice("no sound, once more"); self.build(mine, go + 1) } } } }
        }
    }
    /// On the queue of the engine.
    private func again(_ mine: Int, _ rate: Double) {
        guard let e = engine, let p = player, !e.isRunning else { return }; var fine = false
        if e.inputNode.outputFormat(forBus: 0).sampleRate == rate { _ = onset_try { fine = (try? e.start()) != nil }; if fine { fine = e.isRunning; _ = onset_play(p) } }
        Self.log.notice("macOS stopped the sound, \(fine ? "going on" : "starting over", privacy: .public)")
        // Going on is only good when sound really comes in again.
        if fine { DispatchQueue.main.async { guard mine == self.turn else { return }; self.alive = false; DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if mine == self.turn, !self.alive { self.turn += 1; self.words += 1; self.silent?(); self.build(self.turn, 0) } } }; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { guard mine == self.turn else { return }; self.turn += 1; self.words += 1; self.silent?(); self.build(self.turn, 0) }
    }
    func play(_ d: Data) {
        odd += d; let n = odd.count / 2 * 2, s = Voice.samples(Data(odd.prefix(n))); odd = Data(odd.dropFirst(n)); guard !s.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: Self.form, frameCapacity: AVAudioFrameCount(s.count)) else { return }
        b.frameLength = b.frameCapacity; s.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: s.count) }; left += 1; let mine = words
        q.async { [weak self] in
            let done = { DispatchQueue.main.async { guard let self, mine == self.words, self.left > 0 else { return }; self.left -= 1; if self.left == 0 { self.silent?() } } }
            guard let p = self?.player, self?.engine?.isRunning == true, p.isPlaying || onset_play(p) else { done(); return }
            if onset_try({ p.scheduleBuffer(b, completionCallbackType: .dataPlayedBack) { _ in done() } }) != nil { done() }
        }
    }
    /// Stops talking at once.
    func hush() { words += 1; left = 0; odd = Data(); q.async { [weak self] in guard let self, let p = player else { return }; _ = onset_try { p.stop() }; if engine?.isRunning == true { _ = onset_play(p) } } }

    /// Turns whatever a microphone gives into one channel of sixteen thousand samples a second.
    final class Ear {
        private var c: AVAudioConverter?, from: AVAudioFormat?; private let to = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
        func take(_ b: AVAudioPCMBuffer) -> [Float] {
            guard b.frameLength > 0, let d = b.floatChannelData, let f = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: b.format.sampleRate, channels: 1, interleaved: false), let m = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: b.frameLength) else { return [] }
            // The first channel is the voice. The others, when there are any, are for macOS itself.
            m.frameLength = b.frameLength; let step = b.stride; for i in 0..<Int(b.frameLength) { m.floatChannelData![0][i] = d[0][i * step] }
            if f.sampleRate == 16000 { return Array(UnsafeBufferPointer(start: m.floatChannelData![0], count: Int(m.frameLength))) }
            if from != f { from = f; c = AVAudioConverter(from: f, to: to) }
            guard let c, let o = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * 16000 / f.sampleRate) + 64) else { return [] }
            var given = false, e: NSError?; c.convert(to: o, error: &e) { _, s in if given { s.pointee = .noDataNow; return nil }; given = true; s.pointee = .haveData; return m }
            return e == nil && o.frameLength > 0 ? Array(UnsafeBufferPointer(start: o.floatChannelData![0], count: Int(o.frameLength))) : []
        }
    }
}
