import AppKit
import Carbon.HIToolbox
import AVFoundation
import MetalKit
import PDFKit
import SwiftUI
import WebKit

/// `Onset --self-test` checks sensors, cleaning and uninstalling against a throwaway home folder.
enum SelfTest {
    static var failed = 0
    /// Where to keep pictures for a person to look at, if anywhere.
    static var pictures: URL? { ProcessInfo.processInfo.environment["ONSET_PICTURES"].map { URL(fileURLWithPath: $0) } }
    static func check(_ n: String, _ ok: Bool, _ d: String = "") { print(ok ? "PASS" : "FAIL", n, d); if !ok { failed += 1 } }
    /// The optional tools, tested without touching this Mac's settings, clipboard or windows.
    static func tools() {
        let name = "onset-tools-\(UUID().uuidString)", d = UserDefaults(suiteName: name)!; defer { d.removePersistentDomain(forName: name) }
        let t = Tools(d); check("every tool starts off", t.on.isEmpty && t.windows == WindowPrefs()); t.set(.layouts, true); t.windows.gap = 12;
        let u = Tools(d); check("tool settings are saved", u.has(.layouts) && u.windows.gap == 12 && u.shortcuts["snap.left"] != nil)
        check("games are recognized", Playing.game(id: nil, kind: nil, path: "/Users/a/.lunarclient/jre/x/Contents/Home/bin/java") && Playing.game(id: "a.b", kind: "public.app-category.action-games", path: "/Applications/A.app/Contents/MacOS/A") && Playing.game(id: "a", kind: "public.app-category.games", path: "") && !Playing.game(id: "com.apple.Safari", kind: "public.app-category.productivity", path: "/Applications/Safari.app/Contents/MacOS/Safari") && !Playing.game(id: "a", kind: nil, path: "/Applications/Java Helper.app/Contents/MacOS/helper"))
        let full = CGRect(x: 0, y: 0, width: 1792, height: 1120); check("only a window over the menu bar that fills a display counts", Playing.covers(level: 25, full, [full]) && !Playing.covers(level: 0, full, [full]) && !Playing.covers(level: 25, CGRect(x: 0, y: 0, width: 400, height: 30), [full]))
        let v = Tools(UserDefaults(suiteName: name + "b")!); check("settings files are checked", !v.load(Data("{}".utf8)) && !v.load(Data("no".utf8)) && v.on.isEmpty)
        let ws = UserDefaults(suiteName: name + "w")!, kept = FileManager.default.temporaryDirectory.appendingPathComponent(name + "w"); defer { UserDefaults().removePersistentDomain(forName: name + "w"); try? FileManager.default.removeItem(at: kept) }
        ws.set(Data(#"{"notes":[{"text":"buy milk"},{"text":""}]}"#.utf8), forKey: "t.tools"); ws.set(Data(#"{"snippets":[{"name":"Mail","text":"Best, Sam"}]}"#.utf8), forKey: "t.keys")
        check("old notes and snippets are kept as a file, once", Leftovers.keepWords(ws, in: kept) && !Leftovers.keepWords(ws, in: kept) && (try? String(contentsOf: kept.appendingPathComponent("Notes and snippets.txt"), encoding: .utf8)) == "buy milk\n\nMail\nBest, Sam")
        check("every tool is described", Feat.allCases.allSatisfy { !$0.title.isEmpty && !$0.blurb.isEmpty && NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) != nil }, Feat.allCases.filter { NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) == nil }.map { $0.symbol }.joined(separator: " "))
        let keep = Prefs.shared.launch.shortcut, usualBar = Act.all.first { $0.id == "bar.open" }?.usual; check("no tool starts on the launcher's keys", !Act.all.compactMap(\.usual).contains(LaunchPrefs().shortcut!), keep?.text ?? "none")
        let w = Tools(UserDefaults(suiteName: name + "c")!); w.shortcuts["bar.open"] = Tools.launcherKeys.first ?? usualBar; w.set(.commandBar, true); check("a tool on the launcher's keys says so", Tools.launcherKeys.isEmpty || w.clash("bar.open") == "the launcher"); UserDefaults().removePersistentDomain(forName: name + "c")
        check("no two actions share a name", Set(Act.all.map(\.id)).count == Act.all.count); let keys = Act.all.compactMap(\.usual).map(\.text); check("no two actions share usual keys", Set(keys).count == keys.count, Dictionary(grouping: keys, by: { $0 }).filter { $0.value.count > 1 }.keys.joined(separator: " "))
        let caps = ["HIDKeyboardModifierMappingSrc": 0x700000039, "HIDKeyboardModifierMappingDst": 0x70000006D], other = ["HIDKeyboardModifierMappingSrc": 1, "HIDKeyboardModifierMappingDst": 2]; check("an old Caps Lock swap goes and others stay", Leftovers.unmapped([caps, other]) == [other])
        check("loud sound is limited", Channel.soft(0.5) == 0.5 && Channel.soft(3) <= 1 && Channel.soft(-3) >= -1)
        check("emoji are found by name", Emoji.find("rocket").first?.0 == "🚀" && Emoji.find("red heart").contains { $0.0.unicodeScalars.first == "❤" }, "\(Emoji.all.count) emoji")
        let space = CGColorSpace(name: CGColorSpace.sRGB)!, g = CGContext(data: nil, width: 200, height: 120, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        g.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: 200, height: 120)); g.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1)); g.fill(CGRect(x: 0, y: 60, width: 100, height: 60)); let pic = g.makeImage()! // black in the top left quarter
        func at(_ i: CGImage?, _ x: Int, _ y: Int) -> Double { guard let i, let c = NSBitmapImageRep(cgImage: i).colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return -1 }; return Double(c.redComponent) }
        let plain = Painter.finish(pic, [], crop: nil, back: Backdrop(), scale: 1); check("pictures stay the right way up", at(plain, 20, 20) < 0.1 && at(plain, 150, 20) > 0.9 && at(plain, 20, 100) > 0.9, "\(at(plain, 20, 20)) \(at(plain, 150, 20)) \(at(plain, 20, 100))")
        let cut = Painter.finish(pic, [], crop: CGRect(x: 0, y: 0, width: 50, height: 40), back: Backdrop(), scale: 1); check("cropping keeps the chosen part", cut?.width == 50 && cut?.height == 40 && at(cut, 25, 20) < 0.1)
        let box = Painter.finish(pic, [Mark(kind: .line, points: [CGPoint(x: 120, y: 30), CGPoint(x: 180, y: 30)], color: .black, size: 8)], crop: nil, back: Backdrop(), scale: 1); check("marks land where they are drawn", at(box, 150, 30) < 0.1 && at(box, 150, 90) > 0.9)
        var b = Backdrop(); b.on = true; b.pad = 20; check("a background adds its padding", Painter.finish(pic, [], crop: nil, back: b, scale: 1).map { $0.width == 240 && $0.height == 160 } == true)
        let hid = Painter.finish(pic, [Mark(kind: .hide, points: [CGPoint(x: 80, y: 40), CGPoint(x: 120, y: 80)], color: .black, size: 1)], crop: nil, back: Backdrop(), scale: 1); check("hidden details change", at(hid, 98, 58) > 0.05)
        let rows = LongShot.rows(pic); check("rows are read from the top", rows.count == 120 && rows[10].first! < 20 && rows[110].first! > 230)
        let j = LongShot.join([(pic, 0), (pic, 60)], width: 200, height: 180, bottom: 0); check("long pictures join", j?.height == 180 && at(j, 20, 20) < 0.1 && at(j, 20, 170) > 0.9, "\(at(j, 20, 20)) \(at(j, 20, 170))")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(name); try? FileManager.default.createDirectory(at: dir.appendingPathComponent("b.zip.download"), withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: dir) }
        NSDictionary(dictionary: ["DownloadEntryProgressBytesSoFar": 25, "DownloadEntryProgressTotalToLoad": 100]).write(to: dir.appendingPathComponent("b.zip.download/Info.plist"), atomically: true); FileManager.default.createFile(atPath: dir.appendingPathComponent("a.pdf.crdownload").path, contents: Data(count: 9000)); FileManager.default.createFile(atPath: dir.appendingPathComponent("c.txt").path, contents: Data())
        let dl = Downloads.scan(dir); check("downloads are followed", dl.map(\.name) == ["a.pdf", "b.zip"] && dl.last?.share == 0.25 && dl.first?.share == nil, "\(dl.map(\.name))")
        check("new files never replace old ones", FinderHelp.free("c.txt", in: dir).lastPathComponent != "c.txt" && FinderHelp.free("d.txt", in: dir).lastPathComponent == "d.txt")
    }
    /// All of it, or one part, so the parts can run side by side: `core`, `convert`, `living`, `beyond` or `edge`.
    static func run(_ part: String? = nil) {
        KeyTap.quiet = true // a check must never make macOS ask for something
        if let part, ["convert", "living", "edge", "beyond", "mind", "sky", "film", "song", "words"].contains(part) {
            let b = FileManager.default.temporaryDirectory.appendingPathComponent("onset-test-\(UUID().uuidString)"); try! FileManager.default.createDirectory(at: b, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: b) }
            if part == "convert" { converting(b) } else if part == "edge" { edge(b) } else if part == "beyond" { beyond(b) } else if part == "mind" { mind() } else if part == "words" { words() } else if part == "song" { songs() } else if part == "film" { films() } else if part == "sky" { let w = Skyfall.sheet(NSScreen.main!.frame, FallPrefs(kind: .snow, amount: 0.5, wind: 0.15)); w.orderFrontRegardless(); Snapshots.pump(16); w.orderOut(nil) } else { living(b) }
            print(failed == 0 ? "ALL PASSED" : "\(failed) FAILED"); return
        }
        let fm = FileManager.default, r = SMC.shared.read()
        check("sensors read", r.sensors.count > 3, "\(r.sensors.count) sensors, cpu \(r.cpu ?? -1), gpu \(r.gpu ?? -1), fans \(r.fans.map { Int($0.rpm) }), watts \(r.watts ?? -1)")
        let brief = SMC.shared.read(all: false); check("the short reading agrees with the full one", brief.cpu.map { abs($0 - (r.cpu ?? 0)) < 12 } == (r.cpu != nil ? true : nil) && (brief.gpu == nil) == (r.gpu == nil) && brief.fans.count == r.fans.count, "\(brief.cpu ?? -1) and \(r.cpu ?? -1), \(brief.sensors.count) sensors")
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
        check("cleans what was chosen", !has(home, "Library/Caches/org.sample.Player") && !has(home, "Library/Logs/Sample") && !has(home, "Downloads/tool.dmg") && c.trashed > 0 && c.failed.isEmpty && ((try? fm.contentsOfDirectory(atPath: bin.path)) ?? []).count >= 3, "freed \(c.freed), trashed \(c.trashed)")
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
        extras(base); looks(); layouts(base); if part == nil { converting(base); living(base); edge(base); beyond(base) }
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
        // Which of macOS's own banners go away.
        func box(_ l: [ScreenNode]) -> ScreenNode { ScreenNode(children: [ScreenNode(children: [ScreenNode(children: l)])]) }
        let sam = banner("Messages", "Sam", "Hi", "com.apple.MobileSMS"), ann = banner("Mail", "Ann", "Hello", "com.apple.mail"), ask = ScreenNode(subrole: "AXNotificationCenterAlert", describe: "Mail, Ann, Hello", children: [text("title", "Ann")]), edit = ScreenNode(ident: "widget-editor-button")
        check("a banner the notch shows is taken off the screen", Banners.hides(box([sam]), muted: []) && Banners.hides(box([sam, ann, ScreenNode(ident: "widgets-overlay-view")]), muted: []))
        check("alerts with buttons stay where they are", !Banners.hides(box([ask]), muted: []) && !Banners.hides(box([sam, ask]), muted: []))
        let due = ScreenNode(subrole: "AXNotificationCenterAlert", describe: "Mail, Ann, Hello", stacking: "bundleIdentifier=com.apple.mail,threadIdentifier=x", children: [text("title", "Ann")]), call = ScreenNode(subrole: "AXNotificationCenterAlert", describe: "FaceTime, Ann", stacking: "bundleIdentifier=com.apple.FaceTime,threadIdentifier=x", children: [text("title", "Ann")])
        check("alerts go to the notch when you ask for it, and calls never do", Banners.hides(box([due]), muted: [], alerts: true) && Banners.hides(box([due, sam]), muted: [], alerts: true) && !Banners.hides(box([due]), muted: []) && !Banners.hides(box([call]), muted: [], alerts: true) && !Banners.hides(box([due, call]), muted: [], alerts: true))
        check("apps you muted keep their banners", !Banners.hides(box([sam, ann]), muted: ["Mail"]) && !Banners.hides(box([banner("Onset", "Time's up", "x", "app.cove.Cove")]), muted: []))
        check("Notification Center itself is never moved", !Banners.hides(box([ScreenNode(subrole: "AXNotificationListItems", children: [sam, ann]), edit]), muted: []) && !Banners.hides(box([sam, edit]), muted: []) && !Banners.hides(box([]), muted: []))
        check("hiding the Mac's banners is on, and has a switch", Prefs.shared.flags["hideBanners"] != nil && Prefs.usual["hideBanners"] == true)
        let sees = Herald.shared.seen, long = Note(app: "Messages", bundle: nil, title: "Sam", body: "See you at the station at six, and bring the tickets"); defer { Herald.shared.seen = sees; Herald.shared.pose(nil) }
        Herald.shared.seen = { false }; Herald.shared.show(.message(long), for: 5); let none = Herald.shared.card == nil; Herald.shared.seen = { true }; Herald.shared.show(.message(long), for: 5); let some = Herald.shared.card != nil; Herald.shared.show(.lowBattery(9), for: 5)
        check("a card shows only where a notch can be seen", none && some); check("only messages and devices get a card", Herald.shared.card?.kind == "message" && HeraldCard.tall(.message(long)) > HeraldCard.tall(.message(Note(app: "a", bundle: nil, title: "b", body: "c"))))
        Herald.shared.away(); let had = Herald.shared.takes; Herald.shared.seen = { false }; Herald.shared.takes = { true }; Herald.shared.show(.message(long), for: 5); let quiet = Herald.shared.card == nil; Herald.shared.seen = { true }; Herald.shared.closed(); Snapshots.pump(0.7)
        check("a message that comes while the notch is open waits until it closes", quiet && Herald.shared.card?.kind == "message"); Herald.shared.takes = had
        Herald.shared.away(); check("a card goes away when it is swiped", Herald.shared.card == nil)
        check("ignores unrelated screen content", Inbox.parse(ScreenNode(children: [text("title", "x")])).isEmpty)

        // Clipboard, on a private pasteboard
        let pb = NSPasteboard(name: .init("onset-test-\(getpid())")), cb = Clipboard(board: pb, limit: 20); defer { pb.releaseGlobally() }
        func copy(_ s: String, secret: Bool = false) { pb.clearContents(); pb.setString(s, forType: .string); if secret { pb.setString("", forType: .init("org.nspasteboard.ConcealedType")) }; cb.check() }
        copy("one"); copy("two"); copy("hunter2", secret: true); copy("one")
        check("clipboard keeps copies, newest first, without duplicates or passwords", cb.clips.map(\.text) == ["one", "two"])
        (0..<30).forEach { copy("n\($0)") }; check("clipboard keeps 20", cb.clips.count == 20)

        // Shelf and timer
        let f = base.appendingPathComponent("shelf.txt"); FileManager.default.createFile(atPath: f.path, contents: Data())
        let s = Shelf(store: nil); s.add([f, f, URL(string: "https://example.com")!]); check("shelf holds files once and refuses web links", s.files == [f]); s.clear()
        check("clearing the shelf leaves the file", s.files.isEmpty && FileManager.default.fileExists(atPath: f.path))
        LogicTests.run { check($0, $1, $2) }
        tools()
        let t = Countdown(); t.start(60); t.toggle(); let held = t.left; Snapshots.pump(0.3); check("timer pauses", t.left == held && t.active); t.add(60); check("timer adds a minute", abs(t.left - held - 60) < 0.01); t.toggle(); check("timer resumes", t.paused == nil && t.end != nil)
        t.start(0.2); Thread.sleep(forTimeInterval: 0.3); let late = t.active; t.catchUp(); check("a timer that ran out during sleep ends on waking", late && !t.active); Activities.shared.dismiss()
        t.cancel(); check("timer formats", Countdown.clock(65) == "1:05" && Countdown.clock(3661) == "1:01:01")

        // Updating in place
        let apps = base.appendingPathComponent("apps"), old = apps.appendingPathComponent("Onset.app"); var me = Bundle.main.bundleURL
        // A copy with its own settings has another identifier, so these checks use a twin with the real one.
        if Bundle.main.bundleIdentifier != "app.cove.Cove" {
            let twin = base.appendingPathComponent("twin/Onset.app"), info = twin.appendingPathComponent("Contents/Info.plist")
            try! FileManager.default.createDirectory(at: twin.deletingLastPathComponent(), withIntermediateDirectories: true); try! FileManager.default.copyItem(at: me, to: twin)
            let d = NSMutableDictionary(contentsOf: info)!; d["CFBundleIdentifier"] = "app.cove.Cove"; d.write(to: info, atomically: true); Onset.run("/usr/bin/codesign", ["-f", "-s", "-", twin.path]); me = twin
        }
        func install(_ v: String, _ b: String) { try? FileManager.default.removeItem(at: old); try! FileManager.default.createDirectory(at: old.appendingPathComponent("Contents"), withIntermediateDirectories: true)
            NSDictionary(dictionary: ["CFBundleIdentifier": "app.cove.Cove", "CFBundleShortVersionString": v, "CFBundleVersion": b]).write(to: old.appendingPathComponent("Contents/Info.plist"), atomically: true); FileManager.default.createFile(atPath: old.appendingPathComponent("Contents/old").path, contents: Data()) }
        try! FileManager.default.createDirectory(at: apps, withIntermediateDirectories: true)
        let was = apps.appendingPathComponent("Cove.app"); var u = Updater(target: old); u.trash = { try FileManager.default.removeItem(at: $0) }; check("offers a first install", u.plan(for: me) == .install)
        install("99.0", "9999"); check("never downgrades", u.plan(for: me) == .openInstalled)
        install("1.0", "1"); check("offers an update", u.plan(for: me) == .update(from: "1.0"))
        do { try u.apply(from: me); check("update replaces the old app", Updater.info(old)?.build == Updater.info(me)?.build && !FileManager.default.fileExists(atPath: old.appendingPathComponent("Contents/old").path) && Onset.run("/usr/bin/codesign", ["--verify", "--strict", old.path]).code == 0)
        } catch { check("update replaces the old app", false, "\(error)") }
        check("no leftovers after updating", (try? FileManager.default.contentsOfDirectory(atPath: apps.path)) == ["Onset.app"])
        check("an installed copy does not update itself", u.plan(for: old) == .none)
        install("1.0", "1"); try! FileManager.default.moveItem(at: old, to: was)
        check("offers to update from the first name", u.plan(for: me) == .update(from: "1.0"))
        try? u.apply(from: me); check("Onset replaces the first name", (try? FileManager.default.contentsOfDirectory(atPath: apps.path)) == ["Onset.app"] && Updater.info(old)?.build == Updater.info(me)?.build)

        install("1.1", "2"); let older = apps.appendingPathComponent("Older.app"); try! FileManager.default.moveItem(at: old, to: older)
        check("offers to update from an older name", u.plan(for: me) == .update(from: "1.1"))
        check("an older copy updated in place takes the new name", u.renameLegacy(older) && Updater.info(old)?.build == 2 && !FileManager.default.fileExists(atPath: older.path))
        try! FileManager.default.copyItem(at: old, to: older); check("renaming never replaces an installed Onset", !u.renameLegacy(older)); try? FileManager.default.removeItem(at: older)

        // Online updates, without the network
        let sha = String(repeating: "a", count: 64)
        func feed(_ url: String, _ digest: String, pre: Bool = false) -> Online.Release? { Online.parse(try! JSONSerialization.data(withJSONObject: ["tag_name": "v1.2", "prerelease": pre, "assets": [["name": "Onset.dmg", "browser_download_url": url, "digest": digest]]])) }
        check("reads a release", feed("https://github.com/x/onset/Onset.dmg", "sha256:" + sha)?.version == "1.2")
        func three(_ c: Chip, _ names: [String]) -> String? { Online.parse(try! JSONSerialization.data(withJSONObject: ["tag_name": "v1.2", "prerelease": false, "assets": names.map { ["name": $0, "browser_download_url": "https://github.com/x/" + $0, "digest": "sha256:" + sha] }]), chip: c).map { "\($0.url)" } }
        let every = ["Onset.dmg", "Onset-Apple-silicon.dmg", "Onset-Intel.dmg", "Onset-Windows-x64.exe"]
        check("each Mac gets the update made for its chip", three(.apple, every)?.hasSuffix("/Onset-Apple-silicon.dmg") == true && three(.intel, every)?.hasSuffix("/Onset-Intel.dmg") == true)
        check("without one for the chip, the one for both is taken", three(.apple, ["Onset.dmg", "Onset-Intel.dmg"])?.hasSuffix("/Onset.dmg") == true && three(.intel, ["Onset.dmg", "Onset-Apple-silicon.dmg"])?.hasSuffix("/Onset.dmg") == true && three(.apple, ["Onset-Intel.dmg"]) == nil)
        check("knows this Mac's chip", Chip.here.runs(Bundle.main.bundleURL))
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

extension SelfTest {
    static func ears() {
        // One turn is drawn beforehand, so greeting headphones works nothing out in 3D.
        for k in EarKind.allCases {
            let t = Date(), i = EarSpin.read(k), took = Date().timeIntervalSince(t), z = i.map { CGSize(width: $0.width / EarSpin.across, height: $0.height / EarSpin.down) } ?? .zero
            check("the pictures of the \(k.title) are there, and square", z.width == z.height && z.width >= 120, "\(z)")
            check("the \(k.title) are read in time", took < 0.6, "\(Int(took * 1000)) ms")
            func seen(_ n: Int) -> Int { guard let i, let c = i.cropping(to: CGRect(x: CGFloat(n % EarSpin.across) * z.width, y: CGFloat(n / EarSpin.across) * z.height, width: z.width, height: z.height)) else { return 0 }; let b = NSBitmapImageRep(cgImage: c); return stride(from: 0, to: b.pixelsHigh, by: 4).reduce(0) { m, y in m + stride(from: 0, to: b.pixelsWide, by: 4).filter { (b.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.5 }.count } }
            let l = (0..<EarSpin.across * EarSpin.down).filter { $0 % 7 == 0 }.map(seen), all = Int(z.width * z.height) / 16
            check("every picture of the \(k.title) is drawn, and fits", l.allSatisfy { $0 > all / 16 && $0 < all * 3 / 4 } && Set(l).count > 4, "\(l)")
        }
        check("the first picture is at the top left and the last at the bottom right", abs(EarSpin.part(0).minX) < 1e-9 && abs(EarSpin.part(0).maxY - 1) < 1e-9 && abs(EarSpin.part(89).maxX - 1) < 1e-9 && abs(EarSpin.part(89).minY) < 1e-9)
        check("AirPods are known by name and by number", EarKind.bluetooth(name: "Sam's AirPods Pro", major: 4, minor: 6) == .airPods && EarKind.bluetooth(name: "Blue", vendor: 0x4C, product: 0x2014, major: 4, minor: 6) == .airPods)
        check("everything else worn on the head is headphones", EarKind.bluetooth(name: "AirPods Max", major: 4, minor: 6) == .headphones && EarKind.bluetooth(name: "WH-1000XM5", major: 4, minor: 1) == .headphones && EarKind.bluetooth(name: "x", major: 4, minor: 6) == .headphones)
        check("speakers and mice aren't headphones", EarKind.bluetooth(name: "Kitchen speaker", major: 4, minor: 6) == nil && EarKind.bluetooth(name: "Boom", major: 4, minor: 5) == nil && EarKind.bluetooth(name: "Magic Mouse", major: 5, minor: 2) == nil)
        check("wired sets are recognized", EarKind.wired(name: "EarPods", jack: false) == .headphones && EarKind.wired(name: "x", jack: true) == .headphones && EarKind.wired(name: "Studio Display", jack: false) == nil)
        let p = EarPower(["device_batteryLevelLeft": "84%", "device_batteryLevelRight": "7 %", "device_batteryLevelCase": "60%"]); check("each side's battery is read", p.left == 84 && p.right == 7 && p.box == 60 && p.lowest == 7 && EarPower().lowest == nil)
        let raw: [[String: Any]] = [["Mouse": ["device_address": "A", "device_batteryLevelMain": "18%"]], ["Buds": ["device_address": "B", "device_minorType": "Headphones", "device_batteryLevelLeft": "70%", "device_batteryLevelRight": "64%"]], ["Phone": ["device_address": "C"]]]
        let gs = Gadget.read(raw) { _ in "x" }; check("connected devices show their battery, headphones first", gs.map(\.name) == ["Buds", "Mouse"] && gs.map(\.percent) == [64, 18], "\(gs.map(\.percent))")
        func at(_ v: Int) -> [Gadget] { Gadget.read([["Mouse": ["device_address": "A", "device_batteryLevelMain": "\(v)%"]]]) { _ in "x" } }
        check("copied pictures share a limit", Budget.keep([30, 0, 20, 5, 0], most: 40) == [true, true, false, false, true] && Budget.keep([90, 10], most: 40) == [true, false] && Budget.keep([], most: 1) == [])
        var w = LowWatch(); check("low devices warn once at 20 and once at 10", [50, 20, 19, 10, 9, 60, 15].map { w.check(at($0)).count } == [0, 1, 0, 1, 0, 0, 1])
    }
    /// The island's own sizes, and that nothing inside asks for more.
    static func island() {
        let had = Prefs.shared.look; Prefs.shared.look = NotchLook(); defer { Prefs.shared.look = had }
        check("floating, the island is 99 by 25, 3 below the edge", Island.restSize == CGSize(width: 99, height: 25) && NotchModel(notch: Island.restSize, real: false).top == 3)
        check("standing in for the notch, it touches the edge", NotchModel(notch: CGSize(width: 193, height: 26), real: false, hangs: true).top == 0 && !NotchLook().floats)
        // Three Macs and a projector that doesn't know its size.
        let pro16 = Island.notch(points: CGSize(width: 1792, height: 1120), millimeters: CGSize(width: 344, height: 215), bar: 30), air13 = Island.notch(points: CGSize(width: 1440, height: 900), millimeters: CGSize(width: 286, height: 179), bar: 24), desk = Island.notch(points: CGSize(width: 2560, height: 1440), millimeters: CGSize(width: 597, height: 336), bar: 25), beam = Island.notch(points: CGSize(width: 1920, height: 1080), millimeters: .zero, bar: 25)
        check("the notch is life-size on every display and shorter than the menu bar", abs(pro16.width - 193) <= 1 && pro16.height <= 26 && abs(air13.width - 186) <= 1 && air13.height <= 21 && desk.width > 150 && desk.width < 165 && desk.height < 25 && beam.width == 185 && beam.height < 25, "\(pro16) \(air13) \(desk) \(beam)")
        check("the cover colors nothing unless it is switched on", !NotchLook().coverGlow && !Saved.merge(Data(#"{"artGlow":true}"#.utf8), NotchLook()).coverGlow)
        check("open it is 345 wide", Island.openWidth == 345)
        check("the player and the shelf fit, and are equally tall", Island.page(.now) <= Island.full && Island.page(.shelf) == 114)
        let m = NotchModel(notch: Island.restSize, real: false), tall = NotchModel.Tab.inside.map { m.height(Island.page($0)) }
        check("the open notch is short: 142 high, and 236 at most with the words", tall.allSatisfy { $0 >= 142 && $0 <= 236 }, "\(tall.map { Int($0) })")
        let steps: [Tour.Step] = [.hello, .look, .features, .permit(.sound), .swipe, .ready]
        check("so does every step of the first launch", steps.allSatisfy { m.height($0.height, bar: false) <= 311 && $0.height + Island.pad * 2 <= 311 }, "\(steps.map { Int(m.height($0.height, bar: false)) })")
        for h in HUDStyle.allCases { Prefs.shared.look.hud = h; for (n, a) in Snapshots.alerts { let w = a.brief(Prefs.shared.look, real: false).floating; check("the \(n) alert fits, \(h.rawValue)", w <= 351, "\(Int(w))") } }
        Prefs.shared.look.scale = 1.2; check("the size slider makes all of it larger", Island.restSize.width > 99 && Island.openWidth > 351)
        let s = IslandShape(round: 12.5).path(in: CGRect(x: 0, y: 0, width: 99, height: 25)); check("the ends are fully round", !s.contains(CGPoint(x: 1, y: 1)) && s.contains(CGPoint(x: 1, y: 12.5)) && s.boundingRect.width == 99)
    }
    static func looks() {
        ears()
        // Saved settings survive new versions and damaged values
        let half = Data(#"{"hangs":true,"artGlow":true,"haptics":false,"scale":"broken","pill":true,"unknown":1}"#.utf8), l = Saved.merge(half, NotchLook())
        check("old settings keep what they had and gain new defaults", l.haptics == false && l.scale == 1 && l.hud == .sides && !l.floats && !l.coverGlow)
        check("damaged settings fall back to the defaults", Saved.merge(Data("nope".utf8), NotchLook()) == NotchLook())
        var w = NotchLook(); w.skin = Skin(.gradient, RGB(hex: 0x123456), RGB(hex: 0xffffff), angle: 40); w.tabOrder = ["convert"]
        if !Effects.plain, #available(macOS 26.0, *) { check("the clear glass and its light meter are there", Lens.ready && LightMeter.ready) }
        check("words on glass turn dark over something bright, and don't flicker", NotchModel.bright(0.9, was: false) && !NotchModel.bright(0.57, was: false) && NotchModel.bright(0.57, was: true) && !NotchModel.bright(0.2, was: true))
        do {
            // White words over a white page, seen through the frost, the veil and the shade.
            func alpha(_ g: Gradient, _ at: Double) -> Double { g.stops.min { abs($0.location - at) < abs($1.location - at) }.map { Double(NSColor($0.color).alphaComponent) } ?? 0 }
            func light(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            func tone(_ g: Gradient, _ at: Double) -> Double { g.stops.min { abs($0.location - at) < abs($1.location - at) }.map { RGB($0.color).luminance } ?? 0 }
            let over = NotchLook().melt(bright: 1), worst = [(0.42, 0.55), (0.64, 0.55), (0.84, 1), (1, 1)].map { (at: Double, ink: Double) -> Double in let b = 0.97 * (1 - alpha(over, at)) + tone(over, at) * alpha(over, at), t = b + ink * (1 - b); return (light(t) + 0.05) / (light(b) + 0.05) }.min() ?? 0
            check("quiet words on the glass stay readable over a white page", worst > 4, String(format: "%.1f to 1", worst))
        }
        check("a look survives saving", (try? JSONDecoder().decode(NotchLook.self, from: JSONEncoder().encode(w))) == w)
        w.skin = Skin.moonlight; check("moonlight survives saving", (try? JSONDecoder().decode(NotchLook.self, from: JSONEncoder().encode(w)))?.skin == Skin.moonlight && Set(Skin.presets.map(\.0)).count == Skin.presets.count)
        island()
        check("white text stays readable on pale colors", Skin(.solid, .white).scrim > 0.6 && Skin(.solid).scrim == 0 && Skin(.gradient, .black, .white).scrim > 0.6)
        do { let p = Prefs.shared, had = p.showMedia, m = NotchModel(notch: Island.restSize, real: false); defer { p.showMedia = had }
            p.showMedia = true; let both = NotchModel.Tab.shown; m.pick(.now); let one = m.front; m.pick(.shelf); let two = m.front; m.pick(.now); p.showMedia = false
            check("the player and the shelf have a tab each, and without music only the shelf is left", both == [.now, .shelf] && one == .now && two == .shelf && NotchModel.Tab.shown == [.shelf] && m.front == .shelf) }
        let f = NSRect(x: 0, y: 0, width: 1440, height: 900)
        check("finds the menu bar", Backdrops.barFrame(f, visible: NSRect(x: 0, y: 60, width: 1440, height: 816), safeTop: 0, extra: 4) == NSRect(x: 0, y: 872, width: 1440, height: 28) && Backdrops.barFrame(f, visible: f, safeTop: 0, extra: 0) == nil)

        // Calendar
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; c.firstWeekday = 2
        let d = c.date(from: DateComponents(year: 2027, month: 2, day: 14))!, m = Month.days(d, c)
        check("month grid starts on the right day", m.count == 42 && c.component(.day, from: m[0]) == 1 && c.component(.month, from: m[0]) == 2 && c.component(.month, from: m[28]) == 3)
        let feb = { (n: Int, h: Int) in c.date(from: DateComponents(year: 2027, month: 2, day: n, hour: h))! }
        check("long events mark every day", Month.covered(feb(3, 9), feb(5, 0), feb(1, 0), feb(28, 0), c) == [feb(3, 0), feb(4, 0)] && Month.covered(feb(3, 9), feb(3, 9), feb(1, 0), feb(28, 0), c) == [feb(3, 0)] && Month.covered(feb(1, 0).addingTimeInterval(-90000), feb(2, 5), feb(1, 0), feb(28, 0), c) == [feb(1, 0), feb(2, 0)])
        check("finds meeting links", Meeting.link(["Room 4", "Join https://us02web.zoom.us/j/123?pwd=x now"])?.host == "us02web.zoom.us" && Meeting.link(["https://example.com", "https://notzoom.us/j/1", nil]) == nil && Meeting.link(["http://zoom.us/j/1"]) == nil)

        // Waveform
        var b = Bands(); let low = (0..<4800).map { Float(sin(Double($0) * 2 * .pi * 60 / 48000)) }; for _ in 0..<20 { b.feed(low, low.count, stride: 1) }
        let bass = b.levels; b = Bands(); let hi = (0..<4800).map { Float(sin(Double($0) * 2 * .pi * 9000 / 48000)) }; for _ in 0..<20 { b.feed(hi, hi.count, stride: 1) }
        check("waveform follows bass and treble", bass[0] > 0.8 && bass[4] < 0.3 && b.levels[4] > 0.8 && b.levels[0] < 0.2, "\(bass) \(b.levels)")

        // Wheel
        let s = { (x: Double, y: Double) in Wheel.slice(CGPoint(x: x, y: y), count: 4) }
        check("wheel reads the pointer", s(0, 100) == 0 && s(100, 0) == 1 && s(0, -100) == 2 && s(-100, 0) == 3 && s(0, 10) == nil && s(0, 400) == nil && Wheel.slice(.zero, count: 0) == nil)
        check("wheel stays while the pointer is near it", !Wheel.left(CGPoint(x: 0, y: 55)) && !Wheel.left(CGPoint(x: 180, y: 0)) && !Wheel.left(CGPoint(x: 170, y: 170)) && Wheel.left(CGPoint(x: 300, y: 0)))
        for n in [1, 2, 8, 12, 13, 20, 30] {
            let g = AppRing(n), pts = (0..<n).map(g.point), near = (0..<n).flatMap { i in (0..<i).map { j in hypot(pts[i].x - pts[j].x, pts[i].y - pts[j].y) } }.min() ?? 99
            check("app wheel of \(n) finds each app and keeps them apart", g.total == n && (0..<n).allSatisfy { g.hit(pts[$0]) == $0 } && near >= 60 && g.hit(.zero) == nil && g.hit(CGPoint(x: g.edge + 40, y: 0)) == nil, "closest \(near), size \(g.size)")
        }
        do {
            // A pretend Mac: work heats it, fans cool it, and macOS alone lets it run hotter.
            func run(_ work: Double, _ r: KeepRange, from: Double = 60, ticks: Int = 400) -> (temps: [Double], moves: [FanKeeper.Move], away: Bool) {
                var k = FanKeeper(), t = from, ts: [Double] = [], ms: [FanKeeper.Move] = []
                for i in 0..<ticks { let m = k.step(t + (i % 7 == 0 ? 3 : 0), r); let f: Double; if case .fan(let p) = m { f = Double(p) / 100 } else { f = 0.5 }; t += (30 + work * (1.3 - 0.5 * f) - t) * 0.08; ts.append(t); ms.append(m) }
                return (ts, ms, k.away)
            }
            let r = KeepRange(on: true, low: 80, high: 85), mid = run(52, r).temps.suffix(100)
            check("fans keep the CPU inside the range", mid.allSatisfy { $0 > 78 && $0 < 85.5 }, "\(mid.min()!) to \(mid.max()!)")
            let easy = run(20, r); check("fans stay slow when the Mac is cool", easy.moves.last == .fan(0) && !easy.away)
            let hard = run(80, r); check("macOS takes the fans when it stays too hot", hard.away && hard.moves.last == .auto && hard.moves.contains(.fan(100)), "\(hard.temps.last!)")
            var k = FanKeeper(); _ = k.step(82, r); check("one short spike does not hand the fans over", k.step(91, r) != .auto && k.step(82, r) != .auto); check("no reading hands the fans over", k.step(nil, r) == .auto && k.away)
            for _ in 0..<30 { _ = k.step(70, r) }; check("the range starts again once it cools down", !k.away && k.step(70, r) == .fan(0))
            var h = FanKeeper(); check("hot graphics speed up the fans, and very hot ones go to macOS", h.step(60, gpu: 91, r) == .fan(50) && h.step(60, gpu: 80, r) == .fan(0) && [98, 98, 98].map { h.step(60, gpu: $0, r) }.last == .auto && (0..<9).map { _ in h.step(60, gpu: 95, r) }.last == .auto && h.step(60, gpu: 85, r) == .fan(0))
            let all = ["TC0F": 48.0, "TCXC": 57, "TCMX": 60, "TGDD": 35, "TG0P": 52, "TCGC": 57], intel = ["TCXC": 57.0, "TCGC": 61, "TG0P": 50]
            check("temperatures are the ones powermetrics prints", SMC.processor { all[$0] } == 48 && SMC.graphics { all[$0] } == 35); check("other Macs still get a temperature", SMC.processor { intel[$0] } == 57 && SMC.graphics { intel[$0] } == 61 && SMC.graphics { ["TG0P": 50.0][$0] } == 50)
            let m1 = [("pACC MTR Temp Sensor2", 61.0), ("eACC MTR Temp Sensor0", 48), ("GPU MTR Temp Sensor1", 44), ("PMU tdie1", 40), ("PMU tcal", 51.85), ("gas gauge battery", 30), ("pACC MTR Temp Sensor3", -9200)], later = [("PMU tdie1", 47.0), ("PMU2 tdie3", 52), ("PMU tcal", 51.85), ("NAND CH0 temp", 35)]
            let one = SMC.listed(m1), two = SMC.listed(later); check("macOS's own list gives M chips a temperature", one.filter { $0.group == .cpu }.map(\.value) == [61, 48] && one.filter { $0.group == .gpu }.map(\.value) == [44] && two.map(\.value) == [47, 52] && two.allSatisfy { $0.group == .cpu } && SMC.listed([]).isEmpty && Set(one.map(\.id)).count == 3)
            let mine = Sensor(id: "Tp01", name: "CPU sensor Tp01", group: .cpu, value: 55), draw = Sensor(id: "Tg05", name: "GPU sensor Tg05", group: .gpu, value: 41); var asked = 0
            check("that list only fills what the SMC left out", SMC.filled([mine, draw]) { asked += 1; return m1 } == [mine, draw] && asked == 0 && SMC.filled([mine]) { m1 }.map(\.value) == [55, 44] && SMC.filled([]) { m1 }.map(\.value) == [61, 48, 44] && SMC.filled([mine]) { [] } == [mine])
            check("M chip sensors go to the right part", ["Tp09", "Te05", "Tf04", "Tf4A"].allSatisfy { SMC.apple($0) == .cpu } && ["Tg0f", "Tf14", "Tf2A"].allSatisfy { SMC.apple($0) == .gpu } && SMC.apple("Tm02") == .memory && SMC.apple("TB0T") == nil && SMC.warm([40, 41, 42, 43, 60, 61, 62, 99]) == 62)
            var seen = 0; onset_warmth { _, _ in seen += 1 }; onset_warmth { _, _ in seen += 1 }; check("asking macOS's list is safe on every Mac", seen >= 0, "\(seen) answers")
            var g = KeepRange(); g.setHigh(200); let top = g; g.setLow(200); let push = g; g.setHigh(0); check("the range stays safe", top.high == 90 && push.low == 87 && push.high == 90 && g.high == 53 && g.low == 50, "\(top) \(push) \(g)")
        }
        do {
            let old = Shortcut(code: 0xFFFF, mods: UInt32(controlKey | cmdKey))
            check("the launcher opens with a real shortcut, never with Control or Command alone", LaunchPrefs().shortcut.map { !$0.bare } == true && old.bare, LaunchPrefs().shortcut?.text ?? "none")
        }
        check("app wheel starts at the top and goes clockwise", AppRing(4).hit(CGPoint(x: 0, y: 104)) == 0 && AppRing(4).hit(CGPoint(x: 104, y: 0)) == 1 && AppRing(0).hit(CGPoint(x: 0, y: 104)) == nil && AppRing(99).total == AppRing.most)
        check("the old blue turns white and dusk, and a color of your own stays", { let n = "onset.blue.test", d = UserDefaults(suiteName: n)!; defer { d.removePersistentDomain(forName: n) }; let blue = Skin(.gradient, RGB(hex: 0x05070b), RGB(hex: 0x16407f)); var l = NotchLook(), p = LaunchPrefs(); l.accent = RGB(hex: 0x5aa9ff); p.skin = blue; Saved.write(l, "look", d); Saved.write(p, "launch", d); let a = NotchLook.saved(d).accent == .white && LaunchPrefs.saved(d).skin == Skin.dusk; l.accent = RGB(hex: 0xff7eb0); p.skin = Skin.moonlight; Saved.write(l, "look", d); Saved.write(p, "launch", d); return a && NotchLook.saved(d).accent == l.accent && LaunchPrefs.saved(d).skin == Skin.moonlight }())
        check("everything Onset comes with is black, white or gray", (Skin.presets + Skin.pales).allSatisfy { max($0.1.top.r, $0.1.top.g, $0.1.top.b) == min($0.1.top.r, $0.1.top.g, $0.1.top.b) } && NotchLook().accent == .white && Skin(.gradient, RGB(hex: 0x0a0a12), RGB(hex: 0x2b1d5c)).warmed.bottom.plain && Skin(.gradient, RGB(hex: 0x112233), RGB(hex: 0x2b1d5c)).warmed.bottom == RGB(hex: 0x2b1d5c))
        check("older settings get the wheel and keep the rest", { let l = Saved.merge(Data(#"{"compact":true,"columns":5}"#.utf8), LaunchPrefs()); return l.wheel && l.ring == nil && l.compact && l.columns == 5 }())
        check("wheel keys", { if case .convert? = Wheel.Mode.from(.shift), case .tools? = Wheel.Mode.from(.command), case .actions? = Wheel.Mode.from(.control), Wheel.Mode.from([]) == nil { return true }; return false }())
    }
    static func layouts(_ base: URL) {
        func ids(_ l: Layout) -> [[String]] { l.pages.map { $0.map { t in t.apps.map { "[" + $0.joined(separator: " ") + "]" } ?? t.id } } }
        var l = Layout(); l.sync(["a", "b", "c", "d", "e"]); check("new apps join the launcher", ids(l) == [["a", "b", "c", "d", "e"]])
        l.move("a", onto: "c"); check("dragging right lands on the target", ids(l) == [["b", "c", "a", "d", "e"]]); l.move("a", onto: "b"); check("dragging left lands on the target", ids(l) == [["a", "b", "c", "d", "e"]])
        l.swap("a", "e"); check("swaps two apps", ids(l) == [["e", "b", "c", "d", "a"]]); l.swap("a", "e")
        let f = l.group(["a"], into: "c")!; check("two apps make a folder", ids(l) == [["b", "[c a]", "d", "e"]]); l.group(["d"], into: f); check("a folder takes more", ids(l) == [["b", "[c a d]", "e"]])
        l.rename(f, "  Work "); check("folders can be renamed", l.all.first { $0.isFolder }?.name == "Work"); l.leave("a", folder: f); check("apps can leave a folder", ids(l) == [["b", "[c d]", "a", "e"]])
        let kept = l; l.group([f], into: f); check("a folder can't hold itself", l == kept)
        l.sync(["a", "b", "c", "e", "z"]); check("removed apps go and new ones join", ids(l) == [["b", "[c]", "a", "e", "z"]]); l.dissolve(f); check("removing a folder keeps its apps", ids(l) == [["b", "c", "a", "e", "z"]])
        l.send(["b", "c"], toPage: 9); check("apps can start a new page", ids(l) == [["a", "e", "z"], ["b", "c"]]); l.insertPage(["z"], at: 0); check("a page can go first", ids(l) == [["z"], ["a", "e"], ["b", "c"]])
        check("filling gaps packs pages", l.shown(4, fill: true).map(\.count) == [4, 1] && l.shown(4, fill: false).map(\.count) == [1, 2, 2]); check("a small grid splits pages without losing apps", l.shown(1, fill: false).count == 5 && l.shown(9, fill: false).count == 3)
        check("hidden apps are left out", l.shown(9, fill: true, hidden: ["z", "a"]).flatMap { $0 }.map(\.id) == ["e", "b", "c"]); check("no apps still gives a page", Layout().shown(9, fill: true) == [[]])
        check("a layout survives saving", (try? JSONDecoder().decode(Layout.self, from: JSONEncoder().encode(l))) == l)
        let apps = [AppEntry(id: "com.x.cal", path: "", name: "Kalender", file: "Calendar"), AppEntry(id: "com.x.cafe", path: "", name: "Café Timer", file: "Cafe Timer"), AppEntry(id: "com.x.vs", path: "", name: "Visual Studio Code", file: "Visual Studio Code"), AppEntry(id: "com.x.timer", path: "", name: "Timer", file: "Timer")]
        func hit(_ q: String, _ n: [String: String] = [:]) -> [String] { AppEntry.search(q, apps, names: n).map(\.name) }
        check("search forgives accents and case", hit("cafe") == ["Café Timer"] && hit("CAFÉ") == ["Café Timer"]); check("search knows both languages", hit("calen") == ["Kalender"] && hit("kalen") == ["Kalender"])
        check("search puts the best match first", hit("timer") == ["Timer", "Café Timer"] && hit("vsc") == ["Visual Studio Code"] && hit("zzz").isEmpty); check("search knows custom names", hit("agenda", ["com.x.cal": "Agenda"]) == ["Kalender"])
        check("shortcuts need a modifier", !Shortcut.ok(code: 0, mods: 0) && Shortcut.ok(code: 0, mods: Shortcut.carbon(.command)) && !Shortcut.ok(code: 0, mods: Shortcut.carbon(.shift)) && Shortcut.ok(code: 122, mods: 0))
        let dir = base.appendingPathComponent("backups"), t0 = Date(timeIntervalSince1970: 1_800_000_000); for k in 0..<20 { Launcher.keep(Data("v\(k)".utf8), in: dir, now: t0.addingTimeInterval(Double(k) * 3 * 86400)) }
        Launcher.keep(Data("soon".utf8), in: dir, now: t0.addingTimeInterval(57 * 86400 + 60)); let have = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).sorted()
        check("keeps the last 14 launcher backups", have.count == 14 && (try? String(contentsOf: dir.appendingPathComponent(have.last ?? ""), encoding: .utf8)) == "v19", "\(have.count)")
        check("finds this Mac's apps", AppEntry.scan(["/System/Applications"]).contains { $0.file == "Notes" })
    }
    /// Makes real files of every kind, converts them, and opens the results again.
    static func converting(_ base: URL) {
        let dir = base.appendingPathComponent("convert"), fm = FileManager.default; try! fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let e = Engine(); func at(_ n: String) -> URL { dir.appendingPathComponent(n) }
        func ok(_ n: String, _ f: () throws -> Bool) { do { check(n, try f()) } catch { check(n, false, error.localizedDescription) } }
        func size(_ u: URL) -> [Int] { guard let (i, _) = try? e.load(u) else { return [] }; return [i.width, i.height] }
        func pixel(_ i: CGImage, _ x: Int, _ y: Int) -> [Int] { let c = Engine.canvas(1, 1)!; c.draw(i, in: CGRect(x: -x, y: y - i.height + 1, width: i.width, height: i.height)); let p = c.data!.assumingMemoryBound(to: UInt8.self); return (0..<4).map { Int(p[$0]) } }
        // Left half red, right half blue, 400 by 200, with text drawn on it.
        let c = Engine.canvas(400, 200)!; c.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 200, height: 200)); c.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)); c.fill(CGRect(x: 200, y: 0, width: 200, height: 200))
        let img = c.makeImage()!, png = at("photo.png"); try! e.write(img, .of("png"), png)
        for f in Engine.formats(for: png) where f.id != "txt" { ok("image to \(f.title)") { let o = try e.convert(png, to: f); return o.count == 1 && o[0].pathExtension == f.ext && (f.id == "pdf" ? PDFDocument(url: o[0])?.pageCount == 1 : size(o[0]) == [400, 200]) } }
        ok("converting twice keeps both files") { let a = try e.convert(png, to: .of("jpg"))[0], b = try e.convert(png, to: .of("jpg"))[0]; return a != b && fm.fileExists(atPath: a.path) && fm.fileExists(atPath: b.path) && fm.fileExists(atPath: png.path) }
        let turned = e.rotated(img, 90); check("rotating right turns the left side up", turned.width == 200 && turned.height == 400 && pixel(turned, 100, 20)[0] > 240 && pixel(turned, 100, 380)[2] > 240, "\(pixel(turned, 100, 20))")
        let ed = e.edited(img, crop: CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5), redact: [CGRect(x: 0.5, y: 0, width: 0.1, height: 0.1)])
        check("crop keeps the chosen part and redaction covers it", ed.width == 200 && ed.height == 100 && pixel(ed, 10, 5) == [0, 0, 0, 255] && pixel(ed, 150, 80)[2] > 240, "\(ed.width)x\(ed.height) \(pixel(ed, 10, 5)) \(pixel(ed, 150, 80))")
        for (t, want) in [("resize", [100, 50]), ("rotate", [200, 400]), ("strip", [400, 200]), ("frame", [472, 272])] { ok("tool: \(t)") { var o = ToolOptions(); o.pixels = 100; return size(try e.run(Tool.all.first { $0.id == t }!, [png], o)[0]) == want } }
        func tool(_ id: String, _ f: [URL], _ o: ToolOptions = .init()) throws -> [URL] { try e.run(Tool.all.first { $0.id == id }!, f, o) }
        ok("collage and combined PDF") { try size(tool("collage", [png, png, png])[0])[0] > 800 && PDFDocument(url: tool("topdf", [png, png])[0])?.pageCount == 2 }

        // Text and PDF
        let txt = at("note.txt"), long = (1...140).map { "Line \($0) of the note, café." }.joined(separator: "\n"); try! long.write(to: txt, atomically: true, encoding: .utf8)
        var pdf: URL?; ok("text to a PDF of several pages") { pdf = try e.convert(txt, to: .of("pdf"))[0]; let d = PDFDocument(url: pdf!); return (d?.pageCount ?? 0) >= 2 && d?.string?.contains("Line 140") == true }
        for f in ["docx", "rtf", "odt", "html", "srt"] { ok("text to \(f)") { try e.convert(txt, to: .of(f)).allSatisfy { (try Data(contentsOf: $0)).count > 100 } } }
        ok("Word back to text") { let w = try e.convert(txt, to: .of("docx"))[0], t = try e.convert(w, to: .of("txt"))[0]; return try String(contentsOf: t, encoding: .utf8).contains("Line 77 of the note, café.") }
        if let pdf, let n = PDFDocument(url: pdf)?.pageCount {
            ok("PDF to images, one for each page") { let o = try e.convert(pdf, to: .of("png")); return o.count == n && size(o[0]) == [1190, 1684] }
            ok("PDF to text and Word") { try String(contentsOf: e.convert(pdf, to: .of("txt"))[0], encoding: .utf8).contains("Line 9 ") && Data(contentsOf: e.convert(pdf, to: .of("docx"))[0]).count > 500 }
            ok("merges and splits PDFs") { try PDFDocument(url: tool("merge", [pdf, pdf])[0])?.pageCount == n * 2 && tool("split", [pdf]).count == n }
            ok("extracts and turns pages") { var o = ToolOptions(); o.pages = "2, 1"; let x = PDFDocument(url: try tool("extract", [pdf], o)[0]), y = PDFDocument(url: try e.assemble(pdf, [(0, 90)])); return x?.pageCount == 2 && x?.page(at: 1)?.string?.contains("Line 1 ") == true && y?.page(at: 0)?.rotation == 90 }
        }
        check("reads page lists", Engine.pageList("1-3, 6", count: 8) == [1, 2, 3, 6] && Engine.pageList("7-", count: 8) == [7, 8] && Engine.pageList("5-2, 0, 99, x, abc-3, 2-y", count: 8).isEmpty)
        check("long names fit on the disk", Engine.short(String(repeating: "é", count: 300)).utf8.count == 200 && Engine.short("photo") == "photo")
        let jobs = (0..<20).map { n in var j = Jobs.Job(title: "\(n)", total: 1); j.state = n == 19 ? .running : .done; return j }; check("running conversions stay listed", Jobs.trim(jobs).map(\.title) == (0..<12).map(String.init) + ["19"])
        ok("reads text in an image") {
            let k = Engine.canvas(900, 220)!; k.setFillColor(.white); k.fill(CGRect(x: 0, y: 0, width: 900, height: 220)); NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: k, flipped: false)
            ("Horizon 2047" as NSString).draw(at: NSPoint(x: 60, y: 60), withAttributes: [.font: NSFont.systemFont(ofSize: 90), .foregroundColor: NSColor.black]); NSGraphicsContext.restoreGraphicsState()
            let u = at("sign.png"); try e.write(k.makeImage()!, .of("png"), u); return try String(contentsOf: e.convert(u, to: .of("txt"))[0], encoding: .utf8).contains("2047") }

        // Subtitles
        let srt = at("film.srt"); try! "1\r\n00:00:01,500 --> 00:00:03,000\r\nHello\r\nthere\r\n\r\n2\r\n01:02:03,004 --> 01:02:04,000\r\nBye\r\n".write(to: srt, atomically: true, encoding: .utf8)
        ok("subtitles change format and back") { let v = try e.convert(srt, to: .of("vtt"))[0], t = try String(contentsOf: v, encoding: .utf8); return t.hasPrefix("WEBVTT") && t.contains("01:02:03.004 --> 01:02:04.000") && Cue.parse(t) == [Cue(start: 1.5, end: 3, text: "Hello\nthere"), Cue(start: 3723.004, end: 3724, text: "Bye")] }

        // Sound: two seconds, a quiet tone on the left only
        let wav = at("tone.wav")
        do { let f = try AVAudioFile(forWriting: wav, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false], commonFormat: .pcmFormatFloat32, interleaved: false)
            let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 88200)!; b.frameLength = 88200; for i in 0..<88200 { b.floatChannelData![0][i] = Float(sin(Double(i) * 2 * .pi * 440 / 44100)) * 0.2; b.floatChannelData![1][i] = 0 }; try f.write(from: b) } catch { check("makes a test tone", false, "\(error)") }
        func sound(_ u: URL) throws -> (Double, [Float]) { let f = try AVAudioFile(forReading: u), b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length))!; try f.read(into: b); return (Double(f.length) / f.processingFormat.sampleRate, (0..<Int(f.processingFormat.channelCount)).map { c in (0..<Int(b.frameLength)).reduce(Float(0)) { max($0, abs(b.floatChannelData![c][$1])) } }) }
        for f in ["m4a", "aiff", "flac"] { ok("sound to \(f)") { let s = try sound(e.convert(wav, to: .of(f))[0]); return abs(s.0 - 2) < 0.15 && abs(s.1[0] - 0.2) < 0.05 } }
        ok("evens out volume") { abs(try sound(tool("level", [wav])[0]).1[0] - 0.891) < 0.02 }; ok("swaps channels") { let s = try sound(tool("swap", [wav])[0]).1; return s[0] < 0.01 && s[1] > 0.19 }; ok("makes mono") { let s = try sound(tool("mono", [wav])[0]).1; return s.count == 1 && abs(s[0] - 0.1) < 0.02 }
        ok("bleeps a section") { var o = ToolOptions(); o.seconds = 0.5; o.end = 1; return abs(try sound(tool("bleep", [wav], o)[0]).1[1] - 0.25) < 0.02 }
        ok("trims, joins and speeds up sound") { var o = ToolOptions(); o.seconds = 0.5; o.end = 1.5; o.speed = 2; let a = try sound(tool("trim", [wav], o)[0]).0, b = try sound(tool("join", [wav, wav])[0]).0, d = try sound(tool("speed", [wav], o)[0]).0; return abs(a - 1) < 0.15 && abs(b - 4) < 0.2 && abs(d - 1) < 0.15 }

        // Video, made from the test image
        let mov = at("clip.mov")
        do { let w = try AVAssetWriter(outputURL: mov, fileType: .mov), i = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 400, AVVideoHeightKey: 200]), a = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: i, sourcePixelBufferAttributes: nil); w.add(i); w.startWriting(); w.startSession(atSourceTime: .zero)
            for k in 0..<30 { var p: CVPixelBuffer?; CVPixelBufferCreate(nil, 400, 200, kCVPixelFormatType_32ARGB, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &p); CVPixelBufferLockBaseAddress(p!, []); memset(CVPixelBufferGetBaseAddress(p!), Int32(k * 8), CVPixelBufferGetDataSize(p!)); CVPixelBufferUnlockBaseAddress(p!, []); while !i.isReadyForMoreMediaData { usleep(1000) }; a.append(p!, withPresentationTime: CMTime(value: CMTimeValue(k), timescale: 15)) }
            i.markAsFinished(); let s = DispatchSemaphore(value: 0); w.finishWriting { s.signal() }; s.wait(); check("makes a test clip", w.status == .completed, "\(w.error?.localizedDescription ?? "")") } catch { check("makes a test clip", false, "\(error)") }
        ok("video to MP4") { AVURLAsset(url: try e.convert(mov, to: .of("mp4"))[0]).isPlayable }; ok("video to GIF") { let g = CGImageSourceCreateWithURL(try e.convert(mov, to: .of("gif"))[0] as CFURL, nil)!; return CGImageSourceGetCount(g) >= 20 }
        ok("saves a frame") { var o = ToolOptions(); o.seconds = 0.5; return size(try tool("still", [mov], o)[0]) == [400, 200] }; ok("splits a video") { var o = ToolOptions(); o.seconds = 1; return try tool("cut", [mov], o).count == 2 }

        // Limits
        let gone = Engine(); gone.cancel.stop(); let before = (try? fm.contentsOfDirectory(atPath: dir.path))?.count
        do { _ = try gone.convert(png, to: .of("jpg")); check("a cancelled job leaves nothing", false) } catch { check("a cancelled job leaves nothing", (try? fm.contentsOfDirectory(atPath: dir.path))?.count == before) }
        let bad = at("broken.png"); try! Data("not an image".utf8).write(to: bad); do { _ = try e.convert(bad, to: .of("jpg")); check("a broken file is refused", false) } catch { check("a broken file is refused", !fm.fileExists(atPath: at("broken.jpg").path)) }
        check("mixed files offer only shared formats", Engine.formats(for: [png, txt]).allSatisfy { ["pdf", "txt"].contains($0.id) } && Engine.formats(for: [png, wav]).isEmpty)
        var p = Engine(); p.prefs.naming = "../{name} {format}"; check("file names can't leave the folder", !p.name(png, "jpg").contains("/") && p.name(png, "jpg").hasSuffix("photo JPG")); check("checksums match", (try? Engine.checksum(bad)) == "0" ? false : (try? Engine.checksum(bad)) == Onset.run("/usr/bin/shasum", ["-a", "256", bad.path]).out.prefix(64).reduce(into: "") { $0.append(Character(UnicodeScalar($1))) })
        check("nothing temporary is left behind", ((try? fm.contentsOfDirectory(atPath: fm.temporaryDirectory.path)) ?? []).allSatisfy { !$0.hasPrefix("onset-convert-") })
    }
}

/// `Onset --snapshots <folder>` draws each view with sample media and live stats, for checking layout.
enum Snapshots {
    /// One of every alert.
    static let alerts: [(String, Transient)] = [("volume", .level(.volume, 0.62, muted: false)), ("bright", .level(.brightness, 0.8, muted: false)), ("charge", .power(charging: true, percent: 84)), ("low", .lowBattery(9)), ("device", .device(name: "AirPods Pro", symbol: "airpodspro", battery: 72, connected: true)), ("ears", .ears(name: "AirPods Pro", .airPods, EarPower(["device_batteryLevelLeft": "84%", "device_batteryLevelRight": "79%", "device_batteryLevelCase": "60%"]), connected: true)), ("event", .event(title: "Design review", minutes: 8)), ("heat", .heat(97.4)), ("lock", .lock(true)), ("timer", .timerDone(25)), ("mic", .mic(muted: true)), ("charged", .charged(80)), ("update", .update("1.2")), ("converted", .converted("photo.jpg", failed: 0)), ("message", .message(Note(app: "Messages", bundle: "com.apple.MobileSMS", title: "Sample Friend", body: "Are we still on for lunch tomorrow?")))]
    /// All pictures, or one part: `notch`, `tools`, `pages` or `living`. Parts may run side by side only in copies of Onset with their own settings, as `check.sh` makes.
    static func run(to dir: URL, only: String? = nil) {
        func want(_ p: String) -> Bool { only == nil || only == p }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSApp.setActivationPolicy(.prohibited); KeyTap.quiet = true
        Stats.shared.watchers = 1
        for _ in 0..<12 { Stats.shared.sample(); pump(0.25) }
        Battery.shared.update()
        let art = NSImage(size: NSSize(width: 200, height: 200), flipped: false) { r in
            NSGradient(colors: [NSColor(red: 0.93, green: 0.42, blue: 0.22, alpha: 1), NSColor(red: 0.42, green: 0.66, blue: 0.71, alpha: 1)])!.draw(in: r, angle: 60)
            NSColor(white: 1, alpha: 0.8).setFill(); NSBezierPath(ovalIn: NSRect(x: 60, y: 80, width: 80, height: 80)).fill(); return true }
        let b64 = NSBitmapImageRep(data: art.tiffRepresentation!)!.representation(using: .png, properties: [:])!.base64EncodedString()
        func song(_ on: Bool) { Media.shared.apply(["title": "First Light", "artist": "Sample Artist", "album": "Sample", "track": "t", "duration": 214.0, "elapsedtime": 71.0, "playbackrate": 1.0, "playing": on, "art": b64]) }
        func notch(_ n: String, real: Bool = false, open: Bool = false, tab: NotchModel.Tab = .now) {
            let m = NotchModel(notch: real ? CGSize(width: 190, height: 32) : Island.restSize, real: real); m.open = open; m.tab = tab
            shot(NotchView(model: m, close: {}).background(LinearGradient(colors: [.gray.opacity(0.4), .gray.opacity(0.5)], startPoint: .top, endPoint: .bottom)), CGSize(width: real && !open ? 520 : 400, height: open ? m.openHeight + 36 : ["t-message", "t-arrived"].contains(n) ? 116 : 70), dir.appendingPathComponent(n + ".png"), dark: true)
        }
        if want("island") { states(dir, song) }
        if only == "lock" { lockPics({ dir.appendingPathComponent($0 + ".png") }, song); depthPic({ dir.appendingPathComponent($0 + ".png") }) }
        if only == "words" { // the designer, and its letters on the Lock Screen
            var t = WallText(); t.on = true; t.lock = true; Tools.shared.text = t; song(true); Vista.shared.load(); for _ in 0..<40 where Vista.shared.set == nil { pump(0.1) }; Vista.shared.deal(); for _ in 0..<60 where Vista.shared.cards.isEmpty { pump(0.1) }; shot(WordsEditor(more: true).padding(24).background(Color(white: 0.16)), CGSize(width: 860, height: 1560), dir.appendingPathComponent("w-editor.png"), dark: true)
            let z = CGSize(width: 1512, height: 982); for (n, f, g) in [("cut", "cut", WallText.Finish.glass), ("didot", "Didot", .solid), ("slim", "sf-slim", .fade)] { t.font = f; t.finish = g; if f != "cut" { t.big = .time; t.small = .date; t.space = 0.02 }; Tools.shared.text = t; shot(LockStage(screen: z, k: LockPlan.scale(z.height)), z, dir.appendingPathComponent("w-lock-\(n).png"), dark: true) }
            t = WallText(); t.on = true; t.lock = true; t.finish = .solid; for (n, f) in [("depth-cut", "cut"), ("depth-slim", "sf-slim")] { t.font = f; if f != "cut" { t.big = .time; t.small = .date; t.space = 0.02 }; Tools.shared.text = t; if let u = ProcessInfo.processInfo.environment["ONSET_PHOTO"], let i = NSImage(contentsOfFile: u) { shot(DepthStage(size: z, picture: i).frame(width: z.width, height: z.height), z, dir.appendingPathComponent("w-\(n).png"), dark: true) } }
            Tools.shared.text = WallText()
        }
        if want("living") { living(dir, song) { notch($0, real: $1, open: $2, tab: $3) } }
        if want("notch") {
        notch("c0-idle"); song(true); notch("c1-music"); notch("c1-music-real", real: true)
        for (n, t) in alerts { Activities.shared.present(t, for: 9); pump(0.5); notch("t-" + n) }
        Activities.shared.present(.lock(false), for: 0.01); pump(0.6)
        notch("o1-now", open: true); notch("o2-activity", open: true, tab: .activity); notch("o3-power", open: true, tab: .power); notch("o4-tools", open: true, tab: .tools); notch("o5-now-real", real: true, open: true)
        notch("o6-shelf", open: true, tab: .shelf); notch("o7-timer", open: true, tab: .timer); notch("o8-inbox", open: true, tab: .inbox)
        Shelf.shared.preview([URL(fileURLWithPath: "/System/Applications/Notes.app"), URL(fileURLWithPath: "/System/Applications/Maps.app")]); notch("o6-shelf-full", real: true, open: true, tab: .shelf)
        Countdown.shared.start(1500); notch("o7-timer-on", open: true, tab: .timer); notch("c2-timer"); Countdown.shared.cancel(); song(false); notch("c0-idle")
        Battery.shared.devices = Gadget.read([["AirPods Pro": ["device_address": "1", "device_batteryLevelLeft": "84%", "device_batteryLevelRight": "81%"]], ["Magic Mouse": ["device_address": "2", "device_batteryLevelMain": "46%"]]]) { Bluetooth.symbol($0, 0) }
        notch("c3-device", real: true); notch("o3-power-devices", open: true, tab: .power); song(true); notch("c4-device-song", real: true); song(false); Battery.shared.devices = []
        notch("o9-calendar", open: true, tab: .calendar); ConvertDesk.shared.files = [URL(fileURLWithPath: "/tmp/photo.png")]; notch("p1-convert", real: true, open: true, tab: .convert); ConvertDesk.shared.files = []
        let saved = Prefs.shared.look; song(true); Activities.shared.present(.level(.volume, 0.62, muted: false), for: 9); pump(0.4)
        for h in HUDStyle.allCases { Prefs.shared.look.hud = h; notch("h-\(h.rawValue)", real: true) }
        Activities.shared.dismiss(); pump(0.4); Prefs.shared.look = NotchLook(); Prefs.shared.look.style = .custom; Prefs.shared.look.skin = Skin.presets[1].1; Prefs.shared.look.outline = .accent; notch("s1-gradient", open: true); for (n, k) in Skin.presets where n == "Moonlight" || n == "Clear" { Prefs.shared.look.skin = k; Prefs.shared.look.outline = .off; notch("s1-" + n.lowercased(), open: true); notch("s1-" + n.lowercased() + "-closed") }; Prefs.shared.look.skin = Skin.presets[1].1; notch("s2-hangs", real: true); Prefs.shared.look = saved
        song(false)
        }
        if want("tools") {
        Wheel.shared.set(.convert, files: [URL(fileURLWithPath: "/tmp/photo.png")]); shot(WheelView().background(Color.gray), CGSize(width: 340, height: 340), dir.appendingPathComponent("l2-wheel.png"), dark: true)
        Launcher.shared.apps = AppEntry.scan(["/System/Applications"]); Launcher.shared.layout.sync(Launcher.shared.apps.map(\.id)); let skin = Prefs.shared.launch.skin; Prefs.shared.launch.skin = Skin.presets[1].1
        let ring = Prefs.shared.launch.ring, sys = Launcher.shared.apps.map(\.id); Prefs.shared.launch.ring = Array(sys.prefix(8)); Launcher.shared.cursor = 2; shot(AppWheelView().background(Color.gray), CGSize(width: 400, height: 400), dir.appendingPathComponent("l5-appwheel.png"), dark: true)
        shot(Panel { Text("Fans").font(.headline); KeepEditor() }.padding(20).background(Color(nsColor: .windowBackgroundColor)), CGSize(width: 670, height: 230), dir.appendingPathComponent("l8-fans.png"), dark: true)
        shot(LauncherPage().background(Color(nsColor: .windowBackgroundColor)), CGSize(width: 670, height: 1000), dir.appendingPathComponent("l7-settings.png"), dark: true)
        Prefs.shared.launch.skin = skin; Prefs.shared.launch.ring = Array(sys.prefix(24)); Launcher.shared.cursor = 14; shot(AppWheelView().background(Color.white), CGSize(width: 560, height: 560), dir.appendingPathComponent("l6-appwheel-24.png"), dark: true); Prefs.shared.launch.ring = ring; Prefs.shared.launch.skin = Skin.presets[1].1
        shot(LauncherView(compact: false), CGSize(width: 1280, height: 800), dir.appendingPathComponent("l3-launcher.png"), dark: true); Launcher.shared.query = "cal"; shot(LauncherView(compact: true), CGSize(width: 860, height: 600), dir.appendingPathComponent("l4-search.png"), dark: true); Launcher.shared.query = ""; Prefs.shared.launch.skin = skin
        }
        if want("parts") { for x in AppearancePage.Part.allCases { shot(AppearancePage(part: x).background(Color(nsColor: .windowBackgroundColor)), CGSize(width: 670, height: 900), dir.appendingPathComponent("a-\(x.rawValue).png"), dark: true) }
        for g in Feat.Group.allCases { shot(FeaturesPage(group: g).background(Color(nsColor: .windowBackgroundColor)), CGSize(width: 670, height: 1000), dir.appendingPathComponent("f-\(g).png"), dark: true) } }
        if want("tools") {
        for g in Feat.Group.allCases { shot(Scroll { ForEach(Feat.allCases.filter { $0.group == g && FeatureOptions.has($0) }) { f in Panel { Text(f.title).font(.headline); FeatureOptions(f: f) } } }.toggleStyle(Trailing()).background(Color(nsColor: .windowBackgroundColor)), CGSize(width: 670, height: 2200), dir.appendingPathComponent("g-\(g).png"), dark: true) }
        shot(CommandView(), CGSize(width: 640, height: 430), dir.appendingPathComponent("k-command.png"), dark: true)
        shot(ClipView(), CGSize(width: 720, height: 440), dir.appendingPathComponent("k-clips.png"), dark: true)
        }
        if want("convert") { converter(dir) }
        if want("more") { island(dir, song) }
        if want("work") { workshop(dir) }
        if want("beyond") { beyond(dir) }
        if want("mind") {
            let a = Assistant.shared, t = Tools.shared, was = (t.mind, t.fall); defer { t.mind = was.0; t.fall = was.1; a.clear() }
            func panel(_ n: String) { shot(AssistantView().background { Desktop() }, wait: 0.6, CGSize(width: Assistant.size.width, height: Assistant.size.height), dir.appendingPathComponent("m-\(n).png"), dark: true) }
            func page(_ n: String) { shot(AssistantPage().background(Color(white: 0.12)), CGSize(width: 800, height: 760), dir.appendingPathComponent("m-page-\(n).png"), dark: true) }
            t.mind = MindPrefs(); panel("0-none"); page("none")
            t.mind = MindPrefs(maker: .gemini, model: "a", models: [MindModel(id: "a", name: "Gemini Helium"), MindModel(id: "b", name: "Gemini 3.8 Flash")]); panel("1-new"); page("connected")
            a.pose([.init(who: .you, text: "Email Sam that I'm running ten minutes late"), .init(who: .does, text: "Writing “Running a little late”")], busy: true); panel("2-busy")
            a.pose([.init(who: .you, text: "Email Sam that I'm running ten minutes late"), .init(who: .does, text: "Writing “Running a little late”"), .init(who: .says, text: "The email is open and ready. Read it and press Send."), .init(who: .you, text: "And quit Music")], busy: true, question: "Quit Music?"); panel("3-ask")
            a.pose([.init(who: .you, text: "Open my notes"), .init(who: .wrong, text: "Gemini can't be reached. Check your internet connection.")]); panel("4-wrong")
            a.pose([], call: .joining); panel("5-call-join"); a.pose([], words: "Set a timer for ten minutes", call: .listening, level: 0.7); panel("5-call-listen"); a.pose([.init(who: .says, text: "Your timer is running. I'll tell you when ten minutes are up.")], call: .speaking); panel("6-call-speak"); a.pose([.init(who: .you, text: "Quit Music")], busy: true, question: "Quit Music?", call: .speaking); panel("7-call-ask")
            let said: [Assistant.Line] = [.init(who: .you, text: "Open YouTube and play something"), .init(who: .does, text: "Working in Google Chrome"), .init(who: .says, text: "It's playing. An excellent choice, if I may say so.")]
            a.pose(said, call: .listening); panel("8-call-quiet"); a.chat = true; panel("8-call-chat"); a.chat = false; a.pose(said); panel("9-ended")
            t.mind = MindPrefs(maker: .ollama, model: "a", models: [MindModel(id: "a", name: "Some model")]); panel("9-typed"); a.chat = true; panel("9-typed-chat"); a.chat = false; a.pose([])
            for (n, x) in [("notch", AppearancePage.Part.notch), ("bar", .bar), ("dock", .dock), ("window", .window)] { shot(AppearancePage(part: x).background(Color(white: 0.12)), CGSize(width: 860, height: n == "notch" ? 2500 : 900), dir.appendingPathComponent("m-look-\(n).png"), dark: true) }
            shot(LockPage().background(Color(white: 0.12)), CGSize(width: 860, height: 900), dir.appendingPathComponent("m-lock.png"), dark: true)
            t.fall.kind = .snow; shot(FallPanel().padding(20).background(Color(white: 0.12)), wait: 1.2, CGSize(width: 760, height: 900), dir.appendingPathComponent("m-fall.png"), dark: true)
        }
        guard want("pages") || want("dark") else { return }; let nav = Nav(); Launcher.shared.apps = AppEntry.scan(["/System/Applications"])
        Vista.shared.load(); for _ in 0..<40 where Vista.shared.set == nil { pump(0.1) }
        for p in Page.allCases { nav.page = p; if p == .uninstaller { Uninstaller.shared.load(); pump(0.8) }
            for d in [false, true] where want(d ? "dark" : "pages") { shot(Shell(nav: nav), CGSize(width: 1000, height: 710), dir.appendingPathComponent("w-\(p.rawValue)\(d ? "-dark" : "").png"), dark: d) } }
    }
    /// What phases two and three added to the island.
    private static func island(_ dir: URL, _ song: (Bool) -> Void) {
        let back = LinearGradient(colors: [Color(red: 0.2, green: 0.45, blue: 0.85), Color(red: 0.95, green: 0.65, blue: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing), had = Tools.shared.on
        Tools.shared.pose(had.union([.weather, .lyrics, .mixer])); defer { Tools.shared.pose(had) }
        func pic(_ n: String, _ tab: NotchModel.Tab, open: Bool = true) { let m = NotchModel(notch: Island.restSize, real: false); m.open = open; m.tab = tab; shot(NotchView(model: m, close: {}).background(back), wait: 1.2, CGSize(width: 400, height: open ? m.openHeight + 36 : 40), dir.appendingPathComponent(n + ".png"), dark: true) }
        song(true); Lyrics.shared.preview([Lyric(at: Media.shared.position - 9, text: "Streetlights hum the same old song"), Lyric(at: Media.shared.position - 1.6, text: "And the light came over the hill"), Lyric(at: Media.shared.position + 3, text: "Slowly, then all at once")], 1); pic("a1-words", .now)
        Lyrics.shared.stop(); let own = Media.shared.track; Media.shared.track?.bundle = "com.apple.Music"; UpNext.shared.preview([.init(id: 4, title: "Harbor Lights", artist: "June Avenue"), .init(id: 5, title: "Paper Boats", artist: "The Low Tide"), .init(id: 6, title: "Second Summer", artist: "Marlowe")]); pic("a2-next", .now); UpNext.shared.preview([]); Media.shared.track = own; song(false)
        let now = Date(), codes: [Int] = [2, 0, 3, 61, 80, 2, 0, 1]; var hours: [Weather.Hour] = [], days: [Weather.Day] = []
        for i in 0..<8 { let at: Date = now.addingTimeInterval(Double(i + 1) * 3600), warm: Double = 18 + Double(i % 4); hours.append(Weather.Hour(at: at, celsius: warm, code: codes[i], day: i < 5)) }
        for i in 0..<6 { let at: Date = now.addingTimeInterval(Double(i) * 86400), warm: Double = 21 + Double(i % 3); days.append(Weather.Day(at: at, code: codes[i], high: warm, low: 11)) }
        Weather.shared.preview(.init(name: "Springfield", region: "Illinois", lat: 39.8, lon: -89.6), .init(celsius: 18.4, code: 2, day: true, high: 21.5, low: 11, rise: now.addingTimeInterval(-18000), set: now.addingTimeInterval(21600), hours: hours, feels: 16.8, uv: 6.3, rain: 35, wind: 14, days: days), detail: true); pic("a4-weather", .weather); Weather.shared.preview(nil, nil)
        Awake.shared.preview(now.addingTimeInterval(5400)); pic("a7-awake", .now, open: false); Awake.shared.preview(nil)
    }
    /// The tools of phase five and the parts of Settings.
    private static func workshop(_ dir: URL) {
        func pic<V: View>(_ v: V, _ w: CGFloat, _ h: CGFloat, _ n: String) { shot(v, wait: 0.5, CGSize(width: w, height: h), dir.appendingPathComponent(n + ".png"), dark: true) }
        let nav = MainWindow.shared.nav; nav.page = .settings; for t in SettingsPage.Part.allCases { nav.tab = t; shot(Shell(nav: nav), wait: 0.5, CGSize(width: 1000, height: 820), dir.appendingPathComponent("b1-\(t.rawValue).png"), dark: true) }
        let bar = CommandBar.shared; bar.preview("re", [Command(id: "script:a", title: "Resize photos", note: "Script", symbol: "terminal") {}, Command(id: "blank:markdown", title: "New Markdown note", note: "In the front Finder window", symbol: "text.alignleft") {}, Command(id: "tool", title: "Record sound only", note: "Onset", symbol: "waveform") {}]); pic(CommandView(), 640, 430, "b2-command")
        bar.preview(":", Emoji.all.prefix(120).map(CommandBar.emoji)); pic(CommandView(), 640, 430, "b3-emoji"); bar.preview("", [])
        let back = LinearGradient(colors: [Color(white: 0.3), Color(white: 0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
        let g = CGContext(data: nil, width: 1200, height: 700, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!; let c = [CGColor(red: 0.2, green: 0.45, blue: 0.85, alpha: 1), CGColor(red: 0.95, green: 0.65, blue: 0.5, alpha: 1)]; g.drawLinearGradient(CGGradient(colorsSpace: nil, colors: c as CFArray, locations: nil)!, start: .zero, end: CGPoint(x: 1200, y: 700), options: [])
        let e = ShotEditor(g.makeImage()!, scale: 2); e.water = Watermark(on: true, text: "onset.app", spot: .bottomRight, pale: 0.8); pic(EditorView(e: e, close: {}), 900, 640, "b5-editor"); e.water.spot = .tiled; if let i = e.result, let d = NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:]) { try? d.write(to: dir.appendingPathComponent("b6-watermark.png")) }
        var one = Clipboard.Clip(text: "221B Baker Street"), two = Clipboard.Clip(text: "https://example.com/a-long-link"); one.label = "Delivery address"; two.pinned = true; Clipboard.shared.preview([one, two, Clipboard.Clip(text: "Buy oat milk and coffee")]); pic(ClipView(), 720, 440, "b7-clips"); Clipboard.shared.preview([])
        let k = CleanCategory(id: "chats", title: "Files from chats", symbol: "bubble.left.and.text.bubble.right", blurb: "Downloads that came from WhatsApp, Telegram, Slack and other chat apps more than 30 days ago", disposal: .trash, items: [.init(url: URL(fileURLWithPath: "/tmp/a"), name: "Menu.pdf", note: "WhatsApp", root: URL(fileURLWithPath: "/tmp"), size: 2_400_000, on: true)], blocked: false); Cleaner.shared.preview([k], "Moved 1.2 GB to the Trash"); pic(CleanerPage().environment(\.page, .cleaner).environment(\.hue, .mac).background(Color(nsColor: .windowBackgroundColor)), 760, 620, "b8-cleaner")
    }
    /// The converter with real files, made here and thrown away after.
    private static func converter(_ dir: URL) {
        let t = FileManager.default.temporaryDirectory.appendingPathComponent("onset-look-\(UUID().uuidString)"); try? FileManager.default.createDirectory(at: t, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: t) }
        var files: [URL] = []
        for (i, h) in [7.0, 13, 19].enumerated() {
            let u = t.appendingPathComponent(["Morning walk.png", "Lake.png", "Evening.png"][i]), c = MainActor.assumeIsolated { () -> CGImage? in let r = ImageRenderer(content: Sky(hour: h).frame(width: 600, height: 400)); r.scale = 1; return r.cgImage }
            if let c { try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])?.write(to: u); files.append(u) }
        }
        let wav = t.appendingPathComponent("Voice memo.wav"), f = AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1)!
        if let o = try? AVAudioFile(forWriting: wav, settings: f.settings), let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: 8000 * 24) { b.frameLength = b.frameCapacity; for i in 0..<Int(b.frameLength) { let x = Double(i) / 8000; b.floatChannelData![0][i] = Float(sin(x * 900) * abs(sin(x * 1.7) * sin(x * 0.45 + 0.4)) * 0.8) }; try? o.write(from: b) }
        let back = LinearGradient(colors: [Color(red: 0.2, green: 0.45, blue: 0.85), Color(red: 0.95, green: 0.65, blue: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing), w = Wheel.shared, sq = CGSize(width: 340, height: 340)
        w.set(.convert, files: files); w.preview(1); shot(WheelView().background(back), wait: 1.2, sq, dir.appendingPathComponent("a1-wheel-convert.png"), dark: true)
        w.set(.tools, files: Array(files.prefix(1))); w.preview(4); shot(WheelView().background(Sky(hour: 13)), wait: 1.2, sq, dir.appendingPathComponent("a2-wheel-tools.png"), dark: true)
        w.set(.actions, files: files); w.preview(nil); shot(WheelView().background(Color.white), wait: 1.2, sq, dir.appendingPathComponent("a3-wheel-actions.png"), dark: false)
        shot(ToolForm(tool: Tool.all.first { $0.id == "trim" }!, files: [wav], close: {}), wait: 1.5, CGSize(width: 480, height: 270), dir.appendingPathComponent("b1-trim.png"), dark: true)
        shot(ToolForm(tool: Tool.all.first { $0.id == "rotate" }!, files: files, close: {}), wait: 1.2, CGSize(width: 480, height: 230), dir.appendingPathComponent("b2-rotate.png"), dark: false)
        let nav = Nav(), size = CGSize(width: 1000, height: 710); nav.page = .convert
        shot(Shell(nav: nav), size, dir.appendingPathComponent("c1-page.png"), dark: false); ConvertDesk.shared.files = files; shot(Shell(nav: nav), wait: 1.5, size, dir.appendingPathComponent("c2-page-files.png"), dark: true); shot(Shell(nav: nav), wait: 1.5, size, dir.appendingPathComponent("c3-page-files-light.png"), dark: false)
        for (n, l) in [("d1-island", files), ("d2-island-sound", [wav])] { ConvertDesk.shared.files = l; let m = NotchModel(notch: Island.restSize, real: false); m.open = true; m.tab = .convert; shot(NotchView(model: m, close: {}).background(back), wait: 1.5, CGSize(width: 400, height: m.openHeight + 36), dir.appendingPathComponent(n + ".png"), dark: true) }
        ConvertDesk.shared.files = []
    }
    /// Runs the app for a while. Finished objects are let go after each step, as they are after each event in the running app.
    static func pump(_ s: Double) { let end = Date().addingTimeInterval(s); repeat { autoreleasepool { _ = RunLoop.main.run(until: min(end, Date().addingTimeInterval(0.25))) } } while Date() < end }
    /// Glass is drawn by the window server, so with ONSET_GLASS=1 the pictures come from there. Each one holds only Onset's own window, off the edge of the screen.
    /// One of Onset's own windows, as the window server shows it.
    static func window(_ w: NSWindow) -> CGImage? {
        typealias F = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let p = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        return unsafeBitCast(p, to: F.self)(.null, CGWindowListOption.optionIncludingWindow.rawValue, UInt32(w.windowNumber), CGWindowImageOption([.boundsIgnoreFraming, .bestResolution]).rawValue)?.takeRetainedValue()
    }
    static let served: ((NSWindow, Double) -> CGImage?)? = {
        typealias F = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard ProcessInfo.processInfo.environment["ONSET_GLASS"] != nil, let p = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        let f = unsafeBitCast(p, to: F.self); NSApp.setActivationPolicy(.accessory)
        return { w, wait in w.orderFrontRegardless(); if wait > 0 { pump(wait) }; return f(.null, CGWindowListOption.optionIncludingWindow.rawValue, UInt32(w.windowNumber), CGWindowImageOption([.boundsIgnoreFraming, .bestResolution]).rawValue)?.takeRetainedValue() }
    }()
    static func shot<V: View>(_ v: V, wait: Double = 0.6, _ s: CGSize, _ u: URL, dark: Bool) {
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -5000, y: -5000), size: s), styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let h = NSHostingView(rootView: v); h.sizingOptions = []; h.frame = NSRect(origin: .zero, size: s); w.contentView = h; w.layoutIfNeeded(); pump(wait)
        if let f = served, let i = f(w, 1) { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: u); w.contentView = nil; w.close(); return }
        guard let r = h.bitmapImageRepForCachingDisplay(in: h.bounds) else { return }
        h.cacheDisplay(in: h.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: u); w.contentView = nil; w.close()
    }
}

/// `Onset --live-check` runs the real app for a few seconds and reports what works on this Mac.
enum LiveCheck {
    /// Goes into a game and out again with everyday tools on. Nothing may listen or be drawn meanwhile, and all of it has to come back.
    static func rest() -> Never {
        NSApp.setActivationPolicy(.accessory); KeyTap.quiet = true; NotchController.showEverywhere = true; NotchController.pointer = { NSPoint(x: -9999, y: -9999) }; let t = Tools.shared, pump = Snapshots.pump, n = NotchManager.shared
        for f in t.on { t.set(f, false) }; Stats.shared.start(); Battery.shared.start(); n.start(); t.begin()
        for f in [Feat.lyrics, .movingCovers, .clipHistory, .readouts, .weather] { t.set(f, true) }; pump(8)
        func cpu(_ s: Double) -> Double { var a = rusage(), b = rusage(); getrusage(RUSAGE_SELF, &a); pump(s); getrusage(RUSAGE_SELF, &b); func v(_ r: rusage) -> Double { Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }; return (v(b) - v(a)) / s * 100 }
        func shown() -> Int { NSApp.windows.filter { $0.isVisible && $0.frame.width > 60 && $0.frame.height > 40 }.count }
        let on = t.on; SelfTest.check("the notch is there before the game", shown() > 0 && n.listening); let before = cpu(10)
        Playing.shared.set(true); pump(1); SelfTest.check("the wallpaper is not paused for a game", !LiveWall.shared.away.contains("game")); SelfTest.check("a game has the screen to itself", shown() == 0, "\(shown()) windows"); SelfTest.check("a game has the mouse and keys to itself", !n.listening)
        n.rebuild(); pump(0.3); SelfTest.check("a display change during a game brings nothing back", shown() == 0); let during = cpu(10)
        Playing.shared.set(false); pump(1); SelfTest.check("everything returns after the game", shown() > 0 && n.listening && t.on == on)
        print(String(format: "INFO processor use: %.2f%% of one core before, %.2f%% during the game", before, during)); for f in t.on { t.set(f, false) }; t.end(); exit(SelfTest.failed == 0 ? 0 : 1)
    }
    static func idle() -> Never {
        NSApp.setActivationPolicy(.accessory); NotchController.showEverywhere = true; NotchController.pointer = { NSPoint(x: -9999, y: -9999) }
        Stats.shared.start(); Battery.shared.start(); Power.shared.start(); NotchManager.shared.start()
        // The pages are made ready once, about six seconds after launch.
        var r0 = rusage(), r1 = rusage(); Snapshots.pump(4); getrusage(RUSAGE_SELF, &r0); Snapshots.pump(8); getrusage(RUSAGE_SELF, &r1)
        let once = Double(r1.ru_utime.tv_sec - r0.ru_utime.tv_sec + r1.ru_stime.tv_sec - r0.ru_stime.tv_sec) + Double(r1.ru_utime.tv_usec - r0.ru_utime.tv_usec + r1.ru_stime.tv_usec - r0.ru_stime.tv_usec) / 1e6
        SelfTest.check("getting the pages ready after launch", once < 1.5, String(format: "%.2f seconds of processor time, once", once))
        func use(_ n: String) { var a = rusage(), b = rusage(); getrusage(RUSAGE_SELF, &a); let t = Date(); Snapshots.pump(12); getrusage(RUSAGE_SELF, &b)
            func s(_ r: rusage) -> Double { Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
            let p = (s(b) - s(a)) / Date().timeIntervalSince(t) * 100; SelfTest.check(n, p < 5, String(format: "%.2f%% of one core", p)) }
        use("CPU use, idle")
        Media.shared.apply(["title": "Test", "track": "t", "playing": true, "duration": 100.0]); Snapshots.pump(1); use("CPU use, music showing")
        exit(SelfTest.failed == 0 ? 0 : 1)
    }
    /// Memory at rest, then after every page, the launcher, the notch and a connected device have been opened and closed five times.
    static func memory() -> Never {
        let pump = Snapshots.pump, limit = Footprint.limit
        func mb(_ v: Double) -> String { String(format: "%.0f MB", v) }
        NSApp.setActivationPolicy(.accessory); NotchController.showEverywhere = true; NotchController.pointer = { NSPoint(x: -9999, y: -9999) }
        Stats.shared.start(); Battery.shared.start(); Media.shared.start(); Power.shared.start(); NotchManager.shared.start(); Launcher.shared.start(); pump(8)
        let rest = Footprint.now; SelfTest.check("memory at rest", rest > 0 && rest < limit, mb(rest))
        let song: [String: Any] = ["title": "Test", "track": "t", "playing": true, "duration": 100.0]
        var peak = rest, after: [Double] = []
        for _ in 0..<5 { autoreleasepool {
            for p in Page.allCases { MainWindow.shared.show(p); var top = 0.0; for _ in 0..<6 { pump(0.05); top = max(top, Footprint.now) }; peak = max(peak, top); if after.isEmpty { print(String(format: "INFO %@ %.0f MB", p.rawValue, top)) } }
            MainWindow.shared.close(); Launcher.shared.show(); pump(0.8); let wheel = Footprint.now; peak = max(peak, wheel); Launcher.shared.hide()
            Media.shared.apply(song); NotchManager.shared.toggle(); pump(0.5); NotchManager.shared.toggle()
            for k in EarKind.allCases { Activities.shared.present(.ears(name: "Test", k, EarPower(), connected: true)); pump(0.7) }; let ears = Footprint.now; peak = max(peak, ears); Activities.shared.dismiss(); if after.isEmpty { print(String(format: "INFO launcher over it %.0f MB, headphones %.0f MB", wheel, ears)) }
            Footprint.release(); pump(2); after.append(Footprint.now)
        } }
        print("INFO memory: at rest \(mb(rest)), highest while in use \(mb(peak)), after each round \(after.map(mb).joined(separator: ", "))")
        SelfTest.check("memory after use", after.last! < limit, mb(after.last!))
        SelfTest.check("with only the notch it stays under 200 MB", max(rest, after.last!) < 200, mb(max(rest, after.last!)))
        SelfTest.check("with the window open it stays under 500 MB", peak < 500, mb(peak))
        SelfTest.check("memory does not keep growing", after.last! - after[1] < 20, "from \(mb(after[1])) to \(mb(after.last!))")
        if SelfTest.failed > 0 { // say which part keeps memory
            func part(_ n: String, _ f: () -> Void) { let a = Footprint.now; for _ in 0..<3 { autoreleasepool { f(); Footprint.release(); pump(0.4) } }; pump(1.5); print(String(format: "INFO memory kept by %@: %.1f MB each time", n, (Footprint.now - a) / 3)) }
            part("an empty window") { MainWindow.shared.show(nil); pump(0.3); MainWindow.shared.close() }
            for p in Page.allCases { part("page \(p.rawValue)") { MainWindow.shared.show(p); pump(0.3); MainWindow.shared.close() } }
            part("launcher") { Launcher.shared.show(); pump(0.8); Launcher.shared.hide() }
            part("notch") { NotchManager.shared.toggle(); pump(0.5); NotchManager.shared.toggle() }
            for k in EarKind.allCases { part("3D \(k.rawValue)") { Activities.shared.present(.ears(name: "Test", k, EarPower(), connected: true)); pump(0.7); Activities.shared.dismiss(); pump(0.4) } }
            print(NSApp.windows.map { "window \(type(of: $0)) \(Int($0.frame.width))x\(Int($0.frame.height)) shown \($0.isVisible)" }.joined(separator: "\n"))
            for (tool, a) in [("/usr/bin/vmmap", ["-summary"]), ("/usr/bin/heap", ["-s"])] {
                let p = Process(), u = FileManager.default.temporaryDirectory.appendingPathComponent("onset-\(UUID().uuidString)"); FileManager.default.createFile(atPath: u.path, contents: nil)
                p.executableURL = URL(fileURLWithPath: tool); p.arguments = a + ["\(getpid())"]; p.standardOutput = try? FileHandle(forWritingTo: u); p.standardError = FileHandle.nullDevice
                guard (try? p.run()) != nil else { continue }; p.waitUntilExit(); print(((try? String(contentsOf: u, encoding: .utf8)) ?? "").split(separator: "\n").prefix(110).joined(separator: "\n")); try? FileManager.default.removeItem(at: u)
            }
        }
        exit(SelfTest.failed == 0 ? 0 : 1)
    }
    /// Opens, closes and pages the real island while watching every frame the display asks for. The app runs as it always does meanwhile, because a hand-turned event loop would make SwiftUI draw many times for each frame.
    static func motion() -> Never {
        NSApp.setActivationPolicy(.accessory); KeyTap.quiet = true; NotchController.showEverywhere = true; NotchController.pointer = { NSPoint(x: -9999, y: -9999) }
        Stats.shared.start(); Battery.shared.start(); NotchManager.shared.start()
        Thread.detachNewThread {
            func wait(_ s: Double) { Thread.sleep(forTimeInterval: s) }
            func main<T>(_ f: () -> T) -> T { DispatchQueue.main.sync(execute: f) }
            func spent() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
            final class Watch: NSObject { var at: [Double] = [], gap = 1.0 / 60; @objc func tick(_ l: CADisplayLink) { at.append(CACurrentMediaTime()); gap = l.targetTimestamp - l.timestamp } }
            wait(3)
            let c = main { Media.shared.apply(["title": "Test", "track": "t", "playing": true, "duration": 100.0]); if let v = ProcessInfo.processInfo.environment["ONSET_LENS"] { Prefs.shared.look.bend = v == "1" }; print("INFO clear glass", Lens.on); return NotchManager.shared.controllers[0] }
            let w = Watch(); main { c.panel.contentView!.displayLink(target: w, selector: #selector(Watch.tick(_:))).add(to: .main, forMode: .common) }; wait(1)
            func part(_ n: String, _ f: () -> Void) {
                let s0 = main { w.at = []; return islandSteps }, cpu = spent(), from = CACurrentMediaTime(); f()
                let used = spent() - cpu, busy = used / (CACurrentMediaTime() - from) * 100, (at, gap, steps) = main { (w.at, w.gap, islandSteps - s0) }
                let d = zip(at.dropFirst(), at).map(-), late = d.filter { $0 > gap * 1.5 }, lost = d.map { max(0, ($0 / gap).rounded() - 1) }.reduce(0, +)
                guard d.count > 20 else { print(String(format: "SKIP %@: the display is asleep, so there were no frames to count. %d steps at %.1f ms of work each", n, steps, used / Double(max(1, steps)) * 1000)); return }
                let share = 1 - lost / max(1, Double(d.count) + lost)
                SelfTest.check(n, share > 0.9, String(format: "%.0f of %.0f frames a second, %d late, slowest %.0f ms, %.0f%% of one core, drawn %.1f times for each frame", share / gap, 1 / gap, late.count, (d.max() ?? 0) * 1000, busy, Double(steps) / Double(d.count)))
            }
            func open(_ on: Bool, _ s: Double) { main { c.setOpen(on) }; wait(s) }
            main { c.rehearse() }; wait(6.5); SelfTest.check("getting the shelf ready leaves the notch as it was", main { !c.model.open && !c.model.warm }); wait(1)
            // From rest, as when someone comes back to it: the pointer arrives, then clicks.
            open(true, 0.7); open(false, 2)
            let ready = main { () -> Double in let a = CACurrentMediaTime(); c.prepare(); return CACurrentMediaTime() - a }; wait(0.15)
            let late = main { () -> Double in let a = CACurrentMediaTime(); c.setOpen(true); return CACurrentMediaTime() - a }; wait(0.8); open(false, 0.9)
            SelfTest.check("a click opens it at once", late < 0.05, String(format: "%.0f ms, after %.0f ms of getting ready while the pointer arrives", late * 1000, ready * 1000))
            for _ in 0..<2 { open(true, 0.7); open(false, 0.9) } // warm up
            // How soon it moves after being told to, and how soon it is there.
            for _ in 0..<2 {
                let t0 = main { () -> Double in islandTrace = []; let a = CACurrentMediaTime(); c.setOpen(true); return a }; wait(0.9)
                let l = main { () -> [(Double, CGFloat)] in let l = islandTrace ?? []; islandTrace = nil; return l }, top = l.indices.max { l[$0].1 < l[$1].1 } ?? 0, start = l[..<top].indices.min { l[$0].1 < l[$1].1 } ?? 0, low = l.isEmpty ? 0 : l[start].1, high = l.isEmpty ? 1 : l[top].1, at = { (k: CGFloat) in (l[min(start, l.count)...].first { $0.1 > low + (high - low) * k }?.0 ?? 9 + t0) - t0 }
                SelfTest.check("it moves as soon as it is told to", at(0.02) < 0.06 && at(0.9) < 0.42, String(format: "first movement after %.0f ms, half open after %.0f ms, nearly all after %.0f ms", at(0.02) * 1000, at(0.5) * 1000, at(0.9) * 1000)); open(false, 0.9)
            }
            part("opening and closing") { for _ in 0..<5 { open(true, 0.6); open(false, 0.6) } }
            part("turning back halfway") { for _ in 0..<8 { open(true, 0.14); open(false, 0.14) }; wait(0.6) }
            main { AirDesk.shared.show(c.screen.frame) }; wait(1); main { AirDesk.shared.pose([], out: false) }; wait(0.4)
            let crowd = [AirPerson(id: "a", name: "Sam Rivera", device: ""), AirPerson(id: "b", name: "Alex Chen", device: ""), AirPerson(id: "c", name: "MacBook Pro", device: "")]
            part("the AirDrop side") { for _ in 0..<4 { main { withAnimation(AirLayout.spring) { AirDesk.shared.pose(crowd, out: true) } }; wait(0.6); for p in crowd { main { AirDesk.shared.hover(.person(p.id), 1) }; wait(0.12) }; main { AirDesk.shared.hover(nil, 0); withAnimation(AirLayout.spring) { AirDesk.shared.pose(crowd, out: false) } }; wait(0.5) } }
            main { AirDesk.shared.hide() }; wait(1)
            part("alerts coming and going") {
                for (n, t) in Snapshots.alerts.prefix(8) {
                    let from = main { () -> Double in let l = w.at.last ?? 0; Activities.shared.present(t, for: 3); return l }; wait(0.5)
                    let b = main { w.at.filter { $0 >= from } }, m = zip(b.dropFirst(), b).map(-).max() ?? 0; if m > 0.04 { print(String(format: "INFO the %@ alert stalls for %.0f ms", n, m * 1000)) }
                }
                main { Activities.shared.dismiss() }; wait(0.5)
            }
            exit(SelfTest.failed == 0 ? 0 : 1)
        }
        NSApp.run(); exit(1)
    }
    /// Presses the button in the open notch, the way a mouse does.
    static func presses(_ c: NotchController, _ ck: (String, Bool, String) -> Void) {
        let w = c.panel, pump = Snapshots.pump, room = Island.openWidth - Island.pad * 2
        let h = NSHostingController(rootView: ShelfTab(room: TabPair.wide, notch: true)).sizeThatFits(in: CGSize(width: room, height: Island.page(.shelf))).height
        ck("the shelf fits in the notch", h <= Island.page(.shelf) + 0.5, "\(Int(ceil(h))) of \(Int(Island.page(.shelf)))")
        do {
            // The player in the notch, playing, paused and switched off.
            func shape() -> CGSize { c.model.shape }
            func song(_ on: Bool?) { Media.shared.apply(on.map { ["title": "A song with a rather long name that has to be cut", "artist": "Test", "track": "t", "playing": $0, "duration": 100.0] } ?? [:]); pump(0.7) }
            let had = Prefs.shared.showMedia; Prefs.shared.showMedia = true; defer { Prefs.shared.showMedia = had; song(nil) }
            song(true); let tall = NSHostingController(rootView: NowTab(room: TabPair.wide)).sizeThatFits(in: CGSize(width: room, height: Island.page(.now))).height
            ck("the player fits in the notch", tall <= Island.page(.now) + 0.5, "\(Int(ceil(tall))) of \(Int(Island.page(.now)))")
            // The tabs, pressed the way a mouse does. They sit at the top right.
            func press(_ i: CGFloat) {
                let at = NSPoint(x: w.frame.width / 2 + room / 2 - TabPair.wide + 3 + TabPair.each * (i + 0.5), y: w.frame.height - c.model.top - (c.model.real ? c.model.notch.height + 6 : Island.head) - Island.stripTop - Island.strip / 2), was = NotchController.pointer
                NotchController.pointer = { NSPoint(x: w.frame.minX + at.x, y: w.frame.minY + at.y) }
                for k in [NSEvent.EventType.leftMouseDown, .leftMouseUp] { if let e = NSEvent.mouseEvent(with: k, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: k == .leftMouseDown ? 1 : 0) { w.sendEvent(e) }; pump(0.06) }
                pump(0.6); NotchController.pointer = was
            }
            press(0); let first = c.model.front, high = shape().height; press(1); let second = c.model.front
            ck("a click on a tab turns to the player or the shelf, and the notch keeps its size", first == .now && second == .shelf && c.model.open && abs(high - shape().height) < 1, "\(first.rawValue), \(second.rawValue)")
            // Closed: the cover and the bars while it plays, plain black when it doesn't.
            let was = NotchController.pointer; NotchController.pointer = { NSPoint(x: -9999, y: -9999) }; c.setOpen(false); pump(0.8)
            let plays = shape().width; song(false); let still = shape().width; song(true); Prefs.shared.showMedia = false; pump(0.7); let off = shape().width; Prefs.shared.showMedia = true
            let room = c.model.real ? 80 : max(0, RestMusic.least - c.model.notch.width)
            ck("the resting notch makes room for music only while it plays", abs(plays - still - room) < 1 && abs(off - still) < 1, "\(Int(still)) at rest, \(Int(plays)) playing")
            c.model.settle(.shelf); song(true); c.setOpen(true, .shelf); pump(0.6); let asked = c.model.front; c.setOpen(false); pump(0.6)
            ck("files open the shelf even while music plays", asked == .shelf, "")
            song(nil); NotchController.pointer = was; c.open(); pump(0.8)
        }
        // A right click, on the notch itself and not on anything in it that has a menu of its own.
        let was = NotchController.pointer, there = NSPoint(x: w.frame.width / 2, y: w.frame.height - c.model.top - c.model.shape.height + 5); NotchController.pointer = { NSPoint(x: w.frame.minX + there.x, y: w.frame.minY + there.y) }; defer { NotchController.pointer = was }
        let e = NSEvent.mouseEvent(with: .rightMouseDown, location: there, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, m = w.contentView?.menu(for: e)
        ck("a right click on the notch offers to open Onset or quit it", m?.items.map(\.title) == ["Open Onset", "Quit Onset"] && m?.items.allSatisfy { $0.target === c && $0.action.map(c.responds(to:)) == true } == true, "\(m?.items.map(\.title) ?? [])")
        m?.performActionForItem(at: 0); pump(0.8); let up = MainWindow.shared.visible; ck("opening the app closes the notch", up && !c.model.open, "window \(up), notch open \(c.model.open)")
        MainWindow.shared.close(); pump(0.5); c.open(); pump(0.7); c.open(.timer); pump(0.8); ck("anything else opens on the Today page", MainWindow.shared.visible && MainWindow.shared.nav.page == .today && !c.model.open, ""); MainWindow.shared.close(); NSApp.setActivationPolicy(.accessory); pump(0.4); c.open(); pump(0.7); NotchController.pointer = was; c.mouseMoved(); pump(0.3)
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
        /// The island as it really is on this screen. The picture holds only Onset's own window.
        func pic(_ n: String) { if let d = SelfTest.pictures, let i = Snapshots.window(c.panel) { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: d.appendingPathComponent(n + ".png")) } }
        pic("live-rest"); ck("the island is centered and touches the top edge", c.model.real || (c.model.top == 0 && abs(c.panel.frame.midX - f.midX) < 0.6 && c.panel.frame.maxY == f.maxY))
        if SelfTest.pictures != nil { let e = Prefs.shared.look.ears; for s in [EarStyle.mini, .card] { Prefs.shared.look.ears = s; Activities.shared.present(.ears(name: "AirPods Pro", .airPods, EarPower(["device_batteryLevelLeft": "84%", "device_batteryLevelRight": "79%", "device_batteryLevelCase": "60%"]), connected: true)); pump(2.6); pic("live-ears-\(s.rawValue)"); Activities.shared.dismiss(); pump(0.6) }; Prefs.shared.look.ears = e }
        ck("notch panel on screen", onscreen(c.panel), "\(c.model.notch), shape \(c.model.shape)")
        ck("clicks pass through when the pointer is away", c.panel.ignoresMouseEvents)
        let rests = Prefs.shared.openOnHover; Prefs.shared.openOnHover = false; at = NSPoint(x: f.midX, y: f.maxY - 5); c.mouseMoved(); pump(0.8)
        ck("the pointer alone doesn't open it, and a click can reach it", !c.model.open && !c.panel.ignoresMouseEvents)
        Prefs.shared.openOnHover = true; c.mouseMoved(); pump(0.8); Prefs.shared.openOnHover = rests
        ck("hover opens it when that is switched on", c.model.open && !c.panel.ignoresMouseEvents, "\(c.model.shape)"); pic("live-open")
        presses(c, ck)
        // Nothing can be photographed on a locked screen, and no notch counts as seen there.
        let locked = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true; if locked { print("SKIP the glass over a white page: the screen is locked") }
        if LightMeter.ready, !locked { // a white sheet behind the open notch for a moment, then a black one
            let sheet = NSWindow(contentRect: NSRect(x: f.midX - 260, y: f.maxY - 330, width: 520, height: 330), styleMask: .borderless, backing: .buffered, defer: false)
            sheet.isReleasedWhenClosed = false; sheet.ignoresMouseEvents = true; sheet.level = NSWindow.Level(rawValue: c.panel.level.rawValue - 1); sheet.collectionBehavior = c.panel.collectionBehavior
            sheet.backgroundColor = .white; sheet.orderFrontRegardless(); pump(2.8); let white = c.model.bright; pic("live-white")
            sheet.backgroundColor = .black; sheet.display(); pump(2.8); let black = c.model.bright; sheet.orderOut(nil); pump(0.3)
            ck("the glass turns darker over a white page, and only there", white && !black && c.model.open, "white \(white), black \(black)")
        }
        at = NSPoint(x: f.midX, y: f.midY); c.mouseMoved(); pump(1)
        ck("leaving closes it", !c.model.open && c.panel.ignoresMouseEvents)
        ck("media bridge running", Media.shared.listening)
        if Media.shared.track == nil { print("SKIP media bridge track: nothing is playing") } else { ck("media bridge", Media.shared.track != nil, "track found \(Media.shared.track != nil), art \(Media.shared.art != nil)") }
        if Hush.on { print("SKIP volume set: tests never touch the volume") } else if let v = Volume.shared.level { ck("volume read and set (unchanged)", Volume.shared.set(v), "\(v)") } else { print("SKIP volume: output has no volume control") }
        var x: Float = 0
        if Effects.virtual { print("SKIP brightness read: a virtual Mac has no built-in display") } else { ck("brightness read", KeyTap.builtInDisplay.map { onset_display_get($0, &x) } ?? false, "\(x)") }
        let was = Switches.micIsMuted(); Switches.shared.setMic(was); ck("microphone switch (unchanged)", Switches.micIsMuted() == was, "muted \(was)")
        let d = onset_dark_get(); onset_dark_set(d); ck("dark mode switch (unchanged)", onset_dark_get() == d, "dark \(d)")
        Battery.shared.loadDetails(); pump(0.1); let b = Battery.shared; if Effects.virtual { print("SKIP battery details: a virtual Mac has no battery") } else { ck("battery details", b.present && b.percent > 0, "\(b.percent)%, \(b.status), \(b.watts ?? 0) W, health \(b.health ?? 0), cycles \(b.cycles ?? 0)") }
        Activities.shared.present(.message(Note(app: "Test", bundle: nil, title: "Hi", body: "There"))); pump(0.6); ck("a message leaves the notch as it is", c.model.shape.height < c.model.notch.height + 4, "\(c.model.shape)")
        Activities.shared.dismiss(); pump(0.3)
        let bar = Prefs.shared.bar; Prefs.shared.bar.on = true; Backdrops.shared.start(); pump(0.4)
        // Moving between desktops takes a moment, so it waits until the screen and the layer agree.
        // In full screen a window reaches the top edge, where the menu bar would be. Chrome splits its own into strips, so it needn't fill the screen.
        func fills() -> Bool { let wide = NSScreen.screens.first?.frame.width ?? 0; return (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []).contains { w in
            guard w[kCGWindowLayer as String] as? Int == 0, let r = (w[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { return false }; return r.minY == 0 && r.width == wide && r.height > 30 } }
        func layered(_ full: Bool) -> Bool { Backdrops.shared.windows.first.map { full ? !onscreen($0) : onscreen($0) && $0.level.rawValue < NSWindow.Level.mainMenu.rawValue && $0.ignoresMouseEvents } ?? false }
        var full = fills(), tries = 0; while !layered(full), tries < 16 { pump(0.25); full = fills(); tries += 1 }
        let what = "\(Backdrops.shared.windows.count) layers, on screen \(Backdrops.shared.windows.first.map(onscreen) ?? false), full screen \(full), in front \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing")"
        if full { print("SKIP menu bar layer behind the menu bar: a full-screen app hides the menu bar"); ck("menu bar layer stays away from a full-screen app", layered(true), what) } else { ck("menu bar layer sits behind the menu bar", layered(false), what) }; Prefs.shared.bar = bar; pump(0.2); ck("menu bar layer goes away", Backdrops.shared.windows.isEmpty || bar.on)
        Launcher.shared.start(); pump(1.2); ck("launcher finds apps", Launcher.shared.apps.count > 10, "\(Launcher.shared.apps.count)"); let style = Prefs.shared.launch
        do {
            let l = Launcher.shared; Prefs.shared.launch.on = true; Prefs.shared.launch.wheel = true; Prefs.shared.launch.ring = ["com.apple.Notes", "com.apple.calculator", "com.apple.Chess"]; let front = NSWorkspace.shared.frontmostApplication; l.show(); pump(0.6)
            ck("app wheel opens with only the chosen apps", l.panel.map(onscreen) ?? false && l.ringApps.map(\.file) == ["Notes", "Calculator", "Chess"], "\(l.ringApps.map(\.file))"); ck("app wheel leaves the app in front alone", NSWorkspace.shared.frontmostApplication == front)
            l.aim(CGPoint(x: 0, y: 104)); let a = l.cursor; l.aim(CGPoint(x: 90, y: -52)); let b = l.cursor; l.aim(.zero); ck("app wheel follows the pointer", a == 0 && b == 1 && l.cursor == nil)
            l.wheelKey(8, "c"); let c = l.cursor; l.wheelKey(8, "c"); let d = l.cursor; l.wheelKey(124, ""); ck("letters and arrows move around the wheel", c == 1 && d == 2 && l.cursor == 0)
            l.aim(.zero); l.choose(); ck("clicking the middle closes the wheel", !l.visible)
            Prefs.shared.launch.wheel = false
        }
        Launcher.shared.show(); pump(0.6); ck("launcher opens", Launcher.shared.panel.map(onscreen) ?? false)
        Launcher.shared.query = "notes"; ck("launcher search finds Notes", Launcher.shared.results.first?.file == "Notes"); Launcher.shared.back(); ck("Escape clears the search first", Launcher.shared.visible && Launcher.shared.query.isEmpty); Launcher.shared.back(); ck("Escape then closes it", !Launcher.shared.visible); Prefs.shared.launch = style
        // The wheel, with files on a private board and a made-up pointer, so nothing real is dragged.
        let board = NSPasteboard(name: .init("onset-check-\(getpid())")), photo = URL(fileURLWithPath: "/tmp/photo.png"); board.clearContents(); board.writeObjects([photo as NSURL]); let wheel = Prefs.shared.convert.wheel; Prefs.shared.convert.wheel = true
        let mid = NSPoint(x: f.midX, y: f.midY); var hand = mid; Wheel.pointer = { hand }; Wheel.board = { board }
        Wheel.shared.dragged(.shift); pump(0.8)
        if let w = Wheel.shared.panel {
            let home = w.frame, n = max(1, Wheel.shared.choices.count), edge = 2 * Double.pi / Double(n) / 2
            // The ring between middle and slices, the gap between two slices, just past the edge, and a corner: all were holes.
            let holes = [CGPoint(x: 0, y: 55), CGPoint(x: sin(edge) * 110, y: cos(edge) * 110), CGPoint(x: 165, y: 0), CGPoint(x: 160, y: 160), CGPoint(x: 0, y: -190)]
            let lost = holes.filter { NSWindow.windowNumber(at: NSPoint(x: mid.x + $0.x, y: mid.y + $0.y), belowWindowWithWindowNumber: 0) != w.windowNumber }
            // While the Mac is locked, macOS lays its own window over everything, so there is nothing to learn here.
            if (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true { print("SKIP wheel has no holes a file can fall through: the Mac is locked") }
            else { ck("wheel has no holes a file can fall through", lost.isEmpty, "\(lost)") }
            for a in stride(from: 0.0, to: 2 * .pi, by: 0.1) { hand = NSPoint(x: mid.x + sin(a) * 180, y: mid.y + cos(a) * 180); Wheel.shared.dragged(.shift) }
            ck("wheel stays put while files go around it", Wheel.shared.panel === w && w.frame == home)
        } else { ck("wheel opens", false) }
        hand = NSPoint(x: mid.x + 320, y: mid.y); Wheel.shared.dragged(.shift); let away = !Wheel.shared.visible; Wheel.shared.dragged(.shift); ck("wheel closes when files are taken away, and stays closed", away && !Wheel.shared.visible)
        Wheel.shared.dragged([]); Wheel.shared.dragged(.shift); ck("pressing the key again brings it back", Wheel.shared.visible); Wheel.shared.reset(); board.releaseGlobally(); Prefs.shared.convert.wheel = wheel; Wheel.pointer = { NSEvent.mouseLocation }; Wheel.board = { NSPasteboard(name: .drag) }
        Outputs.shared.refresh(); pump(0.6); print("INFO outputs \(Outputs.shared.list.map(\.name)), launcher shortcut taken \(Launcher.shared.shortcutFailed), real glass \(Glass.native != nil)")
        NotchManager.shared.locked(); pump(0.6)
        ck("lock layer accepts the notch", onscreen(c.panel))
        c.setOpen(true); ck("cannot be opened while locked", !c.model.open)
        Activities.shared.present(.device(name: "Private", symbol: "x", battery: nil, connected: true)); pump(0.2)
        ck("device names hidden while locked", Activities.shared.current?.kind != "device")
        Activities.shared.present(.message(Note(app: "P", bundle: nil, title: "P", body: "P"))); pump(0.2); ck("messages hidden while locked", Activities.shared.current?.kind != "message")
        print("INFO unlocking"); NotchManager.shared.unlocked(); pump(0.6)
        ck("returns after unlock", onscreen(NotchManager.shared.controllers[0].panel) && !Activities.shared.locked)
        let sees = Herald.shared.seen; let under = { !NotchManager.shared.controllers[0].panel.occlusionState.contains(.visible) }, usual = Herald.shared.seen
        // On a locked screen, or right under the notch of the Onset that is installed, this one can't be seen, and then it rightly says nothing.
        print("INFO this notch is covered by another window: \(under())"); Herald.shared.seen = { if under() { return true }; return usual() }; defer { Herald.shared.seen = sees }
        var missing: [String] = [], quiet = true; let shape = NotchManager.shared.controllers[0].model.shape
        for (n, t) in Snapshots.alerts { print("INFO showing the \(n) alert"); Herald.shared.away(); pump(0.4); Activities.shared.present(t, for: 2); pump(0.5); if Activities.shared.current?.kind != t.kind { missing.append(n) }; let same = NotchManager.shared.controllers[0].model.shape == shape; if same == Herald.fits(t) { quiet = false; print("INFO the \(n) alert has the wrong size") } }
        Activities.shared.dismiss(); pump(2.4) // the last card goes by itself after its two seconds
        ck("the notch shows messages and devices, and stays quiet through every other alert", quiet); ck("the card is gone afterwards", Herald.shared.card == nil && NotchManager.shared.controllers[0].model.shape == shape); ck("every alert comes and goes", missing.isEmpty && Activities.shared.current == nil && onscreen(NotchManager.shared.controllers[0].panel), missing.joined(separator: " "))
        // Several models drawing at once, replaced over and over, as when headphones reconnect.
        print("INFO spinning many models"); let stage = NSWindow(contentRect: NSRect(x: 40, y: 40, width: 400, height: 80), styleMask: .borderless, backing: .buffered, defer: false); stage.isReleasedWhenClosed = false; stage.orderFrontRegardless()
        for i in 0..<30 { stage.contentView = NSHostingView(rootView: HStack { ForEach(0..<4, id: \.self) { n in EarSpin(kind: EarKind.allCases[(i + n / 2) % EarKind.allCases.count]).frame(width: 66, height: 66) } }); pump(0.25) }
        stage.contentView = nil; stage.close(); ck("many models spin at once", true)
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

/// `Onset --tools-check` switches every optional tool on and off and opens its windows. It puts this Mac's settings back when it ends.
enum ToolsCheck {
    static func run() -> Bool {
        let t = Tools.shared, before = t.on, pump = Snapshots.pump; var bad = 0; NSApp.setActivationPolicy(.accessory); KeyTap.quiet = true
        func check(_ n: String, _ ok: Bool) { print(ok ? "PASS" : "FAIL", n); fflush(stdout); if !ok { bad += 1 } }
        Stats.shared.start(); Battery.shared.start(); NotchManager.shared.start(); t.begin(); pump(1)
        for f in Feat.allCases { print("INFO", f.rawValue); fflush(stdout); t.set(f, false); pump(0.05); t.set(f, true); pump(0.25); let on = t.has(f); t.set(f, false); pump(0.1); check("\(f.rawValue) turns on and off", on && !t.has(f)) }
        for f in Feat.allCases { t.set(f, true) }; pump(3); check("every tool runs together", t.on.count == Feat.allCases.count)
        func window(_ n: String, _ open: () -> Void, _ close: () -> Void) { let c = NSApp.windows.filter(\.isVisible).count; open(); pump(0.6); let o = NSApp.windows.filter(\.isVisible).count; close(); pump(0.4); check("\(n) opens and closes", o > c && NSApp.windows.filter(\.isVisible).count <= c) }
        window("command bar", { CommandBar.shared.toggle() }, { CommandBar.shared.toggle() }); window("clipboard window", { ClipWindow.shared.toggle() }, { ClipWindow.shared.toggle() })
        CommandBar.shared.show(); for (q, a) in [("2+3*4", "14"), ("10 km in mi", "6.2"), ("safari", "Safari"), ("dark", "Switch light and dark")] { CommandBar.shared.query = q; pump(0.8); check("command bar answers \(q)", CommandBar.shared.list.first?.title.hasPrefix(a) == true || CommandBar.shared.list.contains { $0.title == a }) }; CommandBar.shared.hide()
        let snap = t.file(); check("settings survive a round trip", t.load(snap) && t.file() == snap)
        for f in Feat.allCases { t.set(f, before.contains(f)) }; t.end(); pump(0.5); print(bad == 0 ? "ALL PASS" : "\(bad) FAILED"); return bad == 0
    }
}

/// Sound, weather, the tour, timers, gestures and the search in Onset's window. Nothing here touches this Mac's settings or shelf.
extension SelfTest {
    private static func songs(_ base: URL, _ now: Date) {
        let l = Lyric.parse("[offset:+500]\n[00:10.50]<00:10.50>Hold <00:11.00>the <00:11.50>line\n[00:20.00]Plain one here\n[00:30.00][00:40.00]<00:30.00>Again\n")
        check("lyrics know single words", l.count == 4 && l[0].at == 10 && l[0].text == "Hold the line" && l[0].words.map(\.at) == [10, 10.5, 11] && l[1].text == "Plain one here" && l[1].words.isEmpty && l[2].text == "Again" && l[2].words.isEmpty, "\(l)")
        check("words light up on time", l[0].sung(9, next: 20) == 0 && l[0].sung(10.6, next: 20) == 9 && l[0].sung(12, next: 20) == 13 && l[1].sung(19.4, next: 30) == 0 && l[1].sung(20.5, next: 30) == 5 && l[1].sung(29, next: 30) == 14)
        check("a lyric file is matched to its song", LyricFiles.pick(["Other - Song.lrc", "The Band - My Song (Live).lrc", "The Band - My Song.lrc", "My Song.lrc"], title: "My Song (feat. Someone)", artist: "The Band") == 2 && LyricFiles.pick(["My Song.lrc", "x.lrc"], title: "My Song - Remastered 2011", artist: "Whoever") == 0 && LyricFiles.pick(["Unrelated.lrc"], title: "My Song", artist: "The Band") == nil)
        let d = base.appendingPathComponent("words"), u = base.appendingPathComponent("download.lrc"), t = Media.Track(key: "1", title: "Café / Night", artist: "Ana", album: "", bundle: "")
        try? Data("[00:01.00]Hello".utf8).write(to: u); let n = LyricFiles.add([u], to: d, song: t); check("your own lyrics are kept and found", n == 1 && FileManager.default.fileExists(atPath: d.appendingPathComponent("Ana - Café - Night.lrc").path) && LyricFiles.find(t, in: d)?.first?.text == "Hello" && FileManager.default.fileExists(atPath: u.path))
        try? Data("not lyrics".utf8).write(to: u); check("a file with no timed words is refused", LyricFiles.add([u], to: d, song: nil) == 0)
        let q = UpNext.read("true\n5\tA song\tSomeone\n6\tAnother\t\nbroken\n"); check("what's next is read", q.shuffled && q.songs == [.init(id: 5, title: "A song", artist: "Someone"), .init(id: 6, title: "Another", artist: "")]); check("only Apple Music has a list of what's next", UpNext.can("com.apple.Music") && !UpNext.can("com.spotify.client") && !UpNext.can(nil))
        // The forecast
        let h = now.timeIntervalSince1970, o: [String: Any] = ["current": ["temperature_2m": 18.4, "weather_code": 2, "is_day": 1, "apparent_temperature": 16.5, "wind_speed_10m": 20, "uv_index": 6.4], "hourly": ["time": [h + 3600], "temperature_2m": [19], "weather_code": [0], "is_day": [1]], "daily": ["time": [h, h + 86400], "temperature_2m_max": [21, 22], "temperature_2m_min": [10, 11], "sunrise": [h - 100, h], "sunset": [h + 100, h], "weather_code": [2, 61], "precipitation_probability_max": [35, 80]]]
        let r = Weather.read(o, now: now); check("the forecast has UV, rain, wind and days", r?.uv == 6.4 && r?.rain == 35 && r?.wind == 20 && r?.feels == 16.5 && r?.days.count == 2 && r?.days.last?.code == 61); check("the sun and wind are put into words", Weather.sun(2.4) == "UV low" && Weather.sun(6.4) == "UV high" && Weather.sun(12) == "UV extreme" && Weather.speed(16.09, .us) == "10 mph" && Weather.speed(16.09, .metric) == "16 km/h")
        // Keep awake
        check("time left awake reads right", Awake.left(now + 1799, now) == "30 min" && Awake.left(now + 7200, now) == "2 h" && Awake.left(now + 5000, now) == "1 h 24 min" && Awake.left(now + 1, now) == "1 min")
    }
    static func living(_ base: URL) {
        let fm = FileManager.default, now = Date(timeIntervalSince1970: 1_800_000_000)

        // Equalizer
        check("a flat equalizer changes nothing", [60.0, 300, 1000, 4000, 12000].allSatisfy { abs(Equalizer.response(Equalizer.flat, at: $0)) < 0.01 })
        check("the deep slider only lifts the deep end", Equalizer.response([6, 0, 0, 0, 0], at: 40) > 4.5 && abs(Equalizer.response([6, 0, 0, 0, 0], at: 6000)) < 0.3)
        let e = Equalizer(); e.set([0, 0, 6, 0, 0], rate: 48000); var top: Float = 0
        for i in 0..<9600 { let y = e.run(Float(sin(2 * .pi * 1000 * Double(i) / 48000)) * 0.25, 0); if i > 4800 { top = max(top, abs(y)) } }
        check("sound follows the drawn curve", abs(Double(top) / 0.25 - pow(10, 6.0 / 20)) < 0.06, String(format: "%.2f times louder", top / 0.25))
        let old = Saved.merge(Data(#"{"apps":{"a":{"volume":0.5,"output":"","pinned":false,"hidden":false}}}"#.utf8), SoundPrefs()); check("app volumes saved before the equalizer are kept", old.apps["a"]?.volume == 0.5 && old.apps["a"]?.tone == nil)

        // Weather
        let t = now.timeIntervalSince1970
        let sky: [String: Any] = ["current": ["temperature_2m": 18.4, "weather_code": 2, "is_day": 1], "hourly": ["time": [t - 1800, t + 1800, t + 5400], "temperature_2m": [17, 18, 19], "weather_code": [0, 3, 61], "is_day": [1, 1, 0]],
                                  "daily": ["temperature_2m_max": [21.5, 20], "temperature_2m_min": [11, 10], "sunrise": [t - 21600, t], "sunset": [t + 21600, t]]]
        let r = Weather.read(sky, now: now); check("reads a forecast and leaves out hours that have passed", r?.hours.map(\.code) == [3, 61] && r?.high == 21.5 && r?.day == true)
        check("the sun is halfway at midday and gone at night", r.map { abs((Weather.along($0, now) ?? 0) - 0.5) < 0.001 && Weather.along($0, now.addingTimeInterval(30000)) == nil } ?? false)
        check("a damaged forecast is refused", Weather.read(["current": ["temperature_2m": "warm"]], now: now) == nil && Weather.read([:], now: now) == nil)
        check("finds towns", Weather.places(["results": [["name": "Springfield", "latitude": 39.8, "longitude": -89.6, "admin1": "Illinois", "country": "United States"], ["name": "Broken"]]]).map(\.region) == ["Illinois, United States"])
        check("every kind of weather has a picture", (0...99).allSatisfy { c in [true, false].allSatisfy { NSImage(systemSymbolName: Weather.symbol(c, day: $0), accessibilityDescription: nil) != nil } })

        // The tour
        let store = UserDefaults(suiteName: "app.cove.devcheck.tour")!; store.removePersistentDomain(forName: "app.cove.devcheck.tour"); defer { store.removePersistentDomain(forName: "app.cove.devcheck.tour") }
        let tour = Tour(store); tour.needed = { [.accessibility, .calendar] }; tour.begin(); var seen: [String] = []; while let s = tour.step, seen.count < 20 { seen.append(s.key); tour.next() }
        check("the tour asks only for what was chosen, then ends", seen == ["hello", "look", "features", "mind", "permit.accessibility", "permit.calendar", "swipe", "click", "ready"] && tour.step == nil, seen.joined(separator: " "))
        check("finishing it is remembered", store.bool(forKey: "welcomed") && store.string(forKey: "tour.at") == nil)
        tour.begin(); tour.next(); tour.next(); tour.next(); tour.next(); tour.next(); let again = Tour(store); again.needed = tour.needed
        check("opening the app again returns to the same step", again.resume() && again.step?.key == "permit.calendar", again.step?.key ?? "none")
        again.back(); check("back goes to the permission before", again.step == .permit(.accessibility)); again.back(); check("and then to the question about an AI", again.step == .mind); again.back(); check("and then to the features", again.step == .features); again.end()
        tour.begin(); tour.back(); check("the tour can't go back past its start", tour.step == .hello)

        workshop(base)

        // Cleaning when something can't be moved, and never through a link
        do {
            let home = base.appendingPathComponent("stuck"), caches = home.appendingPathComponent("Library/Caches"), docs = home.appendingPathComponent("Documents"), bin = home.appendingPathComponent("bin"); for u in [caches.appendingPathComponent("org.sample.Busy"), docs, bin] { try! fm.createDirectory(at: u, withIntermediateDirectories: true) }
            try! Data(repeating: 1, count: 9000).write(to: caches.appendingPathComponent("org.sample.Busy/a.bin")); try! Data(repeating: 1, count: 9000).write(to: docs.appendingPathComponent("precious.txt")); try! fm.createSymbolicLink(at: caches.appendingPathComponent("org.sample.Link"), withDestinationURL: docs)
            var e = CleanEngine(home: home, running: []); e.protectedFolders = false; e.trash = { u in if u.lastPathComponent.hasPrefix("org.sample") { throw CocoaError(.fileWriteNoPermission) }; try fm.moveItem(at: u, to: bin.appendingPathComponent(UUID().uuidString)) }
            let items = ["org.sample.Busy", "org.sample.Link"].map { CleanItem(url: caches.appendingPathComponent($0), name: $0, note: nil, root: caches, size: 9000, on: true) }, r = e.clean([CleanCategory(id: "caches", title: "", symbol: "", blurb: "", disposal: .trash, items: items)])
            check("a folder that can't be moved is emptied, and links are never followed", !fm.fileExists(atPath: caches.appendingPathComponent("org.sample.Busy/a.bin").path) && fm.fileExists(atPath: docs.appendingPathComponent("precious.txt").path) && r.trashed > 0, "\(r)")
        }
        // A cover in front of the clock
        let big = LockPlan.numbers(CGSize(width: 1512, height: 982)); check("the clock is found on a cover that fills the screen", big.minX > 0.3 && big.maxX < 0.7 && abs(big.midX - 0.5) < 0.001 && big.minY > 0.2 && big.maxY < 0.5, "\(big)")
        check("a cover may overlap the clock, never hide it", Standout.fits(0.2) && !Standout.fits(0.5) && !Standout.fits(0))

        // Timers
        let w = Stopwatch(); w.toggle(now); w.lap(now + 10); w.lap(now + 25); w.toggle(now + 30)
        check("the stopwatch keeps time and laps", w.time(now + 90) == 30 && w.laps == [15, 10] && !w.running && w.active); w.toggle(now + 100); check("the stopwatch carries on after a pause", w.time(now + 105) == 35); w.reset(); check("the stopwatch clears", !w.active && w.laps.isEmpty)
        check("clocks read right", Stopwatch.clock(65) == "1:05" && Stopwatch.clock(3725) == "1:02:05" && Stopwatch.clock(5.27, tenths: true) == "0:05.2")
        Countdown.shared.start(60); Stopwatch.shared.toggle(); let going = Live.now; Activities.shared.locked = true; let hidden = Live.now; Activities.shared.locked = false; Countdown.shared.cancel(); Stopwatch.shared.reset()
        check("the most pressing activity leads", Array(going.prefix(2)) == [.timer, .stopwatch], going.map(\.rawValue).joined(separator: " ")); check("activities stay private while locked", !hidden.contains { $0 != .music })
        check("a short timer shows minutes, then seconds", LiveDrop.short(601) == "11" && LiveDrop.short(60) == "60" && LiveDrop.short(4.2) == "5")

        // Lyrics and the Lock Screen
        check("a sung line fills by the next one", Lyric(at: 10, text: "Every window turned").sung(10, next: 14) == 0 && Lyric(at: 10, text: "Every window turned").sung(14, next: 14) == 19 && (6...14).contains(Lyric(at: 10, text: "Every window turned").sung(12, next: 14)))
        check("the Lock Screen fits small and large displays", LockPlan.scale(1117) == 1 && LockPlan.scale(500) == 0.62 && LockPlan.scale(2880) == 1.3)
        check("the Lock Screen's parts stay above the password field", LockPlan.top > LockPlan.clock + 150 && [true, false].allSatisfy { let b = LockPlan.box(big: $0); return b.y + b.height + 20 < 1117 * LockPlan.reach })
        for z in [CGSize(width: 1280, height: 800), CGSize(width: 1512, height: 982), CGSize(width: 1536, height: 960), CGSize(width: 1792, height: 1120), CGSize(width: 2560, height: 1440)] { let k = LockPlan.scale(z.height), c = LockPlan.stage(z, words: true), w = LockPlan.aside(z); check("the dark stage has the cover at the left and the words at the right at \(Int(z.width)) points", c.minX >= 40 * k - 0.5 && c.midX < z.width / 2 && c.minY > (LockPlan.clock + 150) * k && c.maxY < z.height * LockPlan.reach && w.minX > c.maxX + 40 * k && w.maxX < z.width && w.width > 300, "\(c) \(w)") }
        do { let d = UserDefaults(suiteName: "app.cove.devcheck.lock")!; defer { d.removePersistentDomain(forName: "app.cove.devcheck.lock") }; d.set(Data(#"{"fill":true,"words":false}"#.utf8), forKey: "lock"); let a = LockPrefs.saved(d); d.set(Data(#"{"fill":false,"under":true}"#.utf8), forKey: "lock"); let b = LockPrefs.saved(d); check("a Lock Screen from an older version keeps its choice", a.mode == .photo && !a.words && b.mode == .cover) }
        for z in [CGSize(width: 1280, height: 800), CGSize(width: 1536, height: 960), CGSize(width: 2560, height: 1440)] { let k = LockPlan.scale(z.height), w = LockPlan.under(z, big: true); check("the words fit between the cover and the player at \(Int(z.width))", w.minY >= (LockPlan.top + LockPlan.less) * k - 0.5 && w.maxY <= LockPlan.player * k && abs(w.midX - z.width / 2) < 0.5, "\(w)") }
        check("the words show the line before and many after", SungColumn.span(5, 40) == 4..<14 && SungColumn.span(nil, 3) == 0..<3 && SungColumn.span(39, 40) == 38..<40)

        songs(base, now)

        // Corners, gestures and room for menus
        let pulls = stride(from: CGFloat(0), through: 400, by: 20).map { NotchController.give($0, open: false) }
        check("the notch gives under the fingers, less and less", pulls.first == 0 && zip(pulls, pulls.dropFirst()).allSatisfy { $0 < $1 } && pulls.last! < 22 && NotchController.give(-50, open: false) == 0 && NotchController.give(-50, open: true) < 0)
        check("menus and icons are measured on the tighter side", MenuRoom.room([10...200, 1000...1300], mid: 700, half: 95) == 205 && MenuRoom.room([10...640], mid: 700, half: 95) == 0 && MenuRoom.room([], mid: 700, half: 95) > 5000)
        let box = CGRect(x: 0, y: 0, width: 90, height: 26), near = Droplet(gap: 2, size: 26).path(in: box), far = Droplet(gap: 6, size: 26).path(in: box), between = CGPoint(x: Droplet.lead + 1, y: 13)
        check("the drop holds on, then lets go", near.contains(between) && !far.contains(CGPoint(x: Droplet.lead + 3, y: 13)) && far.contains(CGPoint(x: Droplet.lead + 6 + 13, y: 13)))
        check("following one player ignores the others", Media.follows("com.spotify.client", only: "") && Media.follows("com.spotify.client", only: "com.spotify.client") && !Media.follows("com.apple.Safari", only: "com.spotify.client"))

        // The window
        let placed = Page.places.flatMap(\.pages); check("every page is in the sidebar once", Set(placed) == Set(Page.allCases) && placed.count == Page.allCases.count)
        check("every page has a picture", Page.allCases.allSatisfy { NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) != nil } && NotchModel.Tab.allCases.allSatisfy { NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) != nil && !$0.title.isEmpty })
        let lost = Page.allCases.filter { p in Spot.find(p.title).first.map { $0.page != p || $0.title != p.title } ?? true }; check("search finds every page by name", lost.isEmpty, lost.map(\.title).joined(separator: ", "))
        check("search finds settings by other words", Spot.find("spotify").first?.page == .music && Spot.find("pomodoro").first?.page == .settings && Spot.find("bass").first?.page == .music && Spot.find("celsius").contains { $0.page == .settings } && Spot.find("qzxv").isEmpty)
        check("search finds every tool", Feat.allCases.allSatisfy { f in Spot.find(f.title).contains { $0.feat == f || $0.title == f.title } }, Feat.allCases.filter { f in !Spot.find(f.title).contains { $0.feat == f || $0.title == f.title } }.map(\.title).joined(separator: ", ")); check("no two search results are the same", Set(Spot.all.map(\.id)).count == Spot.all.count)

        // One zip of what is on the shelf
        let d = base.appendingPathComponent("zips"), a = d.appendingPathComponent("one/note.txt"), b = d.appendingPathComponent("two/note.txt"), out = d.appendingPathComponent("out")
        for u in [a, b] { try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try! Data(u.path.utf8).write(to: u) }; try! fm.createDirectory(at: out, withIntermediateDirectories: true)
        let z = Shelf.pack([a, b], into: out), names = z.map { String(decoding: Onset.run("/usr/bin/zipinfo", ["-1", $0.path]).out, as: UTF8.self) } ?? "", z2 = Shelf.pack([a, b], into: out)
        check("the shelf zips everything, even two files with one name", names.contains("note.txt") && names.contains("note 2.txt") && z?.lastPathComponent == "Files.zip" && z2 != nil && z2 != z, names.replacingOccurrences(of: "\n", with: " "))
        check("zipping leaves the files alone", fm.fileExists(atPath: a.path) && fm.fileExists(atPath: b.path))
    }

    /// Scripts, chat downloads, zooming on clicks, sound without a picture and words on pictures.
    static func workshop(_ base: URL) {
        let fm = FileManager.default, d = base.appendingPathComponent("workshop"); try! fm.createDirectory(at: d, withIntermediateDirectories: true)
        func file(_ n: String, _ s: String) -> URL { let u = d.appendingPathComponent(n); try? fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try! Data(s.utf8).write(to: u); return u }
        // Scripts
        let hi = file("say-hello_there.sh", "echo 'first line'; echo second"), bad = file("broken.zsh", "echo no >&2; exit 3"), note = file("notes.txt", "hello"); _ = file(".hidden.sh", "echo x"); _ = file("add.applescript", "return 20 + 22")
        check("scripts are found and named", Set(Scripts.all(in: d).map(\.lastPathComponent)) == ["say-hello_there.sh", "broken.zsh", "add.applescript"] && Scripts.name(hi) == "Say hello there" && Scripts.command(note) == nil)
        let a = Scripts.result(hi), b = Scripts.result(bad), c = Scripts.result(d.appendingPathComponent("add.applescript")); check("a script runs and says what happened", a.ok && a.line == "first line" && a.all == "first line\nsecond" && !b.ok && b.line == "no" && c.line == "42", "\(a.line), \(b.line), \(c.line)")
        // Chat downloads
        check("downloads are matched to the chat app they came from", ChatFiles.app(agent: "WhatsApp", bundle: "net.whatsapp.WhatsApp") == "WhatsApp" && ChatFiles.app(agent: "Slack", bundle: nil) == "Slack" && ChatFiles.app(agent: "Messages", bundle: "com.apple.MobileSMS") == "Messages" && ChatFiles.app(agent: "Safari", bundle: "com.apple.Safari") == nil && ChatFiles.app(agent: nil, bundle: nil, folder: "Telegram Desktop") == "Telegram" && ChatFiles.app(agent: nil, bundle: nil) == nil)
        let dl = d.appendingPathComponent("dl"); for (n, who) in [("cat.jpg", "WhatsApp"), ("plan.pdf", "Slack"), ("book.pdf", "Safari")] { var u = file("dl/" + n, n), v = URLResourceValues(); v.quarantineProperties = [kLSQuarantineAgentNameKey as String: who]; try? u.setResourceValues(v) }; _ = file("dl/Telegram Desktop/song.mp3", "x")
        let found = ChatFiles.find(in: dl), n = ChatFiles.sort(in: dl); check("chat downloads are sorted, and everything else stays", Set(found.map(\.app)) == ["WhatsApp", "Slack", "Telegram"] && n == 3 && fm.fileExists(atPath: dl.appendingPathComponent("From chats/WhatsApp/cat.jpg").path) && fm.fileExists(atPath: dl.appendingPathComponent("book.pdf").path), "\(found.map(\.app))")
        // Zoom on clicks
        let k = [AutoZoom.Click(at: 2, x: 0.9, y: 0.9), .init(at: 3, x: 0.2, y: 0.5), .init(at: 9, x: 0.5, y: 0.5)], g = AutoZoom.groups(k), at = { AutoZoom.look($0, g) }
        check("the picture moves in on clicks and back out", g.map(\.count) == [2, 1] && at(0) == .init() && at(2).scale > 1.79 && at(4).scale > 1.79 && abs(at(3).x - 0.2778) < 0.001 && at(6) == .init() && at(9.2).scale > 1.79, "\(at(2)) \(at(3))")
        var last = at(0), jump = 0.0; for i in 1...720 { let l = at(Double(i) / 60); jump = max(jump, abs(l.scale - last.scale), abs(l.x - last.x), abs(l.y - last.y)); last = l; let e = 0.5 / l.scale; if l.x < e - 1e-9 || l.x > 1 - e + 1e-9 { jump = 9 } }; check("it moves smoothly and never past the edge", jump < 0.07, String(format: "%.3f a frame at most", jump))
        let film = d.appendingPathComponent("clip.mp4"), zoomed = d.appendingPathComponent("zoomed.mp4"); check("a test movie is made", movie(film))
        var ok = false, done = false; Task { ok = await AutoZoom.export(film, [.init(at: 0.7, x: 0.75, y: 0.25)], CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1)), to: zoomed); done = true }; let end = Date() + 25; while !done, Date() < end { Snapshots.pump(0.05) }
        func color(_ u: URL, _ t: Double, _ x: Double, _ y: Double) -> [Double] { let i = AVAssetImageGenerator(asset: AVURLAsset(url: u)); i.requestedTimeToleranceBefore = .zero; i.requestedTimeToleranceAfter = .zero; guard let p = try? i.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil), let c = NSBitmapImageRep(cgImage: p).colorAt(x: Int(Double(p.width) * x), y: Int(Double(p.height) * y)) else { return [] }; return [c.redComponent, c.greenComponent, c.blueComponent] }
        // The top right quarter of the movie is red. Zoomed in on it, red reaches past the middle.
        let before = color(zoomed, 0.05, 0.42, 0.55), during = color(zoomed, 1.2, 0.42, 0.55); check("a zoomed copy shows the spot that was clicked, larger", ok && before.count == 3 && before[2] > 0.5 && before[0] < 0.4 && during.count == 3 && during[0] > 0.6 && during[2] < 0.4, "\(before.map { Int($0 * 100) }) \(during.map { Int($0 * 100) })")
        // Sound without a picture. The samples are made up and only ever go into the file.
        let take = SoundTake(), sound = d.appendingPathComponent("sound.m4a"); var saved: URL?; do { try take.open(sound, mac: true, mic: true) } catch { check("a sound file opens", false, "\(error)") }
        for i in 0..<100 { if let s = tone(i, 2) { take.write(s, voice: false) }; if let s = tone(i, 1) { take.write(s, voice: true) }; if i % 10 == 9 { Snapshots.pump(0.01) } }
        done = false; Task { saved = await take.close(); done = true }; let stop = Date() + 10; while !done, Date() < stop { Snapshots.pump(0.02) }
        let s = AVURLAsset(url: sound), tracks = s.tracks(withMediaType: .audio); check("sound alone is saved with the Mac and the microphone apart", saved != nil && tracks.count == 2 && abs(s.duration.seconds - 1) < 0.15, "\(tracks.count) tracks, \(s.duration.seconds) s")
        // Words on pictures
        let g0 = CGContext(data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!; g0.setFillColor(CGColor(red: 0.2, green: 0.3, blue: 0.6, alpha: 1)); g0.fill(CGRect(x: 0, y: 0, width: 400, height: 300)); let plain = g0.makeImage()!
        func changed(_ w: Watermark) -> [Int] { guard let o = Painter.stamp(plain, w, scale: 1) else { return [] }; let p = NSBitmapImageRep(cgImage: o); var q = [0, 0, 0, 0]; for y in stride(from: 0, to: 300, by: 2) { for x in stride(from: 0, to: 400, by: 2) where (p.colorAt(x: x, y: y)?.greenComponent ?? 0) > 0.42 { q[(y < 150 ? 0 : 2) + (x < 200 ? 0 : 1)] += 1 } }; return q }
        let corner = changed(.init(on: true, text: "onset.app", spot: .topLeft)), tiled = changed(.init(on: true, text: "onset.app", spot: .tiled)), off = changed(.init(on: true, text: "  "))
        check("a watermark lands where it should", corner.count == 4 && corner[0] > 5 && corner[1] + corner[2] + corner[3] == 0 && tiled.allSatisfy { $0 > 5 } && off == [0, 0, 0, 0], "\(corner) \(tiled)")
        // Pinching, keep awake, fans and cleaning words
        let p = Power(); var told: [String] = []; p.pose(fan: 60); p.rest { told.append($0); return "ok" }; let idle = Power(); idle.rest { told.append("wrong " + $0); return "ok" }
        check("the fans go back to macOS before sleep", told == ["fan auto"] && p.fanPercent == nil, "\(told)")
        check("the emoji grid starts with faces and has nothing twice", Emoji.all.first?.0 == "\u{1F600}" && Set(Emoji.all.map(\.0)).count == Emoji.all.count && Emoji.all.count > 900, "\(Emoji.all.count)")
        let was = Tools.shared.file(), pp = Prefs.shared; Tools.shared.set(.clipHistory, true); pp.openOnHover = false; pp.fahrenheit = true; pp.idleLeft = .temperature; pp.look.horizon = false; let changed = Tools.shared.file()
        Tools.shared.reset(); let fresh = Tools.shared.on.isEmpty && pp.openOnHover && !pp.fahrenheit && pp.idleLeft == .nothing && pp.look == NotchLook()
        check("starting over puts settings back", fresh); check("a settings file brings everything back, plain switches too", Tools.shared.load(changed) && !pp.openOnHover && pp.fahrenheit && pp.idleLeft == .temperature && !pp.look.horizon && Tools.shared.has(.clipHistory))
        let bin = d.appendingPathComponent("backups"); try? fm.createDirectory(at: bin, withIntermediateDirectories: true); for i in 10..<22 { try? Data("x".utf8).write(to: bin.appendingPathComponent("Settings 2020-01-\(i) 10.00.00.json")) }; let kept = SettingsFile.keep(in: bin); check("only the last ten copies of the settings stay", kept != nil && (try? fm.contentsOfDirectory(atPath: bin.path))?.count == 10 && fm.fileExists(atPath: kept!.path)); _ = Tools.shared.load(was)
        let older = Saved.merge(Data(#"{"rules":{"minutes":0,"onPower":true,"onDisplay":false,"apps":["a"],"all":false}}"#.utf8), EnergyPrefs()); check("a group of settings saved by an older version keeps its values", older.rules.onPower && older.rules.apps == ["a"] && older.rules.grace == 0)
        check("cleaning says where things went", Cleaner.words(0, 5_000_000).contains("Trash") && !Cleaner.words(5_000_000, 0).contains("Trash"))
        let mine = Clipboard.Clip(text: "221B"), json = try! JSONEncoder().encode(mine); check("a described clip still reads without a description", (try? JSONDecoder().decode(Clipboard.Clip.self, from: json)) == mine)
    }
    /// A hundredth of a second of quiet sound.
    private static func tone(_ i: Int, _ ch: Int) -> CMSampleBuffer? {
        let n = 480; var f = AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: UInt32(ch * 2), mFramesPerPacket: 1, mBytesPerFrame: UInt32(ch * 2), mChannelsPerFrame: UInt32(ch), mBitsPerChannel: 16, mReserved: 0), d: CMAudioFormatDescription?, b: CMBlockBuffer?, o: CMSampleBuffer?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &f, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &d); guard let d else { return nil }
        let s = (0..<n * ch).map { Int16(200 * sin(Double($0 / ch + i * n) * 0.05)) }; CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: s.count * 2, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: s.count * 2, flags: 0, blockBufferOut: &b); guard let b else { return nil }
        CMBlockBufferReplaceDataBytes(with: s, blockBuffer: b, offsetIntoDestination: 0, dataLength: s.count * 2)
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: b, formatDescription: d, sampleCount: n, presentationTimeStamp: CMTime(value: CMTimeValue(i * n), timescale: 48000), packetDescriptions: nil, sampleBufferOut: &o); return o
    }
    /// Two seconds of blue with a red top right quarter.
    private static func movie(_ u: URL) -> Bool {
        guard let w = try? AVAssetWriter(outputURL: u, fileType: .mp4) else { return false }; let i = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 200]), a = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: i, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 200]); w.add(i); w.startWriting(); w.startSession(atSourceTime: .zero)
        for f in 0..<60 {
            var p: CVPixelBuffer?; CVPixelBufferCreate(nil, 320, 200, kCVPixelFormatType_32BGRA, [kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary, &p); guard let p else { return false }; CVPixelBufferLockBaseAddress(p, [])
            let g = CGContext(data: CVPixelBufferGetBaseAddress(p), width: 320, height: 200, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(p), space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            g.setFillColor(CGColor(red: 0.1, green: 0.2, blue: 0.9, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: 320, height: 200)); g.setFillColor(CGColor(red: 0.95, green: 0.1, blue: 0.1, alpha: 1)); g.fill(CGRect(x: 160, y: 100, width: 160, height: 100)); CVPixelBufferUnlockBaseAddress(p, [])
            let end = Date() + 3; while !i.isReadyForMoreMediaData, Date() < end { usleep(2000) }; a.append(p, withPresentationTime: CMTime(value: CMTimeValue(f), timescale: 30))
        }
        i.markAsFinished(); w.endSession(atSourceTime: CMTime(value: 2, timescale: 1)); var done = false; w.finishWriting { done = true }; let end = Date() + 5; while !done, Date() < end { Snapshots.pump(0.02) }; return w.status == .completed
    }
    static func edge(_ base: URL) {

        // The side for AirDrop
        let f = NSRect(x: 0, y: 0, width: 1000, height: 800); check("the drawer comes out on the side you chose", AirDesk.near(NSPoint(x: 950, y: 400), f, left: false, reach: 70) && !AirDesk.near(NSPoint(x: 900, y: 400), f, left: false, reach: 70) && AirDesk.near(NSPoint(x: 150, y: 400), f, left: true, reach: 200) && !AirDesk.near(NSPoint(x: 950, y: 400), f, left: true, reach: 70))
        check("a quick swipe brings the drawer out early, and only toward it", AirDesk.near(NSPoint(x: 700, y: 400), f, left: false, reach: 70, speed: 2400) && !AirDesk.near(NSPoint(x: 700, y: 400), f, left: false, reach: 70, speed: 300) && !AirDesk.near(NSPoint(x: 700, y: 400), f, left: false, reach: 70, speed: -2400) && AirDesk.near(NSPoint(x: 300, y: 400), f, left: true, reach: 70, speed: -2400))
        do {
            let l = [AirPerson(id: "a", name: "Sam Rivera", device: "Sam's iPhone"), AirPerson(id: "b", name: "MacBook Pro", device: "")], y = AirLayout.head, r = AirLayout.row, tall: CGFloat = 900
            check("every place on the side is what is drawn there", AirLayout.spot(10, l, tall: tall) == .hold && AirLayout.spot(y + 2, l, tall: tall) == .person("a") && AirLayout.spot(y + r + 2, l, tall: tall) == .person("b") && AirLayout.spot(y + r * 2 + 5, l, tall: tall) == .hold && AirLayout.spot(tall - 5, l, tall: tall) == .more)
            check("as many people as fit, on any display", AirLayout.most(900) == 5 && AirLayout.most(1440) == 10 && AirLayout.most(300) == 1 && [600, 900, 1117, 1440].allSatisfy { h in AirLayout.head + CGFloat(AirLayout.most(h)) * r <= h - AirLayout.foot })
            check("people get letters and devices get pictures", l[0].initials == "SR" && l[0].symbol == nil && l[0].short == "Sam" && l[1].symbol != nil && l[1].short == "MacBook Pro" && AirPerson(id: "", name: "Cher", device: "").initials == "C")
            check("nothing is sent to someone who isn't there", !onset_air_send("nobody", [URL(fileURLWithPath: "/etc/hosts")]) { _, _ in })
            let ends = onset_air_rehearse(); check("a transfer that is sent, declined, broken or stopped ends cleanly", !onset_air_ready() || ends == [2, 3, 3, 3], "\(ends)"); Snapshots.pump(0.2)
            print("INFO AirDrop list", onset_air_ready())
        }
        do {
            let v = LightView(frame: NSRect(x: 0, y: 0, width: 1440, height: 900)); v.fit(left: false); let dark = v.lit; v.open(420); let at = v.height, lit = v.lit; v.take(500); let moved = v.height; Snapshots.pump(0.1); v.shut(); Snapshots.pump(0.4)
            check("the light opens where the file goes, and goes out again", !dark && lit && at == 420 && moved == 500 && !v.lit)
            let s = AirLight.shared, far = NSRect(x: -4000, y: -4000, width: 800, height: 600), desk = AirDesk.shared; let before = s.on; desk.pose([], out: true); desk.hover(.hold, 1); desk.drop([URL(fileURLWithPath: "/tmp")], on: .hold); let quiet = !s.on; desk.pose([], out: false)
            check("dragging a file and letting go on the side plays no light", !before && quiet)
            s.play(far, left: true, at: 200, beside: false); let had = s.on; Snapshots.pump(3.2); check("sending plays it once, and its window goes with it", had && !s.on)
            let d = base.appendingPathComponent("arrivals"); try! FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); try! Data("old".utf8).write(to: d.appendingPathComponent("old.txt")); var got: [String] = []; let c = AirCatch(); c.start(d) { got += $0.map(\.lastPathComponent) }; Snapshots.pump(0.4)
            func mark(_ n: String, _ agent: String) { var u = base.appendingPathComponent(n); try! Data("x".utf8).write(to: u); var v = URLResourceValues(); v.quarantineProperties = [kLSQuarantineAgentNameKey as String: agent]; try? u.setResourceValues(v); try! FileManager.default.moveItem(at: u, to: d.appendingPathComponent(n)) }
            mark("photo.heic", "sharingd"); mark("web.zip", "Safari"); try! Data("mine".utf8).write(to: d.appendingPathComponent("mine.txt")); Snapshots.pump(1.4); c.stop()
            check("only what AirDrop brought counts as arrived", got == ["photo.heic"], "\(got)")
        }


    }
}

/// The drop beside the notch, at one point on its way out.
private struct NeckStep: View {
    let gap: CGFloat
    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.black).frame(width: 16, height: 32)
            LiveDrop(live: .stopwatch, size: 26).modifier(Budding(gap: gap, size: 26, skin: Prefs.shared.look.skin)).offset(x: 16, y: 3)
        }.frame(width: 60, height: 32, alignment: .topLeading)
    }
}

/// A cover with something standing on it, for the pictures.
func peak() -> NSImage {
    NSImage(size: NSSize(width: 512, height: 512), flipped: false) { r in
        NSGradient(colors: [NSColor(red: 0.95, green: 0.55, blue: 0.35, alpha: 1), NSColor(red: 0.2, green: 0.3, blue: 0.62, alpha: 1)])!.draw(in: r, angle: 90)
        let vase = NSBezierPath(); vase.move(to: NSPoint(x: 190, y: 40)); vase.curve(to: NSPoint(x: 226, y: 300), controlPoint1: NSPoint(x: 110, y: 150), controlPoint2: NSPoint(x: 220, y: 230)); vase.line(to: NSPoint(x: 212, y: 372)); vase.line(to: NSPoint(x: 300, y: 372)); vase.line(to: NSPoint(x: 286, y: 300)); vase.curve(to: NSPoint(x: 322, y: 40), controlPoint1: NSPoint(x: 292, y: 230), controlPoint2: NSPoint(x: 402, y: 150)); vase.close()
        NSGradient(colors: [NSColor(red: 0.1, green: 0.4, blue: 0.38, alpha: 1), NSColor(red: 0.6, green: 0.9, blue: 0.8, alpha: 1)])!.draw(in: vase, angle: 20); return true
    }
}
/// Both layers of the Lock Screen over a made-up wallpaper, where the real ones go.
private struct LockStage: View {
    let screen: CGSize, k: CGFloat
    var body: some View {
        ZStack(alignment: .top) {
            // A photo of rocks and water shows best what glass does to what is behind it.
            if let u = ProcessInfo.processInfo.environment["ONSET_PHOTO"], let i = NSImage(contentsOfFile: u) { Image(nsImage: i).resizable().aspectRatio(contentMode: .fill).frame(width: screen.width, height: screen.height).clipped() } else { Desktop() }
            if Prefs.shared.lock.mode != .photo { LockClock(k: k).padding(.top, LockPlan.clock * k) }
            LockBack(size: screen)
            LockScene(size: screen)
        }.frame(width: screen.width, height: screen.height)
    }
}

/// A made-up desktop: a bright sky, dark hills, and fine lines that show how the glass bends them.
struct Desktop: View {
    var kind = 0
    private static let peak = Bundle.main.url(forResource: "Peak", withExtension: "jpg").flatMap { NSImage(contentsOf: $0) }
    var body: some View {
        Canvas { c, s in
            // A gray desktop, for finding color in what Onset draws itself.
            if kind == 0, ProcessInfo.processInfo.environment["ONSET_GRAY"] != nil { c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(white: 0.45))); return }
            // The mountain, as large as it is on a whole screen, from the top down.
            if kind == 0, let i = Self.peak { let h = max(1040, s.height, s.width * i.size.height / i.size.width), w = h * i.size.width / i.size.height; c.draw(Image(nsImage: i), in: CGRect(x: (s.width - w) / 2, y: 0, width: w, height: h)); return }
            let sky: [Color] = kind == 1 ? [.white, Color(white: 0.93)] : kind == 2 ? [Color(white: 0.05), Color(white: 0.02)] : [Color(red: 0.20, green: 0.42, blue: 0.86), Color(red: 0.62, green: 0.70, blue: 0.95), Color(red: 1.0, green: 0.78, blue: 0.55)]
            c.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(Gradient(colors: sky), startPoint: .zero, endPoint: CGPoint(x: s.width * 0.3, y: s.height)))
            guard kind == 0 else { for i in 0..<9 { c.fill(Path(CGRect(x: 24, y: 46 + CGFloat(i) * 30, width: s.width * [0.8, 0.6, 0.72][i % 3], height: 7)), with: .color(kind == 1 ? .black.opacity(0.35) : .white.opacity(0.3))) }; return }
            c.fill(Path(ellipseIn: CGRect(x: s.width * 0.62, y: s.height * 0.34, width: 84, height: 84)), with: .color(Color(red: 1, green: 0.95, blue: 0.82)))
            for i in 0..<4 { var p = Path(); let y = s.height * (0.5 + CGFloat(i) * 0.13); p.move(to: CGPoint(x: 0, y: s.height)); p.addLine(to: CGPoint(x: 0, y: y)); for x in stride(from: CGFloat(0), through: s.width, by: 8) { p.addLine(to: CGPoint(x: x, y: y + sin(x / (46 + CGFloat(i) * 17) + CGFloat(i) * 2) * (24 - CGFloat(i) * 3))) }; p.addLine(to: CGPoint(x: s.width, y: s.height)); c.fill(p, with: .color(Color(red: 0.20 - Double(i) * 0.04, green: 0.34 - Double(i) * 0.06, blue: 0.52 - Double(i) * 0.09))) }
            var bar = Path(); bar.addRect(CGRect(x: 0, y: 0, width: s.width, height: 31)); c.fill(bar, with: .color(.white.opacity(0.12)))
            c.draw(Text("Finder   File   Edit").font(.system(size: 13, weight: .medium)).foregroundColor(.white), at: CGPoint(x: 72, y: 15.5))
        }
    }
}
extension Snapshots {
    /// Pictures of one moment after another, for judging a movement.
    static func film(_ n: String, _ m: NotchModel, tall: CGFloat, at t: [Double], _ dir: URL, first: (NotchModel) -> Void = { _ in }, _ go: (NotchModel) -> Void) {
        guard let f = served else { return }; let s = CGSize(width: 420, height: tall)
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -5000, y: -5000), size: s), styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); let v = NSHostingView(rootView: NotchView(model: m, close: {}).background { Desktop() }); w.contentView = v; w.orderFrontRegardless(); if n != "f-hello" { pump(0.9) }
        first(m); let start = Date(); go(m)
        for (i, x) in t.enumerated() { while Date().timeIntervalSince(start) < x { _ = RunLoop.main.run(until: Date().addingTimeInterval(0.004)) }; let at = Date().timeIntervalSince(start); if let p = f(w, 0) { try? NSBitmapImageRep(cgImage: p).representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(String(format: "%@-%d-%.2f.png", n, i, at))) } }
        w.contentView = nil; w.close()
    }
    /// The three ways a song stands on the Lock Screen, and each clock and glass.
    static func lockPics(_ out: (String) -> URL, _ song: (Bool) -> Void) {
        // The Lock Screen while a song plays.
        song(true); let screen = CGSize(width: 1512, height: 982), k = LockPlan.scale(screen.height), lock = Prefs.shared.lock
        Lyrics.shared.preview([Lyric(at: 64, text: "We waited by the water"), Lyric(at: 69, text: "And the light came over the hill"), Lyric(at: 73, text: "Slowly, then all at once"), Lyric(at: 78, text: "Every window turned to gold"), Lyric(at: 83, text: "And we were wide awake"), Lyric(at: 88, text: "Nobody said a word"), Lyric(at: 94, text: "The morning said it all")], 1)
        for f in ClockFace.allCases {
            Prefs.shared.lock.face = f; let z: CGFloat = f == .tall ? 1 : 0.6, s = CGSize(width: screen.width * z, height: screen.height * z)
            shot(LockStage(screen: screen, k: k).scaleEffect(z).frame(width: s.width, height: s.height), s, out("n8-lock-\(f.rawValue)"), dark: true)
        }
        // The words under the cover, with a large one and a small one.
        for b in [true, false] where served != nil { Prefs.shared.lock = lock; Prefs.shared.lock.mode = .cover; Prefs.shared.lock.big = b; shot(LockStage(screen: screen, k: k), screen, out("n8-under-\(b ? "large" : "small")"), dark: true) }
        if served != nil { Prefs.shared.lock = lock; Prefs.shared.lock.mode = .stage; shot(LockStage(screen: screen, k: k), screen, out("n8-stage"), dark: true) }
        // Each kind of glass, at its real size.
        Prefs.shared.lock = lock; for g in CardGlass.allCases where served != nil { Prefs.shared.lock.glass = g; Prefs.shared.lock.big = false; shot(LockStage(screen: screen, k: k), screen, out("n8-glass-\(g.rawValue)"), dark: true) }
        // The whole cover, with a made-up mountain on it.
        Prefs.shared.lock = lock; Prefs.shared.lock.mode = .photo; Media.shared.apply(["title": "First Light", "artist": "Sample Artist", "album": "Sample 2", "track": "t2", "duration": 214.0, "elapsedtime": 71.0, "playbackrate": 1.0, "playing": true, "art": peak().tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }?.base64EncodedString() ?? ""]); pump(0.4); let c = CGSize(width: screen.width * 0.6, height: screen.height * 0.6); Standout.shared.want(Media.shared.art, clock: LockPlan.numbers(screen)); pump(2)
        print("cut out: \(Standout.shared.image != nil)"); shot(LockStage(screen: screen, k: k).scaleEffect(0.6).frame(width: c.width, height: c.height), c, out("n8-lock-full"), dark: true)
        Prefs.shared.lock.big = false; shot(LockStage(screen: screen, k: k).scaleEffect(0.6).frame(width: c.width, height: c.height), c, out("n8-lock-small"), dark: true); Prefs.shared.lock = lock
    }
    /// Every state of the island on a desktop, for looking at the glass. Run with ONSET_GLASS=1.
    static func states(_ dir: URL, _ song: (Bool) -> Void) {
        let had = Tools.shared.on, look = Prefs.shared.look, idle = (Prefs.shared.idleLeft, Prefs.shared.idleRight)
        Tools.shared.pose(had.union([.weather, .lyrics, .mixer])); Prefs.shared.look = NotchLook()
        defer { Tools.shared.pose(had); Prefs.shared.look = look; Prefs.shared.idleLeft = idle.0; Prefs.shared.idleRight = idle.1 }
        /// ONSET_ONLY holds the first letters to draw, so copies can share the work.
        let only = ProcessInfo.processInfo.environment["ONSET_ONLY"]; func want(_ n: String) -> Bool { only.map { $0.contains(n.prefix(1)) } ?? true }
        func pic(_ n: String, open: Bool = false, tab: NotchModel.Tab = .now, desk: Int = 0, tall: CGFloat = 80) {
            guard want(n) else { return }
            let m = NotchModel(notch: Island.restSize, real: false); m.open = open; m.tab = tab; m.lit(desk == 1 ? 0.95 : 0.3)
            shot(NotchView(model: m, close: {}).background { Desktop(kind: desk) }, wait: n.hasPrefix("b-ears") ? 2.4 : 0.6, CGSize(width: 420, height: open ? m.openHeight + 30 : tall), dir.appendingPathComponent(n + ".png"), dark: true)
        }
        Prefs.shared.idleLeft = .nothing; Prefs.shared.idleRight = .nothing; pic("a1-rest"); Prefs.shared.idleLeft = .temperature; Prefs.shared.idleRight = .battery; pic("a2-rest-readings"); song(true); pic("a3-music")
        Countdown.shared.start(1500); pic("a4-two"); song(false); pic("a5-timer"); Countdown.shared.cancel()
        for (n, t) in alerts where want("b") { Activities.shared.present(t, for: 9); pump(0.5); pic("b-" + n, tall: n == "message" ? 116 : 80) }
        if want("h") {
            // What the resting notch says for a moment, with a real notch and without one.
            let long = Transient.message(Note(app: "Messages", bundle: "com.apple.MobileSMS", title: "Sample Friend", body: "Are we still on for lunch tomorrow? I booked the table by the window for one o'clock."))
            for (n, t) in alerts.filter({ Herald.fits($0.1) }) + [("long", long)] { for real in [true, false] { let m = NotchModel(notch: real ? CGSize(width: 200, height: 37) : Island.restSize, real: real); Herald.shared.pose(t); shot(NotchView(model: m, close: {}).background { Desktop() }, wait: 1.4, CGSize(width: 460, height: 130), dir.appendingPathComponent("h-\(n)\(real ? "" : "-plain").png"), dark: true) } }
            Herald.shared.pose(nil)
        }
        for h in HUDStyle.allCases where want("b") { Prefs.shared.look.hud = h; Activities.shared.present(.level(.volume, 0.62, muted: false), for: 9); pump(0.4); pic("b-volume-\(h.rawValue)") }; Prefs.shared.look.hud = .sides
        Prefs.shared.look.ears = .card; Activities.shared.present(.ears(name: "AirPods Pro", .airPods, EarPower(["device_batteryLevelLeft": "84%", "device_batteryLevelRight": "79%", "device_batteryLevelCase": "60%"]), connected: true), for: 9); pump(0.4); pic("b-ears-card", tall: 130); Prefs.shared.look.ears = .mini
        Activities.shared.dismiss(); pump(0.5); song(true)
        pic("c-player", open: true, tab: .now); pic("c-shelf", open: true, tab: .shelf); if want("c") { let l = Shelf.shared.files; Shelf.shared.pose(["Calendar", "Notes", "Music"].map { URL(fileURLWithPath: "/System/Applications/\($0).app") }); pic("c-shelf-files", open: true, tab: .shelf); Shelf.shared.pose(l) }
        for s in IslandStyle.plain { Prefs.shared.look.style = s; for d in 0..<3 { pic("d-\(s.rawValue)-\(d)", open: true, tab: .shelf, desk: d) } }; Prefs.shared.look = NotchLook()
        // The open notch over another window, put together by macOS the way it is on the screen.
        if want("g"), served != nil {
            let s = CGSize(width: 420, height: 230), at = NSRect(origin: NSPoint(x: -5000, y: -5000), size: s)
            func sheet<V: View>(_ v: V) -> NSWindow { let w = NSWindow(contentRect: at, styleMask: .borderless, backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; let h = NSHostingView(rootView: v); h.sizingOptions = []; h.frame = NSRect(origin: .zero, size: s); w.contentView = h; return w }
            for (n, white) in [("page", true), ("photo", false)] {
                let m = NotchModel(notch: CGSize(width: 193, height: 26), real: false, hangs: true); m.open = true; m.tab = .now; m.lit(white ? 0.95 : 0.3)
                let under = sheet(ZStack { if white { Color.white; VStack(alignment: .leading, spacing: 7) { ForEach(0..<13, id: \.self) { i in Text("Another window, with words and a picture in it, line \(i)").font(.system(size: 12, weight: i % 4 == 0 ? .bold : .regular)).foregroundStyle(i % 3 == 0 ? Color.red : .black) } } } else { Desktop(); HStack(spacing: 24) { ForEach([Color.red, .yellow, .green, .white], id: \.self) { Circle().fill($0).frame(width: 60) } }.offset(y: 40) } }), over = sheet(NotchView(model: m, close: {}))
                under.orderFrontRegardless(); over.orderFrontRegardless(); over.order(.above, relativeTo: under.windowNumber); pump(1.4)
                if let i = CGImage(windowListFromArrayScreenBounds: .null, windowArray: [over.windowNumber, under.windowNumber].map { UnsafeRawPointer(bitPattern: $0) }.withUnsafeBufferPointer { b in CFArrayCreate(nil, UnsafeMutablePointer(mutating: b.baseAddress!), b.count, nil) }!, imageOption: [.boundsIgnoreFraming, .bestResolution]) { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("g-\(n).png")) }
                for w in [over, under] { w.contentView = nil; w.close() }
            }
        }
        // A Mac with a camera notch, closed and open.
        for (n, on) in [("d-notch-closed", false), ("d-notch-open", true)] where want("d") {
            let m = NotchModel(notch: CGSize(width: 185, height: 32), real: true); m.open = on; m.tab = .now
            shot(NotchView(model: m, close: {}).background { Desktop() }, CGSize(width: 420, height: on ? m.openHeight + 30 : 80), dir.appendingPathComponent(n + ".png"), dark: true)
        }
        PermitBook.shared.pretend = [:]; Tour.shared.needed = { Permit.allCases }
        while want("e") {
            if Tour.shared.step == nil { Tour.shared.begin() } else { Tour.shared.next() }
            guard let s = Tour.shared.step else { break }; let m = NotchModel(notch: CGSize(width: 193, height: 26), real: false, hangs: true)
            shot(NotchView(model: m, close: {}).background { Desktop() }, CGSize(width: 420, height: s.small == nil ? m.height(s.height, bar: false) + 30 : 80), dir.appendingPathComponent("e-\(s.key).png"), dark: true)
        }
        PermitBook.shared.pretend = nil
        guard want("f") else { song(false); return }
        Tour.shared.begin(); film("f-hello", NotchModel(notch: CGSize(width: 193, height: 26), real: false, hangs: true), tall: 300, at: [0.9, 1.8, 2.6, 4.2], dir) { _ in }; Tour.shared.end(); pump(0.6)
        do {
            let l = [AirPerson(id: "a", name: "Sam Rivera", device: ""), AirPerson(id: "b", name: "Alex Chen", device: ""), AirPerson(id: "c", name: "MacBook Pro", device: "")], d = AirDesk.shared, file = [URL(fileURLWithPath: "/tmp/Holiday plans.pdf")]
            func air(_ n: String) { shot(AirSide().background { Desktop() }, wait: 0.5, CGSize(width: AirLayout.room, height: 900), dir.appendingPathComponent("f-air-\(n).png"), dark: true) }
            d.pose([]); air("0-nobody"); d.pose(l, over: .person("b")); air("1-over"); d.pose(l, held: file); air("2-choose"); d.pose(l, trips: ["a": .moving(0.62), "b": .asking, "c": .done]); air("3-trips"); d.pose([], came: [URL(fileURLWithPath: "/System/Applications/Notes.app")]); air("4-arrived"); d.pose([], out: false)
            // The light, a few moments after one another: a file getting near, over the side, let go, and gone.
            let full = CGSize(width: 1440, height: 900)
            for (i, t) in [0.0, 0.6, 0.72, 0.86, 1.05, 1.4].enumerated() where served != nil {
                d.pose(l, out: false); let box = NSView(frame: NSRect(origin: .zero, size: full)), back = NSHostingView(rootView: Desktop()), v = LightView(frame: box.bounds), side = NSHostingView(rootView: AirSide()); back.sizingOptions = []; side.sizingOptions = []; back.frame = box.bounds; side.frame = NSRect(x: full.width - AirLayout.room, y: 0, width: AirLayout.room, height: full.height)
                let w = NSWindow(contentRect: box.bounds, styleMask: .borderless, backing: .buffered, defer: false); w.setFrameOrigin(NSPoint(x: -5000, y: -5000)); w.isReleasedWhenClosed = false; box.wantsLayer = true; [back, v, side].forEach(box.addSubview); w.contentView = box; w.orderFrontRegardless(); v.fit(left: false); pump(0.4)
                if t > 0 { let z = Date(); v.open(420); withAnimation(AirLayout.spring) { d.pose(l, over: .person("c"), out: true) }; var gone = false; while Date().timeIntervalSince(z) < t { if !gone, Date().timeIntervalSince(z) > 0.62 { gone = true; v.take(448) }; RunLoop.main.run(until: Date().addingTimeInterval(0.004)) } }
                if let p = served?(w, 0) { try? NSBitmapImageRep(cgImage: p).representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("f-light-\(i).png")) }; w.contentView = nil; w.close()
            }
            d.pose([], out: false)
        }
        Media.shared.apply([:]); do { let m = NotchModel(notch: CGSize(width: 193, height: 26), real: false, hangs: true); m.open = true; shot(NotchView(model: m, close: {}).background { Desktop() }, CGSize(width: 420, height: m.openHeight + 30), dir.appendingPathComponent("f-player-0-empty.png"), dark: true); _ = m }
        // Opened and closed once first, so the film shows the movement and not the first drawing.
        func turn(_ m: NotchModel, _ on: Bool) { withAnimation(Theme.spring) { m.open = on } }
        let still: (NotchModel) -> Void = { m in turn(m, true); pump(1); turn(m, false); pump(1.2) }
        film("f-open", NotchModel(notch: CGSize(width: 193, height: 26), real: false, hangs: true), tall: 270, at: [0.02, 0.05, 0.08, 0.12, 0.16, 0.22, 0.3, 0.45], dir, first: still) { m in turn(m, true) }
        film("f-close", NotchModel(notch: CGSize(width: 193, height: 26), real: false, hangs: true), tall: 270, at: [0.02, 0.06, 0.1, 0.15, 0.2, 0.3, 0.45, 0.9], dir, first: { m in still(m); turn(m, true); pump(1) }) { m in turn(m, false) }
        song(false)
    }
    static func living(_ dir: URL, _ song: (Bool) -> Void, _ notch: (String, Bool, Bool, NotchModel.Tab) -> Void) {
        func out(_ n: String) -> URL { dir.appendingPathComponent(n + ".png") }
        let had = Tools.shared.on; Tools.shared.pose(had.union([.weather, .lyrics, .mixer])); defer { Tools.shared.pose(had) }
        let now = Date(), day = Calendar.current.startOfDay(for: now), noon = day.addingTimeInterval(13 * 3600)
        let codes = [2, 0, 3, 61, 80, 2, 0, 1]; var hours: [Weather.Hour] = []
        for i in 0..<8 { let at: Date = noon.addingTimeInterval(Double(i + 1) * 3600), warm: Double = 18 + Double((i + 1) % 4); hours.append(Weather.Hour(at: at, celsius: warm, code: codes[i], day: i < 5)) }
        let town = Weather.Place(name: "Springfield", region: "Illinois", lat: 39.8, lon: -89.6)
        let report = Weather.Report(celsius: 18.4, code: 2, day: true, high: 21.5, low: 11, rise: now.addingTimeInterval(-18000), set: now.addingTimeInterval(21600), hours: hours)
        Weather.shared.preview(town, report)
        let desk = LinearGradient(colors: [Color.gray.opacity(0.4), Color.gray.opacity(0.5)], startPoint: .top, endPoint: .bottom)
        notch("n2-weather", true, true, .weather); let more = Weather.shared.detail; Weather.shared.detail = !more; notch("n2-weather-2", true, true, .weather); Weather.shared.detail = more; song(true); notch("n3-player", true, true, .now)
        let look = Prefs.shared.look; Prefs.shared.look.player = .simple; notch("n3-player-simple", true, true, .now); Prefs.shared.look = look
        // Two things at once: the second gets its own drop.
        Countdown.shared.start(1500); notch("n4-split", true, false, .now); notch("n4-split-small", false, false, .now); Countdown.shared.cancel(); song(false)
        Stopwatch.shared.toggle(now.addingTimeInterval(-83)); Stopwatch.shared.lap(now.addingTimeInterval(-50)); Stopwatch.shared.lap(now.addingTimeInterval(-12)); notch("n5-stopwatch", true, true, .timer); notch("n5-stopwatch-closed", true, false, .now); Stopwatch.shared.reset()
        // The neck, at a few points on its way out.
        let gaps: [CGFloat] = [-26, -12, -4, 1, 3, 4.5, 6], neck = HStack(spacing: 26) { ForEach(gaps, id: \.self) { NeckStep(gap: $0) } }.padding(20).background(Color.teal.opacity(0.6))
        shot(neck, CGSize(width: 640, height: 72), out("n6-neck"), dark: true)
        lockPics(out, song); let paper = Color(nsColor: .windowBackgroundColor)
        shot(MusicPage().background(paper), CGSize(width: 676, height: 640), out("n9-music"), dark: true); shot(LockPage().background(paper), CGSize(width: 676, height: 1080), out("n9-lock"), dark: true); song(false); Lyrics.shared.stop()
        shot(VStack(spacing: 16) { ToneEditor(tone: .constant([6, 3, 0, 1, 4])) }.padding(24).background(paper), CGSize(width: 520, height: 260), out("n9-equalizer"), dark: true)
        // The window's search.
        for q in ["lock", "bass", "zzzz"] { let nav = Nav(); shot(Shell(nav: nav, query: q), CGSize(width: 880, height: 640), out("n10-search-\(q)"), dark: false) }
        Weather.shared.preview(nil, nil)
    }
}
