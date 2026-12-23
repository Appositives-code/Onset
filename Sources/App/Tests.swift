import AppKit
import Carbon.HIToolbox
import AVFoundation
import MetalKit
import PDFKit
import SceneKit
import SwiftUI

/// `Onset --self-test` checks sensors, cleaning and uninstalling against a throwaway home folder.
enum SelfTest {
    static var failed = 0
    /// Where to keep pictures for a person to look at, if anywhere.
    static var pictures: URL? { ProcessInfo.processInfo.environment["ONSET_PICTURES"].map { URL(fileURLWithPath: $0) } }
    static func check(_ n: String, _ ok: Bool, _ d: String = "") { print(ok ? "PASS" : "FAIL", n, d); if !ok { failed += 1 } }
    /// The optional tools, tested without touching this Mac's settings, clipboard or windows.
    static func tools() {
        let name = "onset-tools-\(UUID().uuidString)", d = UserDefaults(suiteName: name)!; defer { d.removePersistentDomain(forName: name) }
        let t = Tools(d); check("every tool starts off", t.on.isEmpty && t.windows == WindowPrefs()); t.set(.layouts, true); t.windows.gap = 12; t.keys.snippets = [Snippet(trigger: ";a", text: "b")]
        let u = Tools(d); check("tool settings are saved", u.has(.layouts) && u.windows.gap == 12 && u.keys.snippets.first?.text == "b" && u.shortcuts["snap.left"] != nil)
        let v = Tools(UserDefaults(suiteName: name + "b")!); check("settings files are checked", !v.load(Data("{}".utf8)) && !v.load(Data("no".utf8)) && v.on.isEmpty)
        check("every tool is described", Feat.allCases.allSatisfy { !$0.title.isEmpty && !$0.blurb.isEmpty && NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) != nil }, Feat.allCases.filter { NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) == nil }.map { $0.symbol }.joined(separator: " "))
        let keep = Prefs.shared.launch.shortcut, usualBar = Act.all.first { $0.id == "bar.open" }?.usual; check("no tool starts on the launcher's keys", !Act.all.compactMap(\.usual).contains(LaunchPrefs().shortcut!), keep?.text ?? "none")
        let w = Tools(UserDefaults(suiteName: name + "c")!); w.shortcuts["bar.open"] = Tools.launcherKeys.first ?? usualBar; w.set(.commandBar, true); check("a tool on the launcher's keys says so", Tools.launcherKeys.isEmpty || w.clash("bar.open") == "the launcher"); UserDefaults().removePersistentDomain(forName: name + "c")
        var wp = WindowPrefs(); wp.preview = 300; wp.columns = 8; check("the switcher's grid fits its window", CGFloat(SwitcherView.columns(12, wp, 1000)) * SwitcherView.cell(wp).width <= 1000 && SwitcherView.columns(3, wp, 5000) == 3)
        check("no two actions share a name", Set(Act.all.map(\.id)).count == Act.all.count); let keys = Act.all.compactMap(\.usual).map(\.text); check("no two actions share usual keys", Set(keys).count == keys.count, Dictionary(grouping: keys, by: { $0 }).filter { $0.value.count > 1 }.keys.joined(separator: " "))
        let mine = [["a": 1, "b": 2]], on = SuperKey.mapping(mine, on: true); check("Caps Lock mapping keeps other mappings", on.count == 2 && on.contains(mine[0]) && SuperKey.mapping(on, on: true).count == 2 && SuperKey.mapping(on, on: false) == mine)
        let r = DragWindow.result(CGRect(x: 100, y: 100, width: 400, height: 300), dx: 20, dy: -10, corner: nil); check("windows move with the pointer", r == CGRect(x: 120, y: 90, width: 400, height: 300))
        check("preferred device wins", SoundDesk.best(["a", "b"], ["c", "b"]) == "b" && SoundDesk.best(["a"], ["c"]) == nil); check("loud sound is limited", Channel.soft(0.5) == 0.5 && Channel.soft(3) <= 1 && Channel.soft(-3) >= -1)
        check("emoji are found by name", Emoji.find("rocket").first?.0 == "🚀" && Emoji.find("red heart").contains { $0.0.unicodeScalars.first == "❤" }, "\(Emoji.all.count) emoji")
        let space = CGColorSpace(name: CGColorSpace.sRGB)!, g = CGContext(data: nil, width: 200, height: 120, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        g.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: 200, height: 120)); g.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1)); g.fill(CGRect(x: 0, y: 60, width: 100, height: 60)); let pic = g.makeImage()! // black in the top left quarter
        func at(_ i: CGImage?, _ x: Int, _ y: Int) -> Double { guard let i, let c = NSBitmapImageRep(cgImage: i).colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return -1 }; return Double(c.redComponent) }
        let plain = Painter.finish(pic, [], crop: nil, back: Backdrop(), scale: 1); check("pictures stay the right way up", at(plain, 20, 20) < 0.1 && at(plain, 150, 20) > 0.9 && at(plain, 20, 100) > 0.9, "\(at(plain, 20, 20)) \(at(plain, 150, 20)) \(at(plain, 20, 100))")
        let cut = Painter.finish(pic, [], crop: CGRect(x: 0, y: 0, width: 50, height: 40), back: Backdrop(), scale: 1); check("cropping keeps the chosen part", cut?.width == 50 && cut?.height == 40 && at(cut, 25, 20) < 0.1)
        let box = Painter.finish(pic, [Mark(kind: .line, points: [CGPoint(x: 120, y: 30), CGPoint(x: 180, y: 30)], color: .black, size: 8)], crop: nil, back: Backdrop(), scale: 1); check("marks land where they are drawn", at(box, 150, 30) < 0.1 && at(box, 150, 90) > 0.9)
        var b = Backdrop(); b.on = true; b.pad = 20; check("a background adds its padding", Painter.finish(pic, [], crop: nil, back: b, scale: 1).map { $0.width == 240 && $0.height == 160 } == true)
        let hid = Painter.finish(pic, [Mark(kind: .hide, points: [CGPoint(x: 80, y: 40), CGPoint(x: 120, y: 80)], color: .black, size: 1)], crop: nil, back: Backdrop(), scale: 1); check("hidden details change", at(hid, 98, 58) > 0.05)
        let a = AreaWatch.grid(pic), a2 = AreaWatch.grid(plain!); check("watching ignores a still screen", AreaWatch.changed(a, a2) < 0.005 && AreaWatch.changed(a, AreaWatch.grid(hid!)) > 0)
        let rows = LongShot.rows(pic); check("rows are read from the top", rows.count == 120 && rows[10].first! < 20 && rows[110].first! > 230)
        let j = LongShot.join([(pic, 0), (pic, 60)], width: 200, height: 180, bottom: 0); check("long pictures join", j?.height == 180 && at(j, 20, 20) < 0.1 && at(j, 20, 170) > 0.9, "\(at(j, 20, 20)) \(at(j, 20, 170))")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(name); try? FileManager.default.createDirectory(at: dir.appendingPathComponent("b.zip.download"), withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: dir) }
        NSDictionary(dictionary: ["DownloadEntryProgressBytesSoFar": 25, "DownloadEntryProgressTotalToLoad": 100]).write(to: dir.appendingPathComponent("b.zip.download/Info.plist"), atomically: true); FileManager.default.createFile(atPath: dir.appendingPathComponent("a.pdf.crdownload").path, contents: Data(count: 9000)); FileManager.default.createFile(atPath: dir.appendingPathComponent("c.txt").path, contents: Data())
        let dl = Downloads.scan(dir); check("downloads are followed", dl.map(\.name) == ["a.pdf", "b.zip"] && dl.last?.share == 0.25 && dl.first?.share == nil, "\(dl.map(\.name))")
        check("new files never replace old ones", FinderHelp.free("c.txt", in: dir).lastPathComponent != "c.txt" && FinderHelp.free("d.txt", in: dir).lastPathComponent == "d.txt"); check("package names are checked", BrewDesk.valid("python@3.12") && !BrewDesk.valid("--force") && !BrewDesk.valid("a; b"))
    }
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
        extras(base); looks(); layouts(base); converting(base)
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
        let apps = base.appendingPathComponent("apps"), old = apps.appendingPathComponent("Onset.app"), me = Bundle.main.bundleURL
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
        for k in EarKind.allCases { let l = EarModel.build(k); check("the \(k.title) model is whole", l.count > 3 && l.allSatisfy { m in !m.mesh.faces.isEmpty && m.mesh.points.count == m.mesh.normals.count && m.mesh.faces.allSatisfy { Int($0) < m.mesh.points.count } }) }
        guard let gpu = MTLCreateSystemDefaultDevice() else { print("note  this Mac has no graphics device, so the 3D models weren't drawn"); return }
        for k in EarKind.allCases {
            let r = SCNRenderer(device: gpu, options: nil), s = EarScene.scene(k, spin: false), size = CGSize(width: 320, height: 320); r.scene = s; let turner = s.rootNode.childNodes[0]
            func draw(_ a: CGFloat) -> Data? { turner.eulerAngles.y = a; return r.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X).tiffRepresentation }
            let a = draw(0.45), b = draw(1.6); check("the \(k.title) model draws and turns", a != nil && b != nil && a != b)
            if let a, let png = NSBitmapImageRep(data: a)?.representation(using: .png, properties: [:]), let d = pictures { try? png.write(to: d.appendingPathComponent("ear-\(k.rawValue).png")) }
        }
    }
    static func looks() {
        ears()
        // Saved settings survive new versions and damaged values
        let half = Data(#"{"pill":true,"corner":"broken","unknown":1}"#.utf8), l = Saved.merge(half, NotchLook())
        check("old settings keep what they had and gain new defaults", l.pill && l.corner == NotchLook().corner && l.hud == .sides)
        check("damaged settings fall back to the defaults", Saved.merge(Data("nope".utf8), NotchLook()) == NotchLook())
        var w = NotchLook(); w.skin = Skin(.gradient, RGB(hex: 0x123456), RGB(hex: 0xffffff), angle: 40); w.tabOrder = ["convert"]
        check("a look survives saving", (try? JSONDecoder().decode(NotchLook.self, from: JSONEncoder().encode(w))) == w)
        w.skin = Skin.moonlight; check("moonlight survives saving", (try? JSONDecoder().decode(NotchLook.self, from: JSONEncoder().encode(w)))?.skin == Skin.moonlight && Set(Skin.presets.map(\.0)).count == Skin.presets.count)
        w.openWidth = 9999; w.openHeight = -4; check("sizes stay in range", w.safeWidth == 980 && w.safeHeight == 152)
        check("white text stays readable on pale colors", Skin(.solid, .white).scrim > 0.6 && Skin(.solid).scrim == 0 && Skin(.gradient, .black, .white).scrim > 0.6)
        w.hiddenTabs = NotchModel.Tab.allCases.map(\.rawValue); check("one tab always remains", NotchModel.Tab.shown(w) == [.now])
        w.hiddenTabs = ["now"]; check("tabs follow the chosen order", NotchModel.Tab.shown(w).first == .convert && !NotchModel.Tab.shown(w).contains(.now) && NotchModel.Tab.shown(w).count == NotchModel.Tab.allCases.filter { $0.feat == nil }.count - 1)
        let pill = NotchShape(flare: 6, round: 11, pill: true).path(in: CGRect(x: 0, y: 0, width: 200, height: 30)).boundingRect
        check("a pill floats below the edge", pill.minY == 3 && pill.maxY <= 30)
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
        let q = QuitOnClose.next
        check("the red button quits an app after its last window", q(false, false, false, 1, 0.4) == .wait && q(false, false, false, 2, 0.8) == .quit)
        check("quitting on close leaves other windows alone", q(false, true, false, 2, 0.8) == .forget && q(true, false, false, 0, 2.5) == .forget)
        check("quitting on close waits for a save question", q(true, false, true, 0, 60) == .wait && q(false, false, true, 5, 60) == .wait && q(true, false, false, 0, 60) == .forget)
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
            let hot = ["TG0P": 78.0, "TGDD": 89, "TCGC": 86], nap = ["TG0P": 50.0, "TCGC": 61]; check("the graphics temperature is the chip's own", SMC.graphics { hot[$0] } == 89 && SMC.graphics { nap[$0] } == 61 && SMC.graphics { ["TG0P": 50.0][$0] } == 50); let off = ["TG0P": 52.0, "TGDD": 35, "TGDE": 35, "TGDF": 55, "TCGC": 57]; check("a sleeping graphics chip is not shown as cold", SMC.graphics { off[$0] } == 57 && SMC.asleep { off[$0] } && !SMC.asleep { hot[$0] })
            var g = KeepRange(); g.setHigh(200); let top = g; g.setLow(200); let push = g; g.setHigh(0); check("the range stays safe", top.high == 90 && push.low == 87 && push.high == 90 && g.high == 53 && g.low == 50, "\(top) \(push) \(g)")
        }
        do {
            let c = UInt32(controlKey), m = UInt32(cmdKey), both = c | m
            func tap(_ e: [(UInt32?, Double)]) -> UInt32? { var t = ModTap(), out: UInt32?; for (x, at) in e { if let r = t.see(x, at: at) { out = r } }; return out }
            check("Control and Command tapped together are noticed", tap([(c, 0), (both, 0.05), (m, 0.15), (0, 0.2)]) == both && tap([(m, 0), (both, 0.05), (0, 0.2)]) == both)
            check("other keys, clicks, slow holds and single modifiers are not", tap([(c, 0), (both, 0.05), (nil, 0.1), (both, 0.12), (0, 0.2)]) == nil && tap([(c, 0), (both, 0.1), (0, 1.5)]) == nil && tap([(c, 0), (0, 0.1), (m, 0.2), (0, 0.3)]) == nil && tap([(both, 0), (both | UInt32(shiftKey), 0.1), (0, 0.2)]) != both)
            check("the launcher opens with Control and Command", LaunchPrefs().shortcut == Shortcut.tap(controlKey | cmdKey) && LaunchPrefs().shortcut?.text == "⌃⌘")
        }
        check("app wheel starts at the top and goes clockwise", AppRing(4).hit(CGPoint(x: 0, y: 104)) == 0 && AppRing(4).hit(CGPoint(x: 104, y: 0)) == 1 && AppRing(0).hit(CGPoint(x: 0, y: 104)) == nil && AppRing(99).total == AppRing.most)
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
        check("reads screen corners", Launcher.distance(NSPoint(x: 0, y: 899), NSRect(x: 0, y: 0, width: 1440, height: 900), .topLeft) < 3 && Launcher.distance(NSPoint(x: 700, y: 899), NSRect(x: 0, y: 0, width: 1440, height: 900), .topLeft) > 40)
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
            shot(NotchView(model: m, close: {}).background(LinearGradient(colors: [.blue.opacity(0.4), .teal.opacity(0.5)], startPoint: .top, endPoint: .bottom)), CGSize(width: NotchModel.openSize.width + 60, height: open ? NotchModel.openSize.height + 58 : n == "t-message" ? 100 : 70), dir.appendingPathComponent(n + ".png"), dark: true)
        }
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
        Activities.shared.dismiss(); pump(0.4); Prefs.shared.look = NotchLook(); Prefs.shared.look.skin = Skin.presets[1].1; Prefs.shared.look.outline = .accent; notch("s1-gradient", open: true); for (n, k) in Skin.presets where n == "Moonlight" || n == "Clear" { Prefs.shared.look.skin = k; Prefs.shared.look.outline = .off; notch("s1-" + n.lowercased(), open: true); notch("s1-" + n.lowercased() + "-closed") }; Prefs.shared.look.skin = Skin.presets[1].1; Prefs.shared.look.pill = true; notch("s2-pill"); notch("s2-pill-open", open: true); Prefs.shared.look = saved
        shot(LockView().background(Color(red: 0.1, green: 0.2, blue: 0.4)), CGSize(width: 380, height: 260), dir.appendingPathComponent("l1-lock.png"), dark: true); song(false)
        Wheel.shared.set(.convert, files: [URL(fileURLWithPath: "/tmp/photo.png")]); shot(WheelView().background(Color.gray), CGSize(width: 340, height: 340), dir.appendingPathComponent("l2-wheel.png"), dark: true)
        Launcher.shared.apps = AppEntry.scan(["/System/Applications"]); Launcher.shared.layout.sync(Launcher.shared.apps.map(\.id)); let skin = Prefs.shared.launch.skin; Prefs.shared.launch.skin = Skin.presets[1].1
        let ring = Prefs.shared.launch.ring, sys = Launcher.shared.apps.map(\.id); Prefs.shared.launch.ring = Array(sys.prefix(8)); Launcher.shared.cursor = 2; shot(AppWheelView().background(Color.gray), CGSize(width: 400, height: 400), dir.appendingPathComponent("l5-appwheel.png"), dark: true)
        shot(Panel { Text("Fans").font(.headline); KeepEditor() }.padding(20).background(Color(nsColor: .windowBackgroundColor)), CGSize(width: 670, height: 230), dir.appendingPathComponent("l8-fans.png"), dark: true)
        shot(LauncherPage().background(Color(nsColor: .windowBackgroundColor)), CGSize(width: 670, height: 1000), dir.appendingPathComponent("l7-settings.png"), dark: true)
        Prefs.shared.launch.skin = skin; Prefs.shared.launch.ring = Array(sys.prefix(24)); Launcher.shared.cursor = 14; shot(AppWheelView().background(Color.white), CGSize(width: 560, height: 560), dir.appendingPathComponent("l6-appwheel-24.png"), dark: true); Prefs.shared.launch.ring = ring; Prefs.shared.launch.skin = Skin.presets[1].1
        shot(LauncherView(compact: false), CGSize(width: 1280, height: 800), dir.appendingPathComponent("l3-launcher.png"), dark: true); Launcher.shared.query = "cal"; shot(LauncherView(compact: true), CGSize(width: 860, height: 600), dir.appendingPathComponent("l4-search.png"), dark: true); Launcher.shared.query = ""; Prefs.shared.launch.skin = skin
        for x in AppearancePage.Part.allCases { shot(AppearancePage(part: x).background(Color(nsColor: .windowBackgroundColor)), CGSize(width: 670, height: 900), dir.appendingPathComponent("a-\(x.rawValue).png"), dark: true) }
        for g in Feat.Group.allCases { shot(FeaturesPage(group: g).background(Color(nsColor: .windowBackgroundColor)), CGSize(width: 670, height: 1000), dir.appendingPathComponent("f-\(g).png"), dark: true) }
        for g in Feat.Group.allCases { shot(Scroll { ForEach(Feat.allCases.filter { $0.group == g && FeatureOptions.has($0) }) { f in Panel { Text(f.title).font(.headline); FeatureOptions(f: f) } } }.toggleStyle(Trailing()).background(Color(nsColor: .windowBackgroundColor)), CGSize(width: 670, height: 2200), dir.appendingPathComponent("g-\(g).png"), dark: true) }
        shot(CommandView(), CGSize(width: 640, height: 430), dir.appendingPathComponent("k-command.png"), dark: true); shot(RadialView().background(Color.gray), CGSize(width: 340, height: 340), dir.appendingPathComponent("k-radial.png"), dark: true); shot(ScratchView(), CGSize(width: 420, height: 440), dir.appendingPathComponent("k-notes.png"), dark: true)
        shot(ClipView(), CGSize(width: 720, height: 440), dir.appendingPathComponent("k-clips.png"), dark: true); shot(CompanionView().background(Color.gray), CGSize(width: 44, height: 34), dir.appendingPathComponent("k-companion.png"), dark: true)
        let nav = Nav()
        for p in Page.allCases { nav.page = p; if p == .uninstaller { Uninstaller.shared.load(); pump(0.8) }
            shot(Shell(nav: nav), CGSize(width: 860, height: 580), dir.appendingPathComponent("w-\(p.rawValue).png"), dark: p == .temperature || p == .uninstaller) }
    }
    /// Runs the app for a while. Finished objects are let go after each step, as they are after each event in the running app.
    static func pump(_ s: Double) { let end = Date().addingTimeInterval(s); repeat { autoreleasepool { _ = RunLoop.main.run(until: min(end, Date().addingTimeInterval(0.25))) } } while Date() < end }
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
            for p in Page.allCases { MainWindow.shared.show(p); pump(0.3); peak = max(peak, Footprint.now) }
            MainWindow.shared.close(); Launcher.shared.show(); pump(0.8); peak = max(peak, Footprint.now); Launcher.shared.hide()
            Media.shared.apply(song); NotchManager.shared.toggle(); pump(0.5); NotchManager.shared.toggle()
            for k in EarKind.allCases { Activities.shared.present(.ears(name: "Test", k, EarPower(), connected: true)); pump(0.7) }; peak = max(peak, Footprint.now); Activities.shared.dismiss()
            Footprint.release(); pump(2); after.append(Footprint.now)
        } }
        print("INFO memory: at rest \(mb(rest)), highest while in use \(mb(peak)), after each round \(after.map(mb).joined(separator: ", "))")
        SelfTest.check("memory after use", after.last! < limit, mb(after.last!))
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
        ck("media bridge running", Media.shared.listening)
        if Effects.virtual, Media.shared.track == nil { print("SKIP media bridge track: nothing is playing on this virtual Mac") } else { ck("media bridge", Media.shared.track != nil, "track found \(Media.shared.track != nil), art \(Media.shared.art != nil)") }
        if let v = Volume.shared.level { ck("volume read and set (unchanged)", Volume.shared.set(v), "\(v)") } else { print("SKIP volume: output has no volume control") }
        var x: Float = 0
        if Effects.virtual { print("SKIP brightness read: a virtual Mac has no built-in display") } else { ck("brightness read", KeyTap.builtInDisplay.map { onset_display_get($0, &x) } ?? false, "\(x)") }
        if Effects.virtual { print("SKIP keyboard light read: a virtual Mac has no keyboard light") } else { ck("keyboard light read", onset_kbd_get(&x), "\(x)") }
        let was = Switches.micIsMuted(); Switches.shared.setMic(was); ck("microphone switch (unchanged)", Switches.micIsMuted() == was, "muted \(was)")
        let d = onset_dark_get(); onset_dark_set(d); ck("dark mode switch (unchanged)", onset_dark_get() == d, "dark \(d)")
        Battery.shared.loadDetails(); pump(0.1); let b = Battery.shared; if Effects.virtual { print("SKIP battery details: a virtual Mac has no battery") } else { ck("battery details", b.present && b.percent > 0, "\(b.percent)%, \(b.status), \(b.watts ?? 0) W, health \(b.health ?? 0), cycles \(b.cycles ?? 0)") }
        Activities.shared.present(.message(Note(app: "Test", bundle: nil, title: "Hi", body: "There"))); pump(0.6); ck("message card drops down", c.model.shape.height > c.model.notch.height + 30, "\(c.model.shape)")
        Activities.shared.dismiss(); pump(0.3)
        let bar = Prefs.shared.bar; Prefs.shared.bar.on = true; Backdrops.shared.start(); pump(0.4)
        let full = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []).contains { w in w[kCGWindowLayer as String] as? Int == 0 && (w[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } == NSScreen.screens.first.map { CGRect(origin: .zero, size: $0.frame.size) } }
        if full { print("SKIP menu bar layer behind the menu bar: a full-screen app hides the menu bar"); ck("menu bar layer stays away from a full-screen app", Backdrops.shared.windows.first.map { !onscreen($0) } ?? false) } else { ck("menu bar layer sits behind the menu bar", Backdrops.shared.windows.first.map { onscreen($0) && $0.level.rawValue < NSWindow.Level.mainMenu.rawValue && $0.ignoresMouseEvents } ?? false) }; Prefs.shared.bar = bar; pump(0.2); ck("menu bar layer goes away", Backdrops.shared.windows.isEmpty || bar.on)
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
        QuitCheck.run(ck)
        // The wheel, with files on a private board and a made-up pointer, so nothing real is dragged.
        let board = NSPasteboard(name: .init("onset-check-\(getpid())")), photo = URL(fileURLWithPath: "/tmp/photo.png"); board.clearContents(); board.writeObjects([photo as NSURL]); let wheel = Prefs.shared.convert.wheel; Prefs.shared.convert.wheel = true
        let mid = NSPoint(x: f.midX, y: f.midY); var hand = mid; Wheel.pointer = { hand }; Wheel.board = { board }
        Wheel.shared.dragged(.shift); pump(0.8)
        if let w = Wheel.shared.panel {
            let home = w.frame, n = max(1, Wheel.shared.choices.count), edge = 2 * Double.pi / Double(n) / 2
            // The ring between middle and slices, the gap between two slices, just past the edge, and a corner: all were holes.
            let holes = [CGPoint(x: 0, y: 55), CGPoint(x: sin(edge) * 110, y: cos(edge) * 110), CGPoint(x: 165, y: 0), CGPoint(x: 160, y: 160), CGPoint(x: 0, y: -190)]
            let lost = holes.filter { NSWindow.windowNumber(at: NSPoint(x: mid.x + $0.x, y: mid.y + $0.y), belowWindowWithWindowNumber: 0) != w.windowNumber }
            ck("wheel has no holes a file can fall through", lost.isEmpty, "\(lost)")
            for a in stride(from: 0.0, to: 2 * .pi, by: 0.1) { hand = NSPoint(x: mid.x + sin(a) * 180, y: mid.y + cos(a) * 180); Wheel.shared.dragged(.shift) }
            ck("wheel stays put while files go around it", Wheel.shared.panel === w && w.frame == home)
        } else { ck("wheel opens", false) }
        hand = NSPoint(x: mid.x + 320, y: mid.y); Wheel.shared.dragged(.shift); let away = !Wheel.shared.visible; Wheel.shared.dragged(.shift); ck("wheel closes when files are taken away, and stays closed", away && !Wheel.shared.visible)
        Wheel.shared.dragged([]); Wheel.shared.dragged(.shift); ck("pressing the key again brings it back", Wheel.shared.visible); Wheel.shared.reset(); board.releaseGlobally(); Prefs.shared.convert.wheel = wheel; Wheel.pointer = { NSEvent.mouseLocation }; Wheel.board = { NSPasteboard(name: .drag) }
        Outputs.shared.refresh(); print("INFO outputs \(Outputs.shared.list.map(\.name)), launcher shortcut taken \(Launcher.shared.shortcutFailed), real glass \(Glass.native != nil)")
        NotchManager.shared.locked(); pump(0.6)
        ck("lock layer accepts the notch", onscreen(c.panel))
        c.setOpen(true); ck("cannot be opened while locked", !c.model.open)
        Activities.shared.present(.device(name: "Private", symbol: "x", battery: nil, connected: true)); pump(0.2)
        ck("device names hidden while locked", Activities.shared.current?.kind != "device")
        Activities.shared.present(.message(Note(app: "P", bundle: nil, title: "P", body: "P"))); pump(0.2); ck("messages hidden while locked", Activities.shared.current?.kind != "message")
        print("INFO unlocking"); NotchManager.shared.unlocked(); pump(0.6)
        ck("returns after unlock", onscreen(NotchManager.shared.controllers[0].panel) && !Activities.shared.locked)
        var missing: [String] = []
        for (n, t) in Snapshots.alerts { print("INFO showing the \(n) alert"); Activities.shared.present(t, for: 2); pump(0.5); if Activities.shared.current?.kind != t.kind { missing.append(n) } }
        Activities.shared.dismiss(); pump(0.5)
        ck("every alert comes and goes", missing.isEmpty && Activities.shared.current == nil && onscreen(NotchManager.shared.controllers[0].panel), missing.joined(separator: " "))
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

/// Closes the windows of a throwaway app in different ways. No real clicks, so the pointer stays yours.
enum QuitCheck {
    /// The throwaway app itself.
    static func windows() -> Never {
        NSApp.setActivationPolicy(.accessory); let f = NSScreen.main!.visibleFrame; var ws: [NSWindow] = []
        for i in 0..<2 { let w = NSWindow(contentRect: NSRect(x: f.midX - 380 + CGFloat(i) * 400, y: f.midY - 100, width: 360, height: 200), styleMask: [.titled, .closable], backing: .buffered, defer: false); w.title = "Onset check"; w.level = .floating; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; w.isReleasedWhenClosed = false; w.orderFrontRegardless(); ws.append(w) }
        // Its windows show over a full-screen app only if they open before it becomes a regular app, the only kind Onset quits.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NSApp.setActivationPolicy(.regular) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { exit(0) }; NSApp.run(); exit(0)
    }
    static func run(_ ck: (String, Bool, String) -> Void) {
        let pump = Snapshots.pump, k = QuitOnClose.shared; guard AXIsProcessTrusted() else { print("SKIP quit on close: needs Accessibility"); return }
        func open() -> Process? { let p = Process(); p.executableURL = Bundle.main.executableURL; p.arguments = ["--two-windows"]; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; guard (try? p.run()) != nil else { return nil }; pump(2.5); return p }
        func close(_ p: Process, click: Bool, off: CGFloat = 0) -> Bool {
            guard let w = AX.windows(p.processIdentifier).first, let b = AX.element(w.element, kAXCloseButtonAttribute), let f = AXWin(b)?.frame else { return false }
            if click { k.pressed(CGPoint(x: f.midX, y: f.midY)); k.released(CGPoint(x: f.midX + off, y: f.midY)) }
            if off == 0 { w.close() }; return true
        }
        guard let a = open(), AX.windows(a.processIdentifier).count == 2 else { ck("quit on close check app opens", false, ""); return }
        let q = a.processIdentifier
        _ = close(a, click: true, off: 90); ck("letting go off the red button does nothing", !k.watching(q), "")
        let one = close(a, click: true), saw = k.watching(q); pump(1.2); ck("closing one of two windows keeps the app", one && saw && !k.watching(q) && a.isRunning, "saw the click \(saw)")
        let two = close(a, click: true); pump(1.4); ck("the red button on the last window quits the app", two && !a.isRunning, ""); if a.isRunning { a.terminate() }
        guard let b = open() else { return }; _ = close(b, click: false); _ = close(b, click: false); pump(0.3); ck("windows closed any other way do not quit the app", AX.windows(b.processIdentifier).isEmpty && !k.watching(b.processIdentifier) && b.isRunning, ""); b.terminate()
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
        window("command bar", { CommandBar.shared.toggle() }, { CommandBar.shared.toggle() }); window("radial menu", { RadialMenu.shared.toggle() }, { RadialMenu.shared.toggle() }); window("scratchpad", { Scratchpad.shared.toggle() }, { Scratchpad.shared.toggle() }); window("clipboard window", { ClipWindow.shared.toggle() }, { ClipWindow.shared.toggle() })
        CommandBar.shared.show(); for (q, a) in [("2+3*4", "14"), ("10 km in mi", "6.2"), ("safari", "Safari"), ("dark", "Switch light and dark")] { CommandBar.shared.query = q; pump(0.8); check("command bar answers \(q)", CommandBar.shared.list.first?.title.hasPrefix(a) == true || CommandBar.shared.list.contains { $0.title == a }) }; CommandBar.shared.hide()
        let snap = t.file(); check("settings survive a round trip", t.load(snap) && t.file() == snap)
        for f in Feat.allCases { t.set(f, before.contains(f)) }; t.end(); pump(0.5); check("everything shuts down", !Input.shared.running); print(bad == 0 ? "ALL PASS" : "\(bad) FAILED"); return bad == 0
    }
}
