import AppKit
import EventKit

/// Who answers the assistant.
enum Maker: String, Codable, CaseIterable, Identifiable {
    case none, claude, openai, gemini, ollama
    var id: String { rawValue }
    static let real: [Maker] = [.claude, .openai, .gemini, .ollama]
    var title: String { ["none": "Nobody", "claude": "Claude", "openai": "ChatGPT", "gemini": "Gemini", "ollama": "This Mac"][rawValue]! }
    var note: String { ["none": "", "claude": "By Anthropic", "openai": "By OpenAI", "gemini": "By Google", "ollama": "Free, with Ollama"][rawValue]! }
    var symbol: String { ["none": "circle.slash", "claude": "sparkle", "openai": "bubble.left.and.text.bubble.right", "gemini": "diamond", "ollama": "laptopcomputer"][rawValue]! }
    var keyed: Bool { self != .none && self != .ollama }
    var base: String { ["none": "", "claude": "https://api.anthropic.com/v1/", "openai": "https://api.openai.com/v1/", "gemini": "https://generativelanguage.googleapis.com/v1beta/openai/", "ollama": "http://localhost:11434/v1/"][rawValue]! }
    /// Where to get a key, or the app that runs models here.
    var page: URL? { URL(string: ["claude": "https://platform.claude.com/settings/keys", "openai": "https://platform.openai.com/api-keys", "gemini": "https://aistudio.google.com/apikey", "ollama": "https://ollama.com/download"][rawValue] ?? "") }
}
struct MindModel: Codable, Equatable, Identifiable { var id: String, name: String }
struct MindPrefs: Codable, Equatable {
    var maker = Maker.none, model = "", models: [MindModel] = []
    var ready: Bool { maker != .none && !model.isEmpty }
    var name: String { models.first { $0.id == model }?.name ?? model }
}

/// What goes over the wire, and what comes back. Claude has its own language; the others share one.
enum Wire {
    struct Trouble: Error, Equatable { let said: String }
    struct Call { let id: String, name: String, input: [String: Any] }
    /// `raw` is exactly what came back, and goes along unchanged with the next question.
    struct Reply { var text = "", calls: [Call] = [], raw: [String: Any] = [:] }
    /// Nothing is kept on disk, neither questions nor answers.
    static var session: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 120; c.urlCache = nil; c.httpCookieStorage = nil; return URLSession(configuration: c) }()
    static func request(_ m: Maker, _ path: String, key: String?, _ body: [String: Any]? = nil) -> URLRequest {
        var r = URLRequest(url: URL(string: m.base + path)!); r.setValue("Onset", forHTTPHeaderField: "User-Agent")
        if m == .claude { r.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version"); if let k = key { r.setValue(k, forHTTPHeaderField: "x-api-key") } } else if let k = key { r.setValue("Bearer " + k, forHTTPHeaderField: "Authorization") }
        if let b = body { r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try? JSONSerialization.data(withJSONObject: b); if b["fallbacks"] != nil { r.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta") } }
        return r
    }
    static func ask(_ m: Maker, _ r: URLRequest) async throws -> [String: Any] {
        let d: Data, a: URLResponse
        do { (d, a) = try await session.data(for: r) } catch is CancellationError { throw CancellationError() } catch let e as URLError {
            if e.code == .cancelled { throw CancellationError() }
            throw Trouble(said: m == .ollama ? "Ollama isn't running. Open it and try again." : e.code == .timedOut ? "\(m.title) took too long to answer. Try again." : "\(m.title) can't be reached. Check your internet connection.")
        }
        let code = (a as? HTTPURLResponse)?.statusCode ?? 0, any = try? JSONSerialization.jsonObject(with: d)
        let o = any as? [String: Any] ?? (any as? [[String: Any]])?.first // Google puts what went wrong in a list
        guard code == 200, let o else { throw Trouble(said: words(m, code, (o?["error"] as? [String: Any])?["message"] as? String ?? o?["error"] as? String ?? "")) }
        return o
    }
    static func words(_ m: Maker, _ code: Int, _ said: String) -> String {
        let l = said.lowercased()
        if m == .gemini { // Google has its own codes for these two.
            if code == 400, l.contains("api key") { return "Gemini didn't accept that key." }
            if code == 429 { return "Gemini has reached its limit for now. Wait a little, or choose another model." }
        }
        if l.contains("credit balance") || l.contains("quota") || l.contains("billing") { return "Your \(m.title) account has no credit left for this. Add some on its website." }
        switch code {
        case 401: return "\(m.title) didn't accept that key."
        case 403: return "That key isn't allowed to do this."
        case 404: return "\(m.title) doesn't have that model any more. Choose another one."
        case 429: return "\(m.title) wants you to wait a moment. Try again soon."
        case 500...: return "\(m.title) is busy right now. Try again soon."
        default: return said.isEmpty ? "\(m.title) gave an answer Onset can't read." : "\(m.title) says: " + String(said.prefix(180))
        }
    }

    // MARK: Models

    static func models(_ m: Maker, _ o: [String: Any]) -> [MindModel] {
        let l = o["data"] as? [[String: Any]] ?? []
        switch m {
        case .claude: return l.compactMap { d in (d["id"] as? String).map { MindModel(id: $0, name: d["display_name"] as? String ?? $0) } }
        case .openai:
            // Their list also holds models for pictures, sound and search, which can't use tools.
            let not = ["audio", "realtime", "image", "tts", "transcribe", "search", "instruct", "embedding", "codex", "live"]
            return l.sorted { ($0["created"] as? Double ?? 0) > ($1["created"] as? Double ?? 0) }.compactMap { $0["id"] as? String }.filter { i in (i.hasPrefix("gpt-") || i.range(of: "^o[0-9]", options: .regularExpression) != nil) && !not.contains { i.contains($0) } }.map { MindModel(id: $0, name: $0.replacingOccurrences(of: "gpt-", with: "GPT-")) }
        case .gemini:
            // Their list also holds models for pictures, sound, video and robots.
            let not = ["image", "banana", "tts", "live", "audio", "transcribe", "translate", "embedding", "decision", "omni", "robotics", "computer", "research"]
            return l.compactMap { ($0["id"] as? String)?.replacingOccurrences(of: "models/", with: "") }.filter { i in i.hasPrefix("gemini-") && !not.contains { i.contains($0) } }
                .sorted { $0.compare($1, options: .numeric) == .orderedDescending }.map { MindModel(id: $0, name: $0.replacingOccurrences(of: "-", with: " ").capitalized) }
        default: return l.compactMap { $0["id"] as? String }.sorted().map { MindModel(id: $0, name: $0) }
        }
    }
    static func usual(_ m: Maker, _ l: [MindModel]) -> String {
        // For Gemini, one that Google also offers without paying.
        let best = m == .claude ? ["claude-opus-5-6"] : m == .gemini ? ["gemini-helium", "gemini-3.8-flash", "gemini-flash-latest"] : []
        return best.first { b in l.contains { $0.id == b } } ?? l.first?.id ?? ""
    }

    // MARK: Questions and answers

    /// These think before they answer, and a small request needs little of it.
    static func eager(_ id: String) -> Bool { ["claude-fable-5", "claude-opus-5", "claude-sonnet-5", "claude-haiku-5"].contains { id.hasPrefix($0) } }
    /// These can hand a question they decline to another model by themselves.
    static let backed: Set<String> = ["claude-fable-5-2", "claude-fable-5-1", "claude-opus-5-6", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-6", "claude-sonnet-5-5"]
    static func body(_ m: Maker, _ model: String, system: String, talk: [[String: Any]], skills: [Skill]) -> [String: Any] {
        if m == .claude {
            var b: [String: Any] = ["model": model, "max_tokens": 16000, "system": system, "messages": talk, "tools": skills.map { ["name": $0.id, "description": $0.what, "input_schema": $0.schema] as [String: Any] }]
            if eager(model) { b["output_config"] = ["effort": "low"] }; if backed.contains(model) { b["fallbacks"] = "default" }; return b
        }
        var b: [String: Any] = ["model": model, "messages": [["role": "system", "content": system]] + talk, "tools": skills.map { s in
            var f: [String: Any] = ["name": s.id, "description": s.what, "parameters": s.schema]
            // Google's own form of these knows fewer words, and none for "nothing to fill in".
            if m == .gemini { var p = s.schema; p["additionalProperties"] = nil; f["parameters"] = s.parts.isEmpty ? nil : p }
            return ["type": "function", "function": f] as [String: Any] }]
        if m == .gemini { b["reasoning_effort"] = "low" }; return b
    }
    static func reply(_ m: Maker, _ o: [String: Any]) throws -> Reply {
        var r = Reply(); let bad = Trouble(said: "\(m.title) gave an answer Onset can't read.")
        if m == .claude {
            guard let c = o["content"] as? [[String: Any]], let stop = o["stop_reason"] as? String else { throw bad }
            if stop == "refusal" { throw Trouble(said: "\(m.title) won't help with that.") }; if stop == "max_tokens" { throw Trouble(said: "The answer was too long. Ask for something shorter.") }
            r.raw = ["role": "assistant", "content": c]; r.text = c.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined(separator: "\n")
            if stop == "tool_use" { r.calls = c.filter { $0["type"] as? String == "tool_use" }.compactMap { b in guard let i = b["id"] as? String, let n = b["name"] as? String else { return nil }; return Call(id: i, name: n, input: b["input"] as? [String: Any] ?? [:]) } }
        } else {
            guard let c = (o["choices"] as? [[String: Any]])?.first, let g = c["message"] as? [String: Any] else { throw bad }
            if c["finish_reason"] as? String == "length" { throw Trouble(said: "The answer was too long. Ask for something shorter.") }
            r.raw = g; r.text = g["content"] as? String ?? g["refusal"] as? String ?? ""
            r.calls = (g["tool_calls"] as? [[String: Any]] ?? []).compactMap { b in guard let i = b["id"] as? String, let f = b["function"] as? [String: Any], let n = f["name"] as? String else { return nil }
                return Call(id: i, name: n, input: (f["arguments"] as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [String: Any] ?? f["arguments"] as? [String: Any] ?? [:]) }
        }
        r.text = r.text.trimmingCharacters(in: .whitespacesAndNewlines); return r
    }
    static func results(_ m: Maker, _ l: [(id: String, text: String, failed: Bool)]) -> [[String: Any]] {
        m == .claude ? [["role": "user", "content": l.map { x in var d: [String: Any] = ["type": "tool_result", "tool_use_id": x.id, "content": x.text]; if x.failed { d["is_error"] = true }; return d }]]
            : l.map { ["role": "tool", "tool_call_id": $0.id, "content": ($0.failed ? "Failed: " : "") + $0.text] }
    }
}

/// One thing the assistant may do. Everything it can do is in this list, and nothing else.
struct Skill: Identifiable {
    enum Kind { case text, number, yes, one([String]) }
    struct Part { let name: String, kind: Kind, what: String; var must = true }
    struct Wrong: Error { let said: String }
    /// What was asked, with each value already checked.
    struct Input {
        let d: [String: Any]
        func text(_ k: String) -> String { (d[k] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        func number(_ k: String) -> Double { (d[k] as? NSNumber)?.doubleValue ?? 0 }
        func yes(_ k: String) -> Bool { (d[k] as? NSNumber)?.boolValue ?? false }
    }
    let id: String, what: String, parts: [Part]
    /// What it says while it does it.
    let doing: (Input) -> String
    /// The question to ask you first, for anything that can't simply be undone.
    var asks: (Input) -> String? = { _ in nil }
    let run: @MainActor (Input) async throws -> String
    var schema: [String: Any] {
        var p: [String: Any] = [:]
        for x in parts { switch x.kind { case .text: p[x.name] = ["type": "string", "description": x.what]; case .number: p[x.name] = ["type": "number", "description": x.what]; case .yes: p[x.name] = ["type": "boolean", "description": x.what]; case .one(let l): p[x.name] = ["type": "string", "enum": l, "description": x.what] as [String: Any] } }
        return ["type": "object", "properties": p, "required": parts.filter(\.must).map(\.name), "additionalProperties": false]
    }
    /// Models make mistakes, so nothing runs on a value of the wrong kind.
    func check(_ d: [String: Any]) throws -> Input {
        for x in parts {
            guard let v = d[x.name], !(v is NSNull) else { if x.must { throw Wrong(said: "\(x.name) is missing") }; continue }
            let ok: Bool; switch x.kind { case .text: ok = v is String; case .number: ok = (v as? NSNumber).map { CFGetTypeID($0) != CFBooleanGetTypeID() && $0.doubleValue.isFinite } ?? false; case .yes: ok = (v as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false; case .one(let l): ok = (v as? String).map(l.contains) ?? false }
            if !ok { throw Wrong(said: "\(x.name) has the wrong kind of value") }
        }
        return Input(d: d)
    }

    // MARK: What it can do

    static func when(_ s: String) -> Date? { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); for p in ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm", "yyyy-MM-dd'T'HH:mm:ss"] { f.dateFormat = p; if let d = f.date(from: s) { return d } }; return ISO8601DateFormatter().date(from: s) }
    static func say(_ d: Date) -> String { d.formatted(date: .abbreviated, time: .shortened) }
    /// Only addresses of websites, never files or other apps' links.
    static func site(_ s: String) -> URL? { let t = s.contains("://") ? s : "https://" + s; guard let u = URL(string: t), ["https", "http"].contains(u.scheme?.lowercased()), u.host?.contains(".") == true, u.user == nil else { return nil }; return u }
    static func letter(to: String, _ subject: String, _ body: String) -> URL? {
        func e(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")) ?? "" }
        let who = to.split { ",; ".contains($0) }.map(String.init).filter { $0.contains("@") }.map { e($0).replacingOccurrences(of: "%40", with: "@") }.joined(separator: ",")
        return URL(string: "mailto:\(who)?subject=\(e(subject))&body=\(e(body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n")))")
    }
    /// Documents open. Anything that would run stays shut.
    static func safe(_ u: URL) -> Bool {
        guard let v = try? u.resourceValues(forKeys: [.contentTypeKey, .isDirectoryKey, .isPackageKey, .isExecutableKey]) else { return false }
        if v.isDirectory == true { return v.isPackage != true }; let t = v.contentType
        return v.isExecutable != true && ![.executable, .script, .application, .diskImage, .archive, .internetLocation, .aliasFile, .symbolicLink].contains { t?.conforms(to: $0) == true } && !["pkg", "mpkg", "command", "terminal", "workflow", "scpt", "mobileconfig", "webloc", "jar", "shortcut", "prefpane"].contains(u.pathExtension.lowercased())
    }
    private static func app(_ n: String) -> URL? { let l = AppEntry.scan(["/Applications", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]); if let a = AppEntry.search(n, l, names: [:]).first { return URL(fileURLWithPath: a.path) }; return n.lowercased() == "safari" ? NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") : n.lowercased() == "finder" ? NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder") : nil }
    private static func running(_ n: String) -> NSRunningApplication? { Quitter.apps().compactMap { a in Fuzzy.score(n, a.localizedName ?? "").map { (a, $0) } }.filter { $0.1 >= 600 }.max { $0.1 < $1.1 }?.0 }
    /// Onset's own actions that suit a request. The assistant itself isn't one of them.
    static var acts: [Act] { Act.all.filter { Tools.shared.has($0.feat) && $0.feat != .assistant } }

    static var all: [Skill] {
        var l: [Skill] = [
            Skill(id: "open_app", what: "Open an app on this Mac, or bring it to the front.", parts: [.init(name: "name", kind: .text, what: "The app's name")], doing: { "Opening \($0.text("name"))" }) { i in
                let n = i.text("name"); guard let u = await Task.detached(operation: { app(n) }).value else { throw Wrong(said: "No app called \(n) is installed") }
                try await NSWorkspace.shared.openApplication(at: u, configuration: .init()); return "Opened \(u.deletingPathExtension().lastPathComponent)" },
            Skill(id: "quit_app", what: "Quit an app that is open. The app may still ask about unsaved work.", parts: [.init(name: "name", kind: .text, what: "The app's name")], doing: { "Quitting \($0.text("name"))" }, asks: { "Quit \(running($0.text("name"))?.localizedName ?? $0.text("name"))?" }) { i in
                guard let a = running(i.text("name")) else { throw Wrong(said: "That app isn't open") }; a.terminate(); return "Asked \(a.localizedName ?? "it") to quit" },
            Skill(id: "open_website", what: "Open a website in the default browser.", parts: [.init(name: "address", kind: .text, what: "The full https address")], doing: { "Opening \(site($0.text("address"))?.host ?? "a website")" }) { i in
                guard let u = site(i.text("address")) else { throw Wrong(said: "That isn't the address of a website") }; NSWorkspace.shared.open(u); return "Opened \(u.absoluteString)" },
            Skill(id: "search_web", what: "Show a web search in the default browser. You don't see the results.", parts: [.init(name: "words", kind: .text, what: "What to search for")], doing: { "Searching for \($0.text("words"))" }) { i in
                guard let e = i.text("words").addingPercentEncoding(withAllowedCharacters: .alphanumerics), let u = URL(string: "https://duckduckgo.com/?q=" + e) else { throw Wrong(said: "That can't be searched for") }; NSWorkspace.shared.open(u); return "The search is open in the browser" },
            Skill(id: "write_email", what: "Write a complete email and open it as a draft in the default mail app. The person reads it and presses Send.", parts: [.init(name: "to", kind: .text, what: "Email addresses, separated by commas. Leave it out when you don't know the address; never guess one.", must: false), .init(name: "subject", kind: .text, what: "The subject"), .init(name: "body", kind: .text, what: "The whole message, as plain text")], doing: { "Writing “\($0.text("subject"))”" }) { i in
                guard let u = letter(to: i.text("to"), i.text("subject"), i.text("body")), NSWorkspace.shared.open(u) else { throw Wrong(said: "The mail app didn't open") }; return "The draft is open. It has not been sent." },
            Skill(id: "write_here", what: "Type text where the cursor is in the app the person was using, such as a reply in a chat or a paragraph in a document. Use it when they say to write something here.", parts: [.init(name: "text", kind: .text, what: "Exactly what to type")], doing: { _ in "Writing it" }) { i in
                guard AXIsProcessTrusted() else { KeyTap.ask(); throw Wrong(said: "Onset needs Accessibility access to type in other apps") }; Assistant.shared.hide(); try await Task.sleep(nanoseconds: 180_000_000); Clipboard.shared.pasteWords(i.text("text")); return "Typed it" },
            Skill(id: "copy_text", what: "Put text on the clipboard.", parts: [.init(name: "text", kind: .text, what: "The text")], doing: { _ in "Copying" }) { i in NSPasteboard.general.clearContents(); NSPasteboard.general.setString(i.text("text"), forType: .string); return "Copied" },
            Skill(id: "add_note", what: "Save a note in Onset's scratchpad.", parts: [.init(name: "text", kind: .text, what: "The note")], doing: { _ in "Saving a note" }) { i in
                let t = Tools.shared; if t.tools.notes.count == 1, t.tools.notes[0].text.isEmpty { t.tools.notes[0].text = i.text("text") } else { t.tools.notes.append(.init(text: i.text("text"))) }; return "Saved in the scratchpad" },
            Skill(id: "add_event", what: "Add an event to the person's calendar.", parts: [.init(name: "title", kind: .text, what: "The title"), .init(name: "start", kind: .text, what: "Local start time as 2026-01-31T14:30"), .init(name: "minutes", kind: .number, what: "How long it lasts"), .init(name: "place", kind: .text, what: "Where", must: false)], doing: { "Adding “\($0.text("title"))”" }, asks: { i in when(i.text("start")).map { "Add “\(i.text("title"))” on \(say($0))?" } }) { i in
                guard let d = when(i.text("start")) else { throw Wrong(said: "start has to look like 2026-01-31T14:30") }; let m = min(20160, max(1, i.number("minutes")))
                try await CalendarStore.shared.add(i.text("title"), d, d.addingTimeInterval(m * 60), i.text("place")); return "Added on \(say(d))" },
            Skill(id: "read_calendar", what: "Read the person's calendar events for the coming days.", parts: [.init(name: "days", kind: .number, what: "How many days, from 1 to 14")], doing: { _ in "Looking at your calendar" }) { i in
                let l = try await CalendarStore.shared.next(days: Int(min(14, max(1, i.number("days"))))); return l.isEmpty ? "Nothing planned" : l.map { "\($0.title): \($0.allDay ? "all day, " + $0.start.formatted(date: .abbreviated, time: .omitted) : say($0.start) + " to " + say($0.end))\($0.place.isEmpty ? "" : ", at " + $0.place)" }.joined(separator: "\n") },
            Skill(id: "set_timer", what: "Start a countdown in the notch.", parts: [.init(name: "minutes", kind: .number, what: "How many minutes. Parts of a minute are fine.")], doing: { "Setting a timer for \(Countdown.clock($0.number("minutes") * 60))" }) { i in
                let s = i.number("minutes") * 60; guard s >= 1, s <= 86400 else { throw Wrong(said: "A timer runs from one second to one day") }; Countdown.shared.start(s); return "Running" },
            Skill(id: "control_music", what: "Control the music or video that is playing.", parts: [.init(name: "action", kind: .one(["play_or_pause", "next", "previous"]), what: "What to do")], doing: { _ in "Music" }) { i in
                Media.shared.send(i.text("action") == "next" ? .next : i.text("action") == "previous" ? .previous : .toggle); return "Done" },
            Skill(id: "set_volume", what: "Set the sound volume of this Mac.", parts: [.init(name: "percent", kind: .number, what: "From 0 to 100")], doing: { "Volume to \(Int(min(100, max(0, $0.number("percent")))))%" }) { i in
                guard Volume.shared.set(Float(min(100, max(0, i.number("percent"))) / 100)) else { throw Wrong(said: "This speaker has no volume to change") }; return "Set" },
            Skill(id: "dark_mode", what: "Switch the Mac between dark and light appearance.", parts: [.init(name: "on", kind: .yes, what: "True for dark")], doing: { $0.yes("on") ? "Going dark" : "Going light" }) { i in Switches.shared.setDark(i.yes("on")); return "Done" },
            Skill(id: "find_files", what: "Find files on this Mac by name. Returns paths.", parts: [.init(name: "name", kind: .text, what: "Part of the file's name")], doing: { "Looking for \($0.text("name"))" }) { i in
                let n = i.text("name"); guard n.count > 1 else { throw Wrong(said: "Give at least two letters") }
                let l = await Task.detached { String(decoding: onset_run_out("/usr/bin/mdfind", ["-onlyin", NSHomeDirectory(), "-name", n]), as: UTF8.self) }.value.split(separator: "\n").map(String.init).filter { !$0.contains("/Library/") && !$0.contains("/.") && !$0.contains("/node_modules/") }.prefix(12)
                return l.isEmpty ? "Nothing found" : l.joined(separator: "\n") },
            Skill(id: "open_file", what: "Open a document or folder by its full path, as found with find_files.", parts: [.init(name: "path", kind: .text, what: "The full path")], doing: { "Opening \(($0.text("path") as NSString).lastPathComponent)" }) { i in
                let u = URL(fileURLWithPath: (i.text("path") as NSString).expandingTildeInPath).resolvingSymlinksInPath(); guard FileManager.default.fileExists(atPath: u.path) else { throw Wrong(said: "There is no file there") }
                guard safe(u) else { throw Wrong(said: "Onset only opens documents and folders this way, never apps or scripts") }; NSWorkspace.shared.open(u); return "Opened" }]
        let a = acts; if !a.isEmpty { l.append(Skill(id: "onset_action", what: "Run one of Onset's own actions, such as moving the front window or taking a screenshot. " + a.map { "\($0.id): \($0.title)" }.joined(separator: "; "), parts: [.init(name: "action", kind: .one(a.map(\.id)), what: "Which one")], doing: { i in a.first { $0.id == i.text("action") }?.title ?? "Working" }, asks: { i in i.text("action").hasPrefix("quit.") || i.text("action") == "screen.off" ? (a.first { $0.id == i.text("action") }?.title ?? "Do it") + "?" : nil }) { i in
            guard let x = a.first(where: { $0.id == i.text("action") }) else { throw Wrong(said: "There is no such action") }; Assistant.shared.hide(); try await Task.sleep(nanoseconds: 180_000_000); x.run(); return "Done" }) }
        return l
    }
    private static func onset_run_out(_ p: String, _ a: [String]) -> Data { Data(String(decoding: Onset.run(p, a).out, as: UTF8.self).utf8) }
}

extension CalendarStore {
    private static let desk = EKEventStore()
    private func allowed() async throws { if EKEventStore.authorizationStatus(for: .event) != .fullAccess { guard (try? await Self.desk.requestFullAccessToEvents()) == true else { throw Skill.Wrong(said: "Onset isn't allowed to use the calendar. It can be allowed in System Settings, Privacy, Calendars.") } } }
    func add(_ title: String, _ from: Date, _ to: Date, _ place: String) async throws {
        try await allowed(); let e = EKEvent(eventStore: Self.desk); e.title = title; e.startDate = from; e.endDate = to; if !place.isEmpty { e.location = place }
        guard let c = Self.desk.defaultCalendarForNewEvents else { throw Skill.Wrong(said: "There is no calendar to add it to") }; e.calendar = c; try Self.desk.save(e, span: .thisEvent)
    }
    func next(days: Int) async throws -> [Item] {
        try await allowed(); let a = Date(), b = Calendar.current.date(byAdding: .day, value: days, to: a)!
        return Self.desk.events(matching: Self.desk.predicateForEvents(withStart: a, end: b, calendars: nil)).sorted { $0.startDate < $1.startDate }.prefix(40).map { Item(id: $0.eventIdentifier ?? "", title: $0.title ?? "Untitled event", start: $0.startDate, end: $0.endDate, color: .blue, allDay: $0.isAllDay, place: ($0.location ?? "").replacingOccurrences(of: "\n", with: " ")) }
    }
}
