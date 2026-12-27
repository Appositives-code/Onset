import AppKit

/// `Onset --hands-check` works real apps the way the assistant does, without an AI. `web` needs a browser in front that shows YouTube.
@MainActor enum HandsCheck {
    nonisolated static func run(_ what: String) -> Never { NSApplication.shared.setActivationPolicy(.accessory); Task { @MainActor in do { try await what == "apps" ? apps() : what == "web" ? web() : what == "install" ? install() : calculator() } catch { SelfTest.check("\(what) went through", false, (error as? Skill.Wrong)?.said ?? "\(error)") }; Hands.end(); exit(0) }; NSApp.run(); exit(0) }
    private static func number(_ f: (Hands.Thing) -> Bool) -> Double? { Hands.things.firstIndex(where: f).map { Double($0 + 1) } }
    private static func save(_ n: String) { if let o = ProcessInfo.processInfo.environment["ONSET_OUT"], let d = Hands.picture { try? d.write(to: URL(fileURLWithPath: o).appendingPathComponent(n + ".jpg")) } }
    private static func calculator() async throws {
        Hands.allow(["Calculator"], "I will press some keys."); var s = try await Hands.read(); print("INFO \(Hands.things.count) things in Calculator")
        _ = try await Hands.press("escape"); let sees = CGPreflightScreenCaptureAccess()
        /// Without Screen Recording the place of the window stands in for its picture.
        func look() async throws -> CGRect { if sees { _ = try await Hands.look() } else { let a = try await Hands.front(); Hands.focus(a.processIdentifier); Hands.shown = (a.processIdentifier, Hands.windows().first { $0.pid == a.processIdentifier && $0.layer == 0 }!.frame) }; return Hands.shown!.frame }
        if sees { _ = try await look(); save("calculator"); SelfTest.check("a picture of only that app is made", (Hands.picture?.count ?? 0) > 5000) } else { print("SKIP  the picture itself needs Screen Recording") }
        _ = try await Hands.read(); guard let t = Hands.things.first(where: { ["7", "seven"].contains($0.name.lowercased()) }) else { SelfTest.check("the 7 is found", false, s); return }
        let shown = try await look(); _ = try? await Hands.clickAt((t.frame.midX - shown.minX) / shown.width * 1000, (t.frame.midY - shown.minY) / shown.height * 1000, "", "7"); s = try await Hands.read()
        SelfTest.check("a click at a place in the picture lands there", s.replacingOccurrences(of: "\u{200E}", with: "").contains("text “7”"), String(s.suffix(500)))
        _ = try await Hands.read(); let taken = Hands.things.filter { $0.kind != "text" }.map(\.frame), w = try await look()
        // Somewhere in the title bar without a button.
        let free = stride(from: 100.0, to: 950, by: 25).first { x in let p = Hands.spot(x, 35, in: w)!; return !taken.contains { $0.insetBy(dx: -4, dy: -4).contains(p) } && x > 330 } ?? 500; print("INFO dragging at \(free) \(taken.filter { $0.minY < w.minY + 60 })")
        let a = try await look(); _ = try await Hands.drag((free, 35), (free, 235)); try await Task.sleep(nanoseconds: 500_000_000); let b = try await look()
        SelfTest.check("dragging moves something", abs(b.minX - a.minX) > 3 || abs(b.minY - a.minY) > 3, "\(a) \(b)")
    }
    /// Opens each app and reads it. Nothing in it is clicked or changed.
    private static func apps() async throws {
        for n in ["Finder", "Notes", "System Settings", "Spotify", "Discord", "Obsidian", "WhatsApp"] {
            guard NSWorkspace.shared.runningApplications.contains(where: { $0.localizedName == n && $0.activationPolicy == .regular }) else { print("SKIP  \(n) isn't open"); continue }
            Hands.allow([n], "I will read it."); let t = Date(); do { let s = try await Hands.read(); let k = Hands.things.filter { $0.kind != "text" }.count; SelfTest.check("\(n) can be read", k > 5, "\(Hands.things.count) things, \(k) to press, \(s.count) letters, \(String(format: "%.1f", Date().timeIntervalSince(t))) s") } catch { SelfTest.check("\(n) can be read", false, (error as? Skill.Wrong)?.said ?? "") }; Hands.end() }
    }
    private static func web() async throws {
        Hands.allow([Hands.browser], "I will search YouTube, scroll and play a video at random."); let t0 = Date(); var s = try await Hands.read(); print("INFO read in \(String(format: "%.1f", Date().timeIntervalSince(t0))) s\n" + s.prefix(1500))
        for _ in 0..<4 where s.contains("Before you continue") && number({ $0.kind == "button" && $0.name.lowercased().contains("reject") }) == nil { s = try await Hands.scroll("down") }
        if let n = number({ $0.kind == "button" && $0.name.lowercased().contains("reject") }) { print("INFO turning cookies down"); s = try await Hands.click(n, twice: false); s = try await Hands.wait(3) }
        guard let f = number({ $0.kind == "text field" && $0.name.lowercased().contains("search") && !$0.name.lowercased().contains("address") }) else { SelfTest.check("the search field is found", false); return }
        _ = try await Hands.type(f, "calm ocean waves", replace: true); SelfTest.check("searching asks nothing extra", Hands.askKeys("return") == nil, "\(Hands.things.first { $0.focused }?.name ?? "nothing focused")"); s = try await Hands.press("return"); s = try await Hands.wait(3)
        let before = Set(Hands.things.map(\.name)); s = try await Hands.scroll("down", 3); let new = Set(Hands.things.map(\.name)).subtracting(before); SelfTest.check("scrolling shows other videos", new.count > 3, "\(new.count) new")
        func leads(_ t: Hands.Thing) -> String { var v: CFTypeRef?; AXUIElementCopyAttributeValue(t.e, "AXURL" as CFString, &v); return (v as? URL)?.absoluteString ?? "" }
        let l = Hands.things.indices.filter { Hands.things[$0].kind == "link" && leads(Hands.things[$0]).contains("/watch?") && Hands.things[$0].frame.height > 15 }; print("INFO \(l.count) videos"); guard let i = l.randomElement() else { SelfTest.check("there are videos to choose from", false, String(s.prefix(3000))); return }
        SelfTest.check("playing a video asks nothing extra", Hands.askClick(Double(i + 1)) == nil); print("INFO chose \(Hands.things[i].name)"); s = try await Hands.click(Double(i + 1), twice: false); s = try await Hands.wait(3); SelfTest.check("a video plays", s.contains("youtube.com/watch") || s.contains("youtube.com/shorts"), String(s.prefix(700))); if CGPreflightScreenCaptureAccess() { _ = try await Hands.look(); save("web") }
    }
    private static func install() async throws {
        let e = ProcessInfo.processInfo.environment, to = URL(fileURLWithPath: e["ONSET_TO"]!), good = e["ONSET_GOOD"]!, bad = e["ONSET_BAD"]!
        for g in good.split(separator: ":").map(String.init) { do { print("INFO " + (try Installer.put(g, to: to))); SelfTest.check("a checked app is installed", true) } catch { SelfTest.check("a checked app is installed", false, (error as? Skill.Wrong)?.said ?? "\(error)") }
            do { _ = try Installer.put(g, to: to); SelfTest.check("nothing is overwritten", false) } catch { SelfTest.check("nothing is overwritten", true) }; for a in Installer.apps(in: to) { print("INFO marked as a download: \((try? a.resourceValues(forKeys: [.quarantinePropertiesKey]))?.quarantineProperties != nil)"); try? FileManager.default.trashItem(at: a, resultingItemURL: nil) } }
        do { _ = try Installer.put(bad, to: to); SelfTest.check("an app Apple hasn't checked is refused", false) } catch { SelfTest.check("an app Apple hasn't checked is refused", ((error as? Skill.Wrong)?.said ?? "").contains("trust"), (error as? Skill.Wrong)?.said ?? "") }
    }
}
