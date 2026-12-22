import AppKit
import SwiftUI

/// `Onset --self-test` checks sensors, cleaning and uninstalling against a throwaway home folder.
enum SelfTest {
    static var failed = 0
    static func check(_ n: String, _ ok: Bool, _ d: String = "") { print(ok ? "PASS" : "FAIL", n, d); if !ok { failed += 1 } }
    static func run() {
        let fm = FileManager.default, r = SMC.shared.read()
        check("sensors read", r.sensors.count > 3, "\(r.sensors.count) sensors, cpu \(r.cpu ?? -1), gpu \(r.gpu ?? -1), fans \(r.fans.map { Int($0.rpm) }), watts \(r.watts ?? -1)")
        check("sensor names unique", Set(r.sensors.map(\.name)).count == r.sensors.count)

        let base = fm.temporaryDirectory.appendingPathComponent("onset-test-\(UUID().uuidString)"), home = base.appendingPathComponent("home"), root = base.appendingPathComponent("root"), bin = base.appendingPathComponent("bin")
        defer { try? fm.removeItem(at: base) }
        func put(_ b: URL, _ p: String, _ size: Int = 20000) { let u = b.appendingPathComponent(p); try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); fm.createFile(atPath: u.path, contents: Data(count: size)) }
        func has(_ b: URL, _ p: String) -> Bool { fm.fileExists(atPath: b.appendingPathComponent(p).path) }
        func app(_ name: String, _ id: String, inside: String? = nil) {
            let c = "Applications/\(name).app/Contents/"; put(root, c + "MacOS/x")
            NSDictionary(dictionary: ["CFBundleIdentifier": id]).write(to: root.appendingPathComponent(c + "Info.plist"), atomically: true)
            if let inside { put(root, c + "PlugIns/E.appex/Contents/x"); NSDictionary(dictionary: ["CFBundleIdentifier": inside]).write(to: root.appendingPathComponent(c + "PlugIns/E.appex/Contents/Info.plist"), atomically: true) }
        }
        try! fm.createDirectory(at: bin, withIntermediateDirectories: true)
        let toBin: (URL) throws -> Void = { try fm.moveItem(at: $0, to: bin.appendingPathComponent(UUID().uuidString)) }

        // Cleaner
        put(home, "Library/Caches/org.sample.Player/a/b.bin"); put(home, "Library/Caches/org.sample.Open/a.bin"); put(home, "Library/Caches/com.apple.bird/keep"); put(home, "Library/Logs/Sample/x.log")
        put(home, "Library/Developer/Xcode/DerivedData/p/o"); put(home, "Documents/precious.txt"); put(home, "Downloads/tool.dmg"); put(home, "Downloads/thesis.pdf")
        try! fm.createSymbolicLink(at: home.appendingPathComponent("Library/Caches/org.sample.Player/link"), withDestinationURL: home.appendingPathComponent("Documents"))
        try! fm.setAttributes([.modificationDate: Date().addingTimeInterval(-40 * 86400)], ofItemAtPath: home.appendingPathComponent("Downloads/tool.dmg").path)
        var e = CleanEngine(home: home, running: ["org.sample.Open"]); e.trash = toBin
        var cats = e.scan(); let names = cats.flatMap(\.items).map { $0.url.lastPathComponent }
        check("finds caches, logs, builds, installer", Set(names).isSuperset(of: ["org.sample.Player", "Sample", "DerivedData", "tool.dmg"]))
        check("ignores Apple caches and documents", !names.contains("com.apple.bird") && !names.contains("thesis.pdf"))
        check("open app is not preselected", cats[0].items.first { $0.url.lastPathComponent == "org.sample.Open" }?.on == false)
        check("installers and builds not preselected", cats.filter { ["installers", "dev"].contains($0.id) }.flatMap(\.items).allSatisfy { !$0.on })
        for i in cats.indices where cats[i].id == "installers" { for j in cats[i].items.indices { cats[i].items[j].on = true } }
        let c = e.clean(cats)
        check("cleans what was chosen", !has(home, "Library/Caches/org.sample.Player") && !has(home, "Library/Logs/Sample") && !has(home, "Downloads/tool.dmg") && c.freed > 0 && c.trashed > 0 && c.failed.isEmpty, "freed \(c.freed), trashed \(c.trashed)")
        check("leaves everything else, including link targets", has(home, "Documents/precious.txt") && has(home, "Library/Caches/com.apple.bird/keep") && has(home, "Library/Caches/org.sample.Open/a.bin") && has(home, "Library/Developer/Xcode/DerivedData/p/o") && has(home, "Downloads/thesis.pdf"))
        let rogue = CleanItem(url: home.appendingPathComponent("Documents/precious.txt"), name: "x", note: nil, root: home, size: 1, on: true)
        check("refuses paths outside its folders", !e.allowed(rogue) && !e.allowed(CleanItem(url: home.appendingPathComponent("Library/Caches"), name: "x", note: nil, root: home, size: 1, on: true)))

        // Uninstaller
        app("Sample", "org.sample.App", inside: "org.sample.App.share"); app("Sample Beta", "org.sample.App.beta"); app("Other", "org.other.Thing")
        let gone = ["Library/Application Support/Sample/d", "Library/Application Support/org.sample.App/d", "Library/Caches/org.sample.App/d", "Library/Preferences/org.sample.App.plist", "Library/Preferences/ByHost/org.sample.App.ABC.plist",
                    "Library/Containers/org.sample.App.share/d", "Library/Saved Application State/org.sample.App.savedState/d", "Library/HTTPStorages/org.sample.App/d", "Library/LaunchAgents/org.sample.App.agent.plist", "Library/WebKit/org.sample.App/d"]
        let keep = ["Library/Preferences/org.sample.App.beta.plist", "Library/Application Support/Sample Beta/d", "Library/Preferences/org.sample.Apple.plist", "Library/Preferences/org.other.Thing.plist", "Library/Application Support/Samples/d", "Library/Application Support/org.sample/d"]
        (gone + keep).forEach { put(home, $0) }
        let sysGone = ["Library/LaunchDaemons/org.sample.App.helper.plist", "Library/PrivilegedHelperTools/org.sample.App.helper", "private/var/db/receipts/org.sample.App.pkg.bom"]
        sysGone.forEach { put(root, $0) }
        var u = UninstallEngine(home: home, root: root, useAdmin: false); u.trash = toBin
        let all = u.apps(), a = all.first { $0.bundleID == "org.sample.App" }!
        check("lists installed apps", all.count == 3)
        let l = u.leftovers(a, all: all), res = u.remove(a, l)
        check("removes the app and every leftover", !has(root, "Applications/Sample.app") && gone.allSatisfy { !has(home, $0) } && sysGone.allSatisfy { !has(root, $0) } && res.failed.isEmpty, "\(res.removed) items; left: \(gone.filter { has(home, $0) } + sysGone.filter { has(root, $0) })")
        check("keeps other apps' files", keep.allSatisfy { has(home, $0) } && has(root, "Applications/Sample Beta.app") && has(root, "Applications/Other.app"), "lost: \(keep.filter { !has(home, $0) })")
        check("admin step refuses unsafe paths", !UninstallEngine.adminPathOK("/System/Library/x") && !UninstallEngine.adminPathOK("/Library/Caches/../../etc/x") && !UninstallEngine.adminPathOK("/Applications/") && UninstallEngine.adminPathOK("/Library/LaunchDaemons/a.plist"))
        check("reads Focus file format", FocusWatcher.activeMode(Data(#"{"data":[{"storeAssertionRecords":[{"assertionDetails":{"assertionDetailsModeIdentifier":"m1"}}]}]}"#.utf8)) == "m1" && FocusWatcher.activeMode(Data(#"{"data":[{}]}"#.utf8)) == nil)
        extras(base)
        print(failed == 0 ? "ALL PASSED" : "\(failed) FAILED")
    }
}

extension SelfTest {
    static func extras(_ base: URL) {
        // Notifications, read from a stand-in for the banner macOS draws
        func text(_ i: String, _ v: String) -> ScreenNode { ScreenNode(ident: i, value: v) }
        func banner(_ app: String, _ t: String, _ b: String, _ id: String) -> ScreenNode { ScreenNode(subrole: "AXNotificationCenterBanner", describe: "\(app), \(t), \(b)", stacking: "bundleIdentifier=\(id),threadIdentifier=x", children: [ScreenNode(children: [text("title", t), text("body", b)])]) }
        let one = ScreenNode(children: [ScreenNode(children: [banner("Messages", "Sam", "See you at 6, ok?", "com.apple.MobileSMS")])]), n = Inbox.parse(one)
        check("reads a banner", n.count == 1 && n[0].app == "Messages" && n[0].title == "Sam" && n[0].body == "See you at 6, ok?" && n[0].bundle == "com.apple.MobileSMS")
        let plain = Inbox.parse(ScreenNode(subrole: "AXNotificationCenterAlert", describe: "Mail, Ann, Hello", children: [text("", "Ann"), text("", "Hello")]))
        check("reads a banner without labels", plain.first?.title == "Ann" && plain.first?.body == "Hello" && plain.first?.app == "Mail")
        let i = Inbox(); let a = i.take(n).count, b = i.take(Inbox.parse(one)).count; _ = i.take([]); let c = i.take(n).count
        check("announces a banner once", a == 1 && b == 0 && c == 1)
        _ = i.take([]); check("ignores a flood of old notifications", i.take((0..<8).map { Note(app: "A", bundle: nil, title: "\($0)", body: "") }).isEmpty)
        check("ignores unrelated screen content", Inbox.parse(ScreenNode(children: [text("title", "x")])).isEmpty)

        // Clipboard, on a private pasteboard
        let pb = NSPasteboard(name: .init("onset-test-\(getpid())")), cb = Clipboard(board: pb); defer { pb.releaseGlobally() }
        func copy(_ s: String, secret: Bool = false) { pb.clearContents(); pb.setString(s, forType: .string); if secret { pb.setString("", forType: .init("org.nspasteboard.ConcealedType")) }; cb.check() }
        copy("one"); copy("two"); copy("hunter2", secret: true); copy("one")
        check("clipboard keeps copies, newest first, without duplicates or passwords", cb.clips.map(\.text) == ["one", "two"])
        (0..<30).forEach { copy("n\($0)") }; check("clipboard keeps 20", cb.clips.count == 20)

        // Shelf and timer
        let f = base.appendingPathComponent("shelf.txt"); FileManager.default.createFile(atPath: f.path, contents: Data())
        let s = Shelf(store: nil); s.add([f, f, URL(string: "https://example.com")!]); check("shelf holds files once and refuses web links", s.files == [f]); s.clear()
        check("clearing the shelf leaves the file", s.files.isEmpty && FileManager.default.fileExists(atPath: f.path))
        let t = Countdown(); t.start(60); t.toggle(); let held = t.left; Snapshots.pump(0.3); check("timer pauses", t.left == held && t.active); t.add(60); check("timer adds a minute", abs(t.left - held - 60) < 0.01); t.toggle(); check("timer resumes", t.paused == nil && t.end != nil)
        t.cancel(); check("timer formats", Countdown.clock(65) == "1:05" && Countdown.clock(3661) == "1:01:01")

        // Updating in place
        let apps = base.appendingPathComponent("apps"), old = apps.appendingPathComponent("Onset.app"), me = Bundle.main.bundleURL
        func install(_ v: String, _ b: String) { try? FileManager.default.removeItem(at: old); try! FileManager.default.createDirectory(at: old.appendingPathComponent("Contents"), withIntermediateDirectories: true)
            NSDictionary(dictionary: ["CFBundleIdentifier": "app.cove.Cove", "CFBundleShortVersionString": v, "CFBundleVersion": b]).write(to: old.appendingPathComponent("Contents/Info.plist"), atomically: true); FileManager.default.createFile(atPath: old.appendingPathComponent("Contents/old").path, contents: Data()) }
        try! FileManager.default.createDirectory(at: apps, withIntermediateDirectories: true)
        let was = apps.appendingPathComponent("Cove.app"); var u = Updater(target: old, legacy: [apps.appendingPathComponent("Onset.app"), was]); u.trash = { try FileManager.default.removeItem(at: $0) }; check("offers a first install", u.plan(for: me) == .install)
        install("99.0", "9999"); check("never downgrades", u.plan(for: me) == .openInstalled)
        install("1.0", "1"); check("offers an update", u.plan(for: me) == .update(from: "1.0"))
        do { try u.apply(from: me); check("update replaces the old app", Updater.info(old)?.build == Updater.info(me)?.build && !FileManager.default.fileExists(atPath: old.appendingPathComponent("Contents/old").path) && Onset.run("/usr/bin/codesign", ["--verify", "--strict", old.path]).code == 0)
        } catch { check("update replaces the old app", false, "\(error)") }
        check("no leftovers after updating", (try? FileManager.default.contentsOfDirectory(atPath: apps.path)) == ["Onset.app"])
        check("an installed copy does not update itself", u.plan(for: old) == .none)
        install("1.0", "1"); try! FileManager.default.moveItem(at: old, to: was)
        check("offers to update from Cove", u.plan(for: me) == .update(from: "1.0"))
        try? u.apply(from: me); check("Onset replaces Cove", (try? FileManager.default.contentsOfDirectory(atPath: apps.path)) == ["Onset.app"] && Updater.info(old)?.build == Updater.info(me)?.build)

        install("1.1", "2"); let onset = apps.appendingPathComponent("Onset.app"); try! FileManager.default.moveItem(at: old, to: onset)
        check("offers to update from Onset", u.plan(for: me) == .update(from: "1.1"))
        check("a Onset updated in place takes the new name", u.renameLegacy(onset) && Updater.info(old)?.build == 2 && !FileManager.default.fileExists(atPath: onset.path))
        try! FileManager.default.copyItem(at: old, to: onset); check("renaming never replaces an installed Onset", !u.renameLegacy(onset)); try? FileManager.default.removeItem(at: onset)

        // Online updates, without the network
        let sha = String(repeating: "a", count: 64)
        func feed(_ url: String, _ digest: String, pre: Bool = false) -> Online.Release? { Online.parse(try! JSONSerialization.data(withJSONObject: ["tag_name": "v1.2", "prerelease": pre, "assets": [["name": "Onset.dmg", "browser_download_url": url, "digest": digest]]])) }
        check("reads a release", feed("https://github.com/x/onset/Onset.dmg", "sha256:" + sha)?.version == "1.2")
        check("refuses releases without a checksum, HTTPS, or final status", feed("https://a.b/T", "") == nil && feed("http://a.b/T", "sha256:" + sha) == nil && feed("https://a.b/T", "sha256:" + sha, pre: true) == nil)
        check("compares versions", Online.newer("1.10", than: "1.9") && !Online.newer("1.1", than: "1.1") && !Online.newer("1.0", than: "1.1"))
        let src = base.appendingPathComponent("src"), dmg = base.appendingPathComponent("t.dmg"); try! FileManager.default.createDirectory(at: src, withIntermediateDirectories: true); try! FileManager.default.copyItem(at: me, to: src.appendingPathComponent("Onset.app"))
        _ = Onset.run("/usr/bin/hdiutil", ["create", "-quiet", "-volname", "OnsetTest", "-srcfolder", src.path, "-format", "UDZO", dmg.path])
        install("1.0", "1"); let good = Onset.run("/usr/bin/shasum", ["-a", "256", dmg.path]); let sum = String(decoding: good.out, as: UTF8.self).prefix(64)
        do { try Online.install(dmg: dmg, sha256: sha, updater: u); check("refuses a changed download", false) } catch { check("refuses a changed download", Updater.info(old)?.build == 1) }
        do { try Online.install(dmg: dmg, sha256: String(sum), updater: u); check("installs a downloaded update", Updater.info(old)?.build == Updater.info(me)?.build) } catch { check("installs a downloaded update", false, "\(error)") }
        do { try Online.install(dmg: dmg, sha256: String(sum), updater: u); check("refuses the same version again", false) } catch { check("refuses the same version again", true) }
    }
}

/// `Onset --snapshots <folder>` draws each view with sample media and live stats, for checking layout.
enum Snapshots {
    static func run(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSApp.setActivationPolicy(.prohibited)
        Stats.shared.watchers = 1
        for _ in 0..<12 { Stats.shared.sample(); pump(0.25) }
        Battery.shared.update()
        let art = NSImage(size: NSSize(width: 200, height: 200), flipped: false) { r in
            NSGradient(colors: [NSColor(red: 0.95, green: 0.5, blue: 0.35, alpha: 1), NSColor(red: 0.25, green: 0.2, blue: 0.5, alpha: 1)])!.draw(in: r, angle: 60)
            NSColor(white: 1, alpha: 0.8).setFill(); NSBezierPath(ovalIn: NSRect(x: 60, y: 80, width: 80, height: 80)).fill(); return true }
        let b64 = NSBitmapImageRep(data: art.tiffRepresentation!)!.representation(using: .png, properties: [:])!.base64EncodedString()
        func song(_ on: Bool) { Media.shared.apply(["title": "First Light", "artist": "Sample Artist", "album": "Sample", "track": "t", "duration": 214.0, "elapsedtime": 71.0, "playbackrate": 1.0, "playing": on, "art": b64]) }
        func notch(_ n: String, real: Bool = false, open: Bool = false, tab: NotchModel.Tab = .now) {
            let m = NotchModel(notch: CGSize(width: 190, height: real ? 32 : 24), real: real); m.open = open; m.tab = tab
            shot(NotchView(model: m, close: {}).background(LinearGradient(colors: [.blue.opacity(0.4), .teal.opacity(0.5)], startPoint: .top, endPoint: .bottom)), CGSize(width: 780, height: open ? 210 : n == "t-message" ? 100 : 60), dir.appendingPathComponent(n + ".png"), dark: true)
        }
        notch("c0-idle"); song(true); notch("c1-music"); notch("c1-music-real", real: true)
        let ts: [(String, Transient)] = [("volume", .level(.volume, 0.62, muted: false)), ("bright", .level(.brightness, 0.8, muted: false)), ("charge", .power(charging: true, percent: 84)), ("low", .lowBattery(9)), ("device", .device(name: "AirPods Pro", symbol: "airpodspro", battery: 72, connected: true)), ("event", .event(title: "Design review", minutes: 8)), ("heat", .heat(97.4)), ("lock", .lock(true)), ("timer", .timerDone(25)), ("mic", .mic(muted: true)), ("charged", .charged(80)), ("update", .update("1.2")), ("message", .message(Note(app: "Messages", bundle: "com.apple.MobileSMS", title: "Sample Friend", body: "Are we still on for lunch tomorrow?")))]
        for (n, t) in ts { Activities.shared.present(t, for: 9); pump(0.5); notch("t-" + n) }
        Activities.shared.present(.lock(false), for: 0.01); pump(0.6)
        notch("o1-now", open: true); notch("o2-activity", open: true, tab: .activity); notch("o3-power", open: true, tab: .power); notch("o4-tools", open: true, tab: .tools); notch("o5-now-real", real: true, open: true)
        notch("o6-shelf", open: true, tab: .shelf); notch("o7-timer", open: true, tab: .timer); notch("o8-inbox", open: true, tab: .inbox)
        Shelf.shared.preview([URL(fileURLWithPath: "/System/Applications/Notes.app"), URL(fileURLWithPath: "/System/Applications/Maps.app")]); notch("o6-shelf-full", real: true, open: true, tab: .shelf)
        Countdown.shared.start(1500); notch("o7-timer-on", open: true, tab: .timer); notch("c2-timer"); Countdown.shared.cancel(); song(false); notch("c0-idle")
        let nav = Nav()
        for p in Page.allCases { nav.page = p; if p == .uninstaller { Uninstaller.shared.load(); pump(0.8) }
            shot(Shell(nav: nav), CGSize(width: 860, height: 580), dir.appendingPathComponent("w-\(p.rawValue).png"), dark: p == .temperature || p == .uninstaller) }
    }
    static func pump(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    static func shot<V: View>(_ v: V, _ s: CGSize, _ u: URL, dark: Bool) {
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -5000, y: -5000), size: s), styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let h = NSHostingView(rootView: v); h.frame = NSRect(origin: .zero, size: s); w.contentView = h; w.layoutIfNeeded(); pump(0.6)
        guard let r = h.bitmapImageRepForCachingDisplay(in: h.bounds) else { return }
        h.cacheDisplay(in: h.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: u); w.close()
    }
}

/// `Onset --live-check` runs the real app for a few seconds and reports what works on this Mac.
enum LiveCheck {
    /// Average CPU use of the closed notch with everything running, first quiet and then with music playing.
    static func idle() -> Never {
        NSApp.setActivationPolicy(.accessory); NotchController.showEverywhere = true; NotchController.pointer = { NSPoint(x: -9999, y: -9999) }
        Stats.shared.start(); Battery.shared.start(); Power.shared.start(); NotchManager.shared.start(); Snapshots.pump(4)
        func use(_ n: String) { var a = rusage(), b = rusage(); getrusage(RUSAGE_SELF, &a); let t = Date(); Snapshots.pump(12); getrusage(RUSAGE_SELF, &b)
            func s(_ r: rusage) -> Double { Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
            let p = (s(b) - s(a)) / Date().timeIntervalSince(t) * 100; SelfTest.check(n, p < 5, String(format: "%.2f%% of one core", p)) }
        use("CPU use, idle")
        Media.shared.apply(["title": "Test", "track": "t", "playing": true, "duration": 100.0]); Snapshots.pump(1); use("CPU use, music showing")
        exit(SelfTest.failed == 0 ? 0 : 1)
    }
    static func run() -> Never {
        func ck(_ n: String, _ ok: Bool, _ d: String = "") { SelfTest.check(n, ok, d) }
        let pump = Snapshots.pump
        func onscreen(_ w: NSWindow) -> Bool {
            let l = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(w.windowNumber)) as? [[String: Any]]
            return l?.first?[kCGWindowIsOnscreen as String] as? Bool ?? false
        }
        NSApp.setActivationPolicy(.accessory)
        NotchController.showEverywhere = true // a full-screen app may be in front
        var at = NSPoint(x: -9999, y: -9999); NotchController.pointer = { at }
        Stats.shared.start(); Battery.shared.start(); Volume.shared.start(); Media.shared.start(); Power.shared.start(); NotchManager.shared.start()
        pump(3)
        let c = NotchManager.shared.controllers[0], f = c.screen.frame
        ck("notch panel on screen", onscreen(c.panel), "\(c.model.notch), shape \(c.model.shape)")
        ck("clicks pass through when the pointer is away", c.panel.ignoresMouseEvents)
        at = NSPoint(x: f.midX, y: f.maxY - 5); c.mouseMoved(); pump(0.8)
        ck("hover opens and accepts clicks", c.model.open && !c.panel.ignoresMouseEvents, "\(c.model.shape)")
        at = NSPoint(x: f.midX, y: f.midY); c.mouseMoved(); pump(1)
        ck("leaving closes it", !c.model.open && c.panel.ignoresMouseEvents)
        ck("media bridge", Media.shared.track != nil, "track found \(Media.shared.track != nil), art \(Media.shared.art != nil)")
        if let v = Volume.shared.level { ck("volume read and set (unchanged)", Volume.shared.set(v), "\(v)") } else { print("SKIP volume: output has no volume control") }
        var x: Float = 0
        ck("brightness read", KeyTap.builtInDisplay.map { onset_display_get($0, &x) } ?? false, "\(x)")
        ck("keyboard light read", onset_kbd_get(&x), "\(x)")
        let was = Switches.micIsMuted(); Switches.shared.setMic(was); ck("microphone switch (unchanged)", Switches.micIsMuted() == was, "muted \(was)")
        let d = onset_dark_get(); onset_dark_set(d); ck("dark mode switch (unchanged)", onset_dark_get() == d, "dark \(d)")
        Battery.shared.loadDetails(); pump(0.1); let b = Battery.shared; ck("battery details", b.present && b.percent > 0, "\(b.percent)%, \(b.status), \(b.watts ?? 0) W, health \(b.health ?? 0), cycles \(b.cycles ?? 0)")
        Activities.shared.present(.message(Note(app: "Test", bundle: nil, title: "Hi", body: "There"))); pump(0.6); ck("message card drops down", c.model.shape.height > c.model.notch.height + 30, "\(c.model.shape)")
        NotchManager.shared.locked(); pump(0.6)
        ck("lock layer accepts the notch", onscreen(c.panel))
        c.setOpen(true); ck("cannot be opened while locked", !c.model.open)
        Activities.shared.present(.device(name: "Private", symbol: "x", battery: nil, connected: true)); pump(0.2)
        ck("device names hidden while locked", Activities.shared.current?.kind != "device")
        Activities.shared.present(.message(Note(app: "P", bundle: nil, title: "P", body: "P"))); pump(0.2); ck("messages hidden while locked", Activities.shared.current?.kind != "message")
        NotchManager.shared.unlocked(); pump(0.6)
        ck("returns after unlock", onscreen(NotchManager.shared.controllers[0].panel) && !Activities.shared.locked)
        print("INFO accessibility \(KeyTap.trusted), helper \(Power.shared.installed), gpuswitch \(Power.shared.gpuMode.map(String.init) ?? "none")")

        // Uninstall a throwaway app through the real folders and the real Trash.
        let fm = FileManager.default, home = fm.homeDirectoryForCurrentUser, id = "app.cove.dummy\(getpid())"
        let app = home.appendingPathComponent("Applications/OnsetDummy\(getpid()).app"), hadApps = fm.fileExists(atPath: home.appendingPathComponent("Applications").path)
        let files = ["Library/Application Support/\(id)/a", "Library/Preferences/\(id).plist", "Library/Caches/\(id)/b"].map { home.appendingPathComponent($0) }
        for u in files + [app.appendingPathComponent("Contents/x")] { try? fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); fm.createFile(atPath: u.path, contents: Data(count: 9000)) }
        NSDictionary(dictionary: ["CFBundleIdentifier": id]).write(to: app.appendingPathComponent("Contents/Info.plist"), atomically: true)
        var e = UninstallEngine(), bin: [URL] = []
        e.trash = { var r: NSURL?; try fm.trashItem(at: $0, resultingItemURL: &r); if let r { bin.append(r as URL) } }
        let me = InstalledApp(url: app, name: app.deletingPathExtension().lastPathComponent, bundleID: id), l = e.leftovers(me, all: [me]), r = e.remove(me, l)
        ck("real uninstall moves everything to the Trash", l.count == 4 && r.removed == 4 && r.failed.isEmpty && bin.count == 4, "found \(l.count), removed \(r.removed)")
        bin.forEach { try? fm.removeItem(at: $0) }
        ck("test files tidied up", bin.allSatisfy { !fm.fileExists(atPath: $0.path) })
        if !hadApps { rmdir(home.appendingPathComponent("Applications").path) }
        Media.shared.stop(); Power.shared.shutdown(); exit(SelfTest.failed == 0 ? 0 : 1)
    }
}
