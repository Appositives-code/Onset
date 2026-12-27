import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var item: NSStatusItem?
    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let mates = { NSRunningApplication.runningApplications(withBundleIdentifier: "app.cove.Cove").count }
        if args.contains("--relaunched") { for _ in 0..<60 where mates() > 1 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) } }
        else if !args.contains("--in-place"), Updater.handleLaunch() { exit(0) }
        if mates() > 1 { exit(0) }
        Updater.noteVersion(); ScreenSwitch.shared.repay()
        let s = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        s.button?.image = Self.menuIcon()
        let m = NSMenu()
        m.addItem(withTitle: "Open the Notch", action: #selector(notch), keyEquivalent: "").target = self
        m.addItem(withTitle: "Open the Launcher", action: #selector(launcher), keyEquivalent: "").target = self
        m.addItem(withTitle: "Convert Files…", action: #selector(convert), keyEquivalent: "").target = self
        m.addItem(withTitle: "Take the Tour", action: #selector(tour), keyEquivalent: "").target = self
        m.addItem(.separator())
        for p in Page.menu { let i = m.addItem(withTitle: p == .settings ? "Settings…" : p.title, action: #selector(page(_:)), keyEquivalent: p == .settings ? "," : ""); i.target = self; i.representedObject = p.rawValue }
        m.addItem(.separator()); m.addItem(withTitle: "Quit Onset", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        s.menu = m; item = s
        let main = NSMenu(), a = NSMenuItem(); main.addItem(a); a.submenu = NSMenu()
        a.submenu!.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"); a.submenu!.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"); a.submenu!.addItem(withTitle: "Quit Onset", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let e = NSMenuItem(), em = NSMenu(title: "Edit"); main.addItem(e); e.submenu = em
        em.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z"); em.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z"); em.addItem(.separator())
        em.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"); em.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"); em.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"); em.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = main
        Footprint.start(); Stats.shared.start(); Battery.shared.start(); Volume.shared.start(); Media.shared.start(); Power.shared.start(); CalendarStore.shared.start()
        Inbox.shared.start(); Online.shared.start(); Clipboard.shared.refresh(); Switches.shared.refresh(); if UserDefaults.standard.bool(forKey: "welcomed") { Startup.permitted() }; Cords.shared.start(); NotchManager.shared.start(); Backdrops.shared.start(); Parting.wallpaper(); Launcher.newShortcut(); Launcher.shared.start(); Tools.shared.begin(); InputWatch.shared.refresh(); MenuRoom.shared.refresh()
        LiveWall.shared.start(); WallWords.shared.start(); Skyfall.shared.start(); Playing.shared.start(); Sight.shared.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if !Tour.shared.resume(), !UserDefaults.standard.bool(forKey: "welcomed") { Tour.shared.begin() } }
        if UserDefaults.standard.string(forKey: "tour.at") != nil { return }
        if Updater.justUpdated { MainWindow.shared.nav.tab = .about; MainWindow.shared.show(.settings) }
    }
    /// The horizon from the logo, drawn as a template so macOS colors it to suit the menu bar.
    static func menuIcon() -> NSImage {
        let i = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setStroke(); NSColor.black.setFill()
            let tile = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 1.75, width: 14.5, height: 14.5), xRadius: 4, yRadius: 4); tile.lineWidth = 1.4; tile.stroke()
            tile.addClip(); let arc = NSBezierPath(); arc.appendArc(withCenter: NSPoint(x: 9, y: -2.6), radius: 10, startAngle: 20, endAngle: 160); arc.lineWidth = 2.2; arc.stroke(); return true }
        i.isTemplate = true; i.accessibilityDescription = "Onset"; return i
    }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows v: Bool) -> Bool { MainWindow.shared.show(); return true }
    /// A recording needs a moment to be finished, or the movie would be unreadable.
    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply {
        let film = Recorder.shared.on, sound = SoundTake.shared.began != nil; guard film || sound else { return .terminateNow }; var left = (film ? 1 : 0) + (sound ? 1 : 0), told = false
        let end = { if !told { told = true; s.reply(toApplicationShouldTerminate: true) } }, go = { left -= 1; if left <= 0 { end() } }
        if film { Recorder.shared.stop(quitting: go) }; if sound { SoundTake.shared.stop(quitting: go) }; DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: end); return .terminateLater
    }
    func applicationWillTerminate(_ n: Notification) { Banners.shared.release(); Tools.shared.end(); MicMute.shared.release(); Awake.shared.end(); Power.shared.shutdown(); Media.shared.stop() }
    @objc private func notch() { NotchManager.shared.toggle() }
    @objc private func tour() { Tour.shared.begin() }
    @objc private func launcher() { Launcher.shared.show() }
    @objc private func convert() { MainWindow.shared.show(.convert); ConvertDesk.shared.choose() }
    @objc private func page(_ i: NSMenuItem) { MainWindow.shared.show(Page(rawValue: i.representedObject as! String)) }
}

let args = CommandLine.arguments
// Before anything else: the guard that puts displays back if Onset goes away.
if args.count > 1, args[1] == "--sentry" { Sentry.wait(Array(args.dropFirst(2))) }
if args.count > 1, args[1] == "--display" { guard args.count == 4, let d = UInt32(args[3]) else { exit(2) }; Sentry.change(args[2] == "on", d) }
if args.count > 1, ["--self-test", "--snapshots", "--live-check", "--hands-check", "--idle-check", "--rest-check", "--motion-check", "--memory-check", "--wall-check", "--window-check", "--tools-check", "--fan-check"].contains(args[1]) { // keep every line, and say where a crash happened
    setvbuf(stdout, nil, _IOLBF, 0)
    for s in [SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP] { signal(s) { n in print("crashed with signal \(n)"); Thread.callStackSymbols.prefix(48).forEach { print($0) }; signal(n, SIG_DFL); raise(n) } }
}
if args.count > 3, args[1] == "--words-all" { KeyTap.quiet = true; SelfTest.wordsAll(URL(fileURLWithPath: args[2]), URL(fileURLWithPath: args[3])); exit(0) }
if args.count > 3, args[1] == "--words" { KeyTap.quiet = true; SelfTest.wordsLook(URL(fileURLWithPath: args[2]), URL(fileURLWithPath: args[3])); exit(0) }
if args.count > 1, args[1] == "--self-test" { SelfTest.run(args.count > 2 ? args[2] : nil); exit(SelfTest.failed == 0 ? 0 : 1) }
// Inside Onset, what macOS colors by itself (rows of menus, marked text) is gray too, never blue. This is Onset's own setting, not the Mac's.
UserDefaults.standard.set(-1, forKey: "AppleAccentColor"); UserDefaults.standard.set("0.65 0.65 0.65 Other", forKey: "AppleHighlightColor")
let app = NSApplication.shared
if args.count > 2, args[1] == "--snapshots" { Snapshots.run(to: URL(fileURLWithPath: args[2]), only: args.count > 3 ? args[3] : nil); exit(0) }
if args.count > 1, args[1] == "--live-check" { LiveCheck.run() }
if args.count > 1, args[1] == "--hands-check" { HandsCheck.run(args.count > 2 ? args[2] : "") }
if args.count > 1, args[1] == "--idle-check" { LiveCheck.idle() }
if args.count > 1, args[1] == "--banner-check" { LiveCheck.banners() }
if args.count > 1, args[1] == "--rest-check" { LiveCheck.rest() }
if args.count > 1, args[1] == "--motion-check" { LiveCheck.motion() }
if args.count > 1, args[1] == "--memory-check" { LiveCheck.memory() }
if args.count > 2, args[1] == "--wall-check" { LiveCheck.wall(URL(fileURLWithPath: args[2]), Array(args.dropFirst(3))) }
// The same lines as "sudo powermetrics --samplers smc", to compare the two.
if args.count > 2, args[1] == "--window-check" { LiveCheck.window(URL(fileURLWithPath: args[2]), Array(args.dropFirst(3))) }
if args.count > 1, args[1] == "--temps" { let r = SMC.shared.read(); print(String(format: "Fan: %g rpm\nCPU die temperature: %.2f C\nGPU die temperature: %.2f C", r.fans.first?.rpm ?? 0, r.cpu ?? 0, r.gpu ?? 0)); exit(0) }
// Settings as a file, for a backup or another Mac. Onset must be closed before reading them back in.
if args.count > 2, args[1] == "--export-settings" { do { try Tools.shared.file().write(to: URL(fileURLWithPath: args[2]), options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: args[2]); print("Saved to \(args[2])"); exit(0) } catch { print("That file couldn't be written: \(error.localizedDescription)"); exit(1) } }
if args.count > 2, args[1] == "--import-settings" {
    guard NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").filter({ $0.processIdentifier != getpid() }).isEmpty else { print("Quit Onset first, then try again."); exit(1) }
    guard let d = FileManager.default.contents(atPath: args[2]), Tools.shared.load(d) else { print("That isn't an Onset settings file."); exit(1) }
    UserDefaults.standard.synchronize(); print("Settings read from \(args[2])"); exit(0)
}
if args.count > 2, args[1] == "--screen-check" { ScreenCheck.run(args[2]) }
if args.count > 1, args[1] == "--fan-check" { exit(FanCheck.run() ? 0 : 1) }
if args.count > 1, args[1] == "--tools-check" { exit(ToolsCheck.run() ? 0 : 1) }
let delegate = AppDelegate()
app.delegate = delegate
app.run()
