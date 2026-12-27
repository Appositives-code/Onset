import AppKit
import ServiceManagement
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case home, today, activity, temperature, performance, cleaner, uninstaller, appearance, music, lock, weather, airdrop, wallpaper, assistant, features, utilities, convert, launcher, permissions, settings
    var id: String { rawValue }
    var title: String { self == .lock ? "Lock Screen" : self == .airdrop ? "AirDrop" : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    var symbol: String { ["home": "sun.horizon", "today": "sun.max", "permissions": "hand.raised", "music": "music.note", "lock": "lock", "weather": "cloud.sun", "airdrop": "dot.radiowaves.left.and.right", "assistant": "sparkles", "wallpaper": "photo.fill", "features": "switch.2", "utilities": "wrench.and.screwdriver", "convert": "arrow.triangle.2.circlepath", "launcher": "square.grid.3x3", "appearance": "paintbrush", "activity": "waveform.path.ecg", "temperature": "thermometer.medium", "performance": "gauge.with.dots.needle.50percent", "cleaner": "trash", "uninstaller": "xmark.bin", "settings": "slider.horizontal.3"][rawValue]! }
    /// A tab along the top, and the pages behind it.
    struct Place: Identifiable { let name: String, symbol: String, pages: [Page]; var id: String { name } }
    static let tabs = [
        Place(name: "Home", symbol: "sun.horizon", pages: [.home]),
        Place(name: "Today", symbol: "sun.max", pages: [.today]),
        Place(name: "Notch", symbol: "rectangle.topthird.inset.filled", pages: [.appearance, .music, .weather, .airdrop]),
        Place(name: "Wallpapers", symbol: "photo", pages: [.wallpaper]),
        Place(name: "Lock Screen", symbol: "lock", pages: [.lock]),
        Place(name: "This Mac", symbol: "laptopcomputer", pages: [.activity, .temperature, .performance, .cleaner, .uninstaller]),
        Place(name: "Tools", symbol: "wrench.and.screwdriver", pages: [.features, .convert, .utilities, .launcher]),
        Place(name: "Assistant", symbol: "sparkles", pages: [.assistant])]
    /// Behind the round button beside the tabs.
    static let gear = Place(name: "Settings", symbol: "gearshape.fill", pages: [.settings, .permissions])
    static let places = tabs + [gear]
    /// Its name next to the pages it belongs with.
    var word: String { switch self { case .appearance: return "Look"; case .settings: return "General"; case .features: return "All tools"; default: return title } }
    var hue: Hue { switch self { case .home, .today: return .home; case .activity, .temperature, .performance, .cleaner, .uninstaller: return .mac; case .appearance, .music, .lock, .weather, .airdrop, .wallpaper: return .island; case .assistant, .features, .utilities, .convert, .launcher: return .tools; case .permissions, .settings: return .onset } }
    /// The ones worth a line in the menu bar menu.
    static let menu = allCases.filter { ![.music, .lock, .weather, .airdrop, .permissions].contains($0) }
}
final class Nav: ObservableObject {
    @Published var page: Page = .home
    /// Which part of Appearance to show, and what to look for on the Features page.
    @Published var part = AppearancePage.Part.notch
    @Published var find = ""
    /// Which part of Settings to show.
    @Published var tab = SettingsPage.Part.island
    func go(_ s: Spot) { if let p = s.part { part = p }; if let t = s.tab { tab = t }; find = s.feat?.title ?? ""; page = s.page }
}

final class MainWindow: NSObject, NSWindowDelegate {
    static let shared = MainWindow()
    let nav = Nav(); private var win: NSWindow?, counted = false, closedAt = Date.distantPast
    func show(_ p: Page? = nil) {
        if let p { nav.find = ""; nav.page = p }
        Vista.shared.renew()
        if win == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1060, height: 740), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Onset"; w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isReleasedWhenClosed = false
            w.contentMinSize = NSSize(width: 900, height: 560); [.closeButton, .miniaturizeButton, .zoomButton].forEach { w.standardWindowButton($0)?.isHidden = true }; w.isMovableByWindowBackground = false; w.delegate = self; w.contentView = NSHostingView(rootView: Shell(nav: nav)); w.center(); win = w; restyle()
        }
        if let w = win, !(w.contentView is NSHostingView<Shell>) { w.contentView = NSHostingView(rootView: Shell(nav: nav)) }
        NSApp.setActivationPolicy(.regular); win?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); count(true); restyle()
    }
    /// The window is always dark enough for white words.
    func restyle() {
        guard let w = win else { return }; let f = Prefs.shared.windowSkin.finish, glass = f.glass
        w.isOpaque = !glass; w.backgroundColor = glass ? .clear : .windowBackgroundColor
        w.appearance = NSAppearance(named: .darkAqua); Halo.give(w, corner: 16, glass: glass)
    }
    /// Readings are taken for the window only while some of it can be seen.
    private func count(_ on: Bool) { guard on != counted else { return }; counted = on; Stats.shared.watchers += on ? 1 : -1 }
    func windowDidChangeOcclusionState(_ n: Notification) { guard let w = win else { return }; count(w.isVisible && w.occlusionState.contains(.visible)) }
    func windowWillClose(_ n: Notification) { count(false); Vista.shared.rest(); NSApp.setActivationPolicy(.accessory); closedAt = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in guard let self, Date().timeIntervalSince(self.closedAt) > 55 else { return }; self.letGo(); Footprint.trim() }
    }
    var visible: Bool { win?.isVisible == true }
    func close() { win?.close() }
    /// The window stays, so it opens where it was. Its pages are built again when needed.
    func letGo() { guard let w = win, !w.isVisible, !w.isMiniaturized else { return }; w.contentView = NSView(); Vista.shared.drop() }
}

extension Theme {
    /// The accent, darkened in light mode so text and controls keep their contrast.
    static var accentDeep: Color { let c = Prefs.shared.look.accent; return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? c.ns : c.plain ? RGB(hex: 0x1c1c1c).ns : c.mixed(with: .black, 0.42).ns }) }
}

struct PerformancePage: View {
    @ObservedObject var p = Power.shared
    @ObservedObject var s = Stats.shared
    @State private var pct = 40.0
    private func profile(_ x: Power.Profile) -> some View {
        let on = p.installed && p.profile == x
        return Button { p.apply(x) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Glyph(symbol: x == .balanced ? x.symbol : x.symbol + ".fill", size: 34, on: on); Spacer(); if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 16)).foregroundStyle(Hue.mac.ink) } }
                Text(x.title).font(.system(size: 15, weight: .semibold))
                Text(x.blurb).font(.system(size: 11.5)).foregroundStyle(.secondary).multilineTextAlignment(.leading); Spacer(minLength: 0)
            }.padding(15).frame(maxWidth: .infinity, alignment: .leading).frame(height: 142).card(18, on: on)
        }.buttonStyle(Press())
    }
    var body: some View {
        Scroll {
            Head(t: "Performance")
            if !p.installed { Panel {
                Text("One-time setup").font(.headline)
                Text("macOS only lets an administrator change fans, Low Power Mode and graphics switching. Onset installs a small helper that can do those three things and nothing else.").font(.system(size: 12.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Install helper") { p.install() }.buttonStyle(MainButton()).disabled(p.busy)
            } }
            if let m = p.message { Label(m, systemImage: "exclamationmark.triangle").font(.system(size: 12.5)).foregroundStyle(Theme.ember) }
            Group {
                HStack(spacing: 12) { ForEach(Power.Profile.offered(high: p.highPower != nil)) { profile($0) } }
                #if arch(x86_64)
                if !s.fans.isEmpty { Panel {
                    HStack { Text("Fans").font(.headline); Spacer(); Text(s.fans.map { "\(Int($0.rpm))" }.joined(separator: " and ") + " rpm").foregroundStyle(.secondary).monospacedDigit() }.font(.system(size: 12.5))
                    Segments("Control", Binding(get: { p.keep.on ? 2 : p.fanPercent != nil ? 1 : 0 }, set: { if $0 == 2 { p.setKeep(true) } else { p.setFan($0 == 1 ? pct : nil) } }), [(0, "Automatic"), (1, "Manual"), (2, "Keep a temperature")]).frame(maxWidth: .infinity, alignment: .leading)
                    if p.keep.on { KeepEditor() } else if p.fanPercent != nil { HStack { Slider(value: $pct, in: 0...100, step: 5) { editing in if !editing { p.setFan(pct) } }; Text("\(Int(pct))%").monospacedDigit().frame(width: 40, alignment: .trailing) } }
                    Text("Onset gives control back to macOS if the CPU reaches \(Prefs.shared.temp(92, digits: 0)) or if Onset quits.").font(.system(size: 11.5)).foregroundStyle(.secondary)
                } }
                #endif
                Panel {
                    Toggle(isOn: Binding(get: { p.lowPower }, set: { p.setLowPower($0) })) { label("Low Power Mode", "Slows the processor to save battery and reduce heat") }
                    if p.gpuMode != nil {
                        Divider()
                        HStack { label("Graphics", "Integrated saves power, Radeon is faster"); Spacer()
                            Picker("Graphics", selection: Binding(get: { p.gpuMode ?? 2 }, set: { p.setGPU($0) })) { Text("Automatic").tag(2); Text("Integrated").tag(0); Text("Radeon").tag(1) }.labelsHidden().frame(width: 130, alignment: .trailing) }
                    }
                }.toggleStyle(Trailing())
            }.disabled(!p.installed || p.busy)
            Panel { Toggle(isOn: Binding(get: { p.awake }, set: { p.setAwake($0) })) { label("Keep awake", "Stops the display and Mac from sleeping until you turn this off") } }.toggleStyle(Trailing())
            if p.installed { Button("Remove helper") { p.removeHelper() }.disabled(p.busy) }
        }.onAppear { p.refresh(); if let f = p.fanPercent { pct = f } }.onChange(of: p.fanPercent) { _, n in if let n { pct = n } }
    }
}
/// Settings kept in a file: a copy to move to another Mac, and one put aside before anything big changes.
enum SettingsFile {
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Onset/Backups")
    static func export() -> String? {
        let s = NSSavePanel(); s.nameFieldStringValue = "Onset settings.json"; s.allowedContentTypes = [.json]; guard s.runModal() == .OK, let u = s.url else { return nil }
        do { try Tools.shared.file().write(to: u); return "Saved to \(u.lastPathComponent)." } catch { return "The file couldn't be saved." }
    }
    static func open() -> String? {
        let p = NSOpenPanel(); p.allowedContentTypes = [.json]; if FileManager.default.fileExists(atPath: folder.path) { p.directoryURL = folder }; guard p.runModal() == .OK, let u = p.url else { return nil }
        guard let d = try? Data(contentsOf: u) else { return "That file can't be read." }; keep(); return Tools.shared.load(d) ? "Settings read from \(u.lastPathComponent)." : "That isn't an Onset settings file, so nothing changed."
    }
    /// Puts a copy aside. The last ten stay.
    @discardableResult static func keep(in d: URL = folder) -> URL? {
        let fm = FileManager.default, f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH.mm.ss"; try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        let u = d.appendingPathComponent("Settings \(f.string(from: Date())).json"); guard (try? Tools.shared.file().write(to: u, options: .atomic)) != nil else { return nil }; try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path)
        let all = ((try? fm.contentsOfDirectory(at: d, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent.hasPrefix("Settings ") }.sorted { $0.lastPathComponent > $1.lastPathComponent }; for x in all.dropFirst(10) { try? fm.removeItem(at: x) }; return u
    }
}
/// What changed, told in the app itself.
enum News {
    static let items: [(String, String, String)] = [
        ("leaf", "Only the essentials", "18 tools in place of 75. Face Unlock and every mouse and keyboard tool are gone, and games are left alone."),
        ("play.circle", "Music in the notch", "The player for songs and videos on one tab, your shelf on the other. Right-click the notch to open the app or quit it."),
        ("textformat", "Text on your wallpaper", "The day, the time or your own words, in any font and in clear glass, behind whoever stands out in the picture. Turn it on under Wallpapers."),
        ("bell.badge", "Notifications in the notch", "They come out of the notch, and the Mac's own banners stay away. Click one to open it, or swipe it up."),
        ("lock", "Three Lock Screens", "The cover with lyrics under it, the blurred cover with lyrics beside it, or the album photo across the screen."),
        ("square.3.layers.3d", "Depth on the Lock Screen", "Whoever stands out in your live wallpaper stands in front of the clock, and the lyrics come exactly in time."),
        ("dot.radiowaves.left.and.right", "AirDrop at the edge", "The whole side of the screen opens for a file, and light plays when you send and when something arrives."),
        ("cloud.sun", "Weather at a glance", "The next hours in one row, or the whole day with wind, rain and the sun's path."),
        ("sparkles", "An assistant you talk to", "With Gemini it listens the moment you open it, answers aloud, and you can talk over it. The work happens online, so your Mac stays quick."),
        ("photo.fill", "Live wallpapers", "Real mountains, oceans and stars moving on your desktop, or a video of your own."),
        ("snowflake", "Snow on your desktop", "Snow, rain, autumn leaves and more, over your wallpaper."),
        ("macwindow", "New settings", "Your own wallpaper behind it, the time in front, and everything a tab away on clear glass.")]
}
struct SettingsPage: View {
    enum Part: String, CaseIterable { case island = "Notch", behavior = "Behavior", timer = "Timer", backup = "Backup", about = "About" }
    @ObservedObject var nav = MainWindow.shared.nav
    @ObservedObject var tools = Tools.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var net = Online.shared
    @State private var login = false
    @State private var loginError: String?
    @State private var note: String?
    @State private var sure = false
    @State private var before: Data?
    var body: some View {
        Scroll {
            Head(t: "Settings")
            Choices($nav.tab, Part.allCases.map { ($0, $0.rawValue, nil) })
            switch nav.tab { case .island: island; case .behavior: behavior; case .timer: timer; case .backup: backup; case .about: about }
        }.task { login = await Task.detached { SMAppService.mainApp.status == .enabled }.value }
    }
    @ViewBuilder private var island: some View {
        IslandStage(tall: 128) { Text("This is your notch as it is now").font(.system(size: 13, weight: .medium)).opacity(0.85) }
        Panel {
            Group2("Tell me about")
            Toggle("Upcoming events", isOn: $p.showCalendar); if p.showCalendar { Count("Tell me this long before", $tools.monitor.eventLead, 1...60) { "\($0) min" } }
            Toggle("Charging and low battery", isOn: $p.showPower); Toggle("Remind me to unplug at 80%", isOn: $p.unplugReminder); Toggle("Overheating alert", isOn: $p.heatAlerts)
            Toggle(isOn: $p.showInput) { label("Keyboard language", "Says which one you are typing in when it changes") }
            Toggle(isOn: $p.awayAlerts) { label("Use macOS notifications in full screen", "For timers and Onset's own alerts") }
            Text("These show for a moment near the bottom of the screen.").font(.system(size: 12)).foregroundStyle(.secondary)
        }.toggleStyle(Trailing())
        Panel {
            Group2("In the notch")
            Toggle("Music and video", isOn: $p.showMedia)
            Toggle(isOn: $p.showMessages) { label("Messages, mail and other notifications", "Click one to open it, or swipe it up. Needs Accessibility access") }
            if p.showMessages { Toggle(isOn: $p.hideBanners) { label("Notifications only in the notch", "The Mac's own banners no longer appear. Notification Center keeps them all") }; if p.hideBanners { Toggle(isOn: $p.hideAlerts) { label("Alerts that wait for an answer too", "Click one in the notch to open its app. Calls, AirDrop, macOS itself and muted apps still appear at the top right") } }; Toggle("Show message text", isOn: $p.messagePreviews) }
            if !p.mutedApps.isEmpty { HStack { label("Muted apps", p.mutedApps.joined(separator: ", ")); Spacer(); Button("Unmute all") { p.mutedApps = [] }.controlSize(.small) } }
            Divider()
            Toggle(isOn: $p.showDevices) { label("Headphones and Bluetooth devices", "When they connect, and how full they are") }
        }.toggleStyle(Trailing())
        Panel { Toggle(isOn: $p.lockScreen) { label("Lock Screen", "Shows what is playing there") } }.toggleStyle(Trailing())
    }
    @ViewBuilder private var behavior: some View {
        Panel {
            Group2("The notch")
            Toggle(isOn: $p.openOnHover) { label("Open by itself", "When the pointer rests on it, or with a two-finger swipe down") }; Toggle("Show on every display", isOn: $p.allDisplays); Toggle("Hide in full screen", isOn: $p.hideFullscreen)
            Toggle("Hide until the pointer is there", isOn: $p.hideWhenIdle)
            Text("Point at the notch or click it to open it. A two-finger swipe up closes it. Drag files onto it to keep them on the shelf. Everything else is in the app.").font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.toggleStyle(Trailing())
        Panel {
            Group2("Onset")
            Toggle("Open Onset at login", isOn: Binding(get: { login }, set: { on in
                do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; loginError = nil } catch { loginError = "macOS refused that change. Move Onset to Applications and try again." }
                login = SMAppService.mainApp.status == .enabled }))
            if let e = loginError { Text(e).font(.system(size: 12)).foregroundStyle(Theme.ember) }
            Toggle(isOn: $p.clipboardOn) { label("Clipboard history", "Last 20 text copies, kept in memory only") }; Toggle("Show temperatures in Fahrenheit", isOn: $p.fahrenheit)
        }.toggleStyle(Trailing())
        Panel { HStack { label("Permissions", "What macOS allows, and what each one is for"); Spacer(); Button("Review") { nav.page = .permissions }.controlSize(.small) }; Divider(); HStack { label("Every optional tool", "Search them, switch them on and set their shortcuts"); Spacer(); Button("Features") { nav.page = .features }.controlSize(.small) } }
    }
    private var timer: some View {
        Panel {
            Toggle(isOn: $tools.tools.ringAgain) { label("Keep ringing", "Repeats the sound for up to a minute, or until you stop it") }
            Divider(); Group2("Timer buttons")
            ForEach(tools.tools.timers.indices, id: \.self) { i in Count(["First", "Second", "Third", "Fourth", "Fifth"][min(i, 4)], $tools.tools.timers[i], 1...600) { "\($0) min" } }
            Divider(); Group2("Focus rounds")
            Count("Focus", $tools.tools.rounds.focus, 5...120) { "\($0) min" }; Count("Short break", $tools.tools.rounds.short, 1...30) { "\($0) min" }; Count("Long break", $tools.tools.rounds.long, 5...60) { "\($0) min" }
            Count("Long break after", $tools.tools.rounds.every, 2...10) { "\($0) rounds" }; Count("Finish after", $tools.tools.rounds.total, 1...16) { "\($0) rounds" }
        }.toggleStyle(Trailing())
    }
    @ViewBuilder private var backup: some View {
        Panel {
            HStack { label("Settings file", "Every setting and shortcut, to keep or to move to another Mac"); Spacer(); Button("Import…") { note = SettingsFile.open() ?? note }; Button("Export…") { note = SettingsFile.export() ?? note } }.controlSize(.small)
            Divider()
            HStack { label("Start over", "Turns every tool off and puts all settings back."); Spacer(); if before != nil { Button("Undo") { if let b = before { _ = tools.load(b); before = nil; note = "Your settings are back." } } }; Button("Reset…") { sure = true } }.controlSize(.small)
            if let n = note { Text(n).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }.alert("Put every setting back?", isPresented: $sure) { Button("Reset", role: .destructive) { before = tools.file(); let u = SettingsFile.keep(); tools.reset(); note = u == nil ? "Settings are back to how Onset starts out." : "Settings are back to how Onset starts out. A copy of yours is in Backups." }; Button("Cancel", role: .cancel) {} } message: { Text("A copy of your settings is saved first, so you can bring them back.") }
        Panel { HStack { label("Introduction", "The hello, the first steps and the short tour, in the notch"); Spacer(); Button("Show again") { Tour.shared.begin() }.controlSize(.small) }; Divider(); HStack { label("Backups", "Copies put aside before a reset or an import. The last ten stay."); Spacer(); Button("Show in Finder") { try? FileManager.default.createDirectory(at: SettingsFile.folder, withIntermediateDirectories: true); NSWorkspace.shared.open(SettingsFile.folder) }.controlSize(.small) } }
    }
    @ViewBuilder private var about: some View {
        let version = Updater.info(Bundle.main.bundleURL)?.version ?? ""
        if Updater.justUpdated { Panel {
            Label("Onset is now version \(version)", systemImage: "checkmark.circle.fill").font(.system(size: 13, weight: .semibold)); Text("Your settings are unchanged.").font(.system(size: 12.5)).foregroundStyle(.secondary)
            if !KeyTap.trusted, p.showMessages { HStack { Text("macOS wants you to allow Accessibility again for this version.").font(.system(size: 12.5)).foregroundStyle(.secondary); Spacer(); Button("Permissions") { nav.page = .permissions }.controlSize(.small) } }
        } }
        Panel {
            HStack { label("Onset \(version)", net.status ?? (net.found != nil ? "The update is made for this Mac's \(Chip.here.title) chip" : Online.available ? "Updates replace the app and keep your settings" : "To update, open a newer Onset disk image and double-click Onset")); Spacer()
                if net.busy { ProgressView().controlSize(.small) }
                else if let f = net.found { if let p = f.page { Button("Details") { NSWorkspace.shared.open(p) }.controlSize(.small) }; Button("Update to \(f.version)") { net.install() }.buttonStyle(MainButton()).controlSize(.small) }
                else if Online.available { Button("Check for updates") { net.check() }.controlSize(.small) } }
            if Online.available { Toggle(isOn: $p.autoCheck) { label("Check automatically", "Asks GitHub once a day. Nothing installs until you choose to.") } }
        }.toggleStyle(Trailing())
        Panel {
            Group2("What's new")
            ForEach(Array(News.items.enumerated()), id: \.offset) { i, x in if i > 0 { Divider().padding(.leading, 42) }; HStack(alignment: .top, spacing: 12) { Glyph(symbol: x.0, size: 30); label(x.1, x.2) } }
        }
        Panel { Group2("Private by default"); Text("Onset has no accounts, tracking or ads. It goes online only for things you switch on or start: the forecast, words for songs, the assistant, app updates, the speed test, and its own check for a new version.").font(.system(size: 12.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    }
    private func side(_ t: String, _ b: Binding<Readout>) -> some View { HStack { Text(t).font(.system(size: 13)); Spacer(); Picker(t, selection: b) { ForEach(Readout.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 170, alignment: .trailing) } }
    static var fullDisk: Bool { FileManager.default.isReadableFile(atPath: "/Library/Application Support/com.apple.TCC/TCC.db") }
}
