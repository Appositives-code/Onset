import AppKit
import AVFoundation
import Carbon.HIToolbox
import SwiftUI

// MARK: Command bar

struct Command: Identifiable {
    let id: String, title: String, note: String, symbol: String; var icon: NSImage?; var score = 0; var stays = false; let run: () -> Void
}
/// One field that finds apps, windows, files, notes, commands and answers.
final class CommandBar: ObservableObject {
    static let shared = CommandBar()
    static let sources = [("apps", "Apps"), ("windows", "Open windows"), ("menus", "Menu commands of the front app"), ("tools", "Onset tools"), ("scripts", "My scripts"), ("math", "Sums and units"), ("clips", "Clipboard"), ("files", "Files"), ("emoji", "Emoji"), ("web", "Web search")]
    @Published var query = "" { didSet { if query != oldValue { index = 0; search() } } }
    @Published var index = 0
    @Published private(set) var list: [Command] = []
    private var panel: KeyPanel?, front: NSRunningApplication?, menus: [Command] = [], scripts: [Command] = [], windows: [WinItem] = [], apps: [AppEntry] = [], files: NSMetadataQuery?, watch: Any?, wait: DispatchWorkItem?
    func toggle() { panel == nil ? show() : hide() }
    /// Straight to the emoji.
    func emoji() { if panel == nil { show() }; query = ":" }
    /// Emoji show as a grid, this many in a row.
    static let across = 12
    var grid: Bool { query.hasPrefix(":") }
    /// For pictures only.
    func preview(_ q: String, _ l: [Command]) { query = q; list = l; index = 0 }
    func show() {
        front = NSWorkspace.shared.frontmostApplication; query = ""; index = 0; menus = []; windows = has("windows") ? WinItem.all() : []; scripts = has("scripts") ? Scripts.commands : []
        let p = KeyPanel.make(NSSize(width: 640, height: 430), CommandView()); p.onClose = { [weak self] in self?.hide() }; p.onKey = { [weak self] in self?.key($0) ?? false }; panel = p; p.makeKeyAndOrderFront(nil); search()
        DispatchQueue.global(qos: .userInitiated).async { let a = AppEntry.scan(["/Applications", "/System/Applications", "/System/Cryptexes/App/System/Applications", NSHomeDirectory() + "/Applications"]); DispatchQueue.main.async { self.apps = a; self.search() } }
        if has("menus"), let f = front, AXIsProcessTrusted() { DispatchQueue.global(qos: .userInitiated).async { let m = Self.read(f); DispatchQueue.main.async { if self.panel != nil { self.menus = m; self.search() } } } }
    }
    func hide() { let p = panel; panel = nil; p?.onClose = nil; p?.orderOut(nil); wait?.cancel(); files?.stop(); files = nil; menus = []; windows = [] }
    private func has(_ s: String) -> Bool { !Tools.shared.tools.barOff.contains(s) }
    /// Every menu command of an app, with where it lives.
    private static func read(_ a: NSRunningApplication) -> [Command] {
        let e = AXUIElementCreateApplication(a.processIdentifier); AXUIElementSetMessagingTimeout(e, 0.5); var out: [Command] = []; guard let bar = AX.element(e, kAXMenuBarAttribute) else { return [] }
        func walk(_ m: AXUIElement, _ path: [String], _ depth: Int) {
            guard depth < 5, out.count < 1500 else { return }
            for i in AX.elements(m, kAXChildrenAttribute) {
                if AX.string(i, kAXRoleAttribute) == kAXMenuRole { walk(i, path, depth + 1); continue }
                guard let t = AX.string(i, kAXTitleAttribute), !t.isEmpty else { continue }; let sub = AX.elements(i, kAXChildrenAttribute)
                if !sub.isEmpty { walk(i, path + [t], depth + 1) } else if AX.bool(i, kAXEnabledAttribute) { out.append(Command(id: "menu:" + (path + [t]).joined(separator: ">"), title: t, note: path.joined(separator: " › "), symbol: "filemenu.and.selection") { a.activate(); AXUIElementPerformAction(i, kAXPressAction as CFString) }) }
            }
        }
        for i in AX.elements(bar, kAXChildrenAttribute).dropFirst() { walk(i, [AX.string(i, kAXTitleAttribute) ?? ""], 0) }
        return out
    }
    private func search() {
        guard panel != nil else { return }; let raw = query, q = raw.trimmingCharacters(in: .whitespaces), t = Tools.shared; var out: [Command] = []
        if grid { files?.stop(); files = nil; wait?.cancel(); let k = q == ":" ? Array(Emoji.all.prefix(480)) : Array(Emoji.find(q).prefix(240)); list = k.map(Self.emoji); index = min(index, max(0, list.count - 1)); return }
        func add(_ l: [Command], _ bias: Int = 0, _ most: Int = 6) {
            out += Array(l.compactMap { c -> Command? in
                var c = c; let alias = t.tools.barAliases.first { $0.key.caseInsensitiveCompare(q) == .orderedSame }?.value == c.id ? 1500 : nil
                guard let s = alias ?? Fuzzy.score(q, c.title) ?? (q.count > 3 ? Fuzzy.score(q, c.note + " " + c.title).map { $0 - 250 } : nil) else { return nil }; c.score = s + bias + min(150, (t.tools.barUses[c.id] ?? 0) * 12); return c }.sorted { $0.score > $1.score }.prefix(most))
        }
        if has("apps") { add(apps.map { a in Command(id: "app:" + a.id, title: a.name, note: NSRunningApplication.runningApplications(withBundleIdentifier: a.id).isEmpty ? "App" : "Open", symbol: "app", icon: nil) { NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: a.path), configuration: .init()) } }, 60, q.isEmpty ? 5 : 6) }
        if has("windows"), !q.isEmpty { add(windows.filter { !$0.title.isEmpty }.map { w in Command(id: "win:" + w.id, title: w.title, note: w.app.localizedName ?? "", symbol: "macwindow", icon: w.icon) { w.win?.focus() } }, 20, 4) }
        if has("tools") { add(ToolList.all, 40, q.isEmpty ? 6 : 6) }
        if has("scripts"), !q.isEmpty { add(scripts, 50, 5) }
        if !q.isEmpty {
            if has("math") {
                if let c = Calc.convert(q) { let s = Calc.text((c.value * 1e6).rounded() / 1e6) + " " + c.unit; out.append(Command(id: "math", title: s, note: "Return copies it", symbol: "arrow.left.arrow.right", score: 3000) { Self.copy(s) }) }
                else if let v = Calc.value(q) { let s = Calc.text(v); out.append(Command(id: "math", title: s, note: "Return copies it", symbol: "equal", score: 3000) { Self.copy(s) }) }
            }
            if has("menus") { add(menus, -40, 5) }
            if has("clips"), q.count > 2 { out += Clipboard.shared.clips.filter { $0.text.localizedStandardContains(q) || $0.label?.localizedStandardContains(q) == true }.prefix(3).map { c in Command(id: "clip:\(c.id)", title: c.label ?? String(c.line.prefix(80)), note: "Clipboard", symbol: "doc.on.clipboard", score: 250) { ClipWindow.shared.use(c) } } }
            if has("emoji"), q.count > 1 { out += Emoji.find(q).prefix(3).map(Self.emoji) }
            if q.hasPrefix("http://") || q.hasPrefix("https://") || q.range(of: "^[a-z0-9-]+(\\.[a-z0-9-]+)+(/\\S*)?$", options: [.regularExpression, .caseInsensitive]) != nil, let u = URL(string: q.contains("://") ? q : "https://" + q) { out.append(Command(id: "url", title: "Open \(q)", note: "Website", symbol: "safari", score: 800) { NSWorkspace.shared.open(u) }) }
            if has("web"), let u = Skill.google(q) { out.append(Command(id: "web", title: "Search the web for “\(q)”", note: "Google", symbol: "magnifyingglass", score: -500) { NSWorkspace.shared.open(u) }) }
        }
        list = Array(out.sorted { $0.score > $1.score }.prefix(40)); index = min(index, max(0, list.count - 1)); if has("files") { lookForFiles(q) }
    }
    /// Uses the Mac's own search index, a moment after typing stops.
    private func lookForFiles(_ q: String) {
        wait?.cancel(); files?.stop(); files = nil; guard q.count > 2, !q.hasPrefix(":") else { return }
        let w = DispatchWorkItem { [weak self] in
            guard let self, self.panel != nil else { return }; let m = NSMetadataQuery(); m.predicate = NSPredicate(format: "kMDItemFSName CONTAINS[cd] %@ AND kMDItemContentType != 'com.apple.application-bundle'", q); m.searchScopes = [NSMetadataQueryUserHomeScope]; m.sortDescriptors = [NSSortDescriptor(key: NSMetadataItemFSContentChangeDateKey, ascending: false)]
            if let o = self.watch { NotificationCenter.default.removeObserver(o) }
            self.watch = NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: m, queue: .main) { [weak self, weak m] _ in
                guard let self, let m, self.panel != nil, self.query.trimmingCharacters(in: .whitespaces) == q else { return }; m.stop()
                let f = (0..<min(60, m.resultCount)).compactMap { (m.result(at: $0) as? NSMetadataItem)?.value(forAttribute: NSMetadataItemPathKey) as? String }.filter { !$0.contains("/Library/") && !$0.contains("/node_modules/") && !$0.contains("/.") }.prefix(6)
                self.list = self.list.filter { !$0.id.hasPrefix("file:") } + f.map { p in Command(id: "file:" + p, title: (p as NSString).lastPathComponent, note: ((p as NSString).deletingLastPathComponent as NSString).abbreviatingWithTildeInPath, symbol: "doc", icon: NSWorkspace.shared.icon(forFile: p)) { NSWorkspace.shared.open(URL(fileURLWithPath: p)) } }
            }
            self.files = m; m.start()
        }
        wait = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: w)
    }
    static func emoji(_ e: (String, String)) -> Command { Command(id: "emoji:" + e.0, title: e.0 + "  " + e.1, note: "Emoji", symbol: "face.smiling", score: 240) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { Clipboard.shared.paste { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(e.0, forType: .string) } } } }
    static func copy(_ s: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string); Banner.shared.show("Copied", symbol: "doc.on.clipboard") }
    func use(_ c: Command) { if !["math", "web", "url"].contains(c.id), !c.id.hasPrefix("clip:"), !c.id.hasPrefix("win:") { Tools.shared.tools.barUses[c.id, default: 0] += 1 }; hide(); c.run() }
    private func key(_ e: NSEvent) -> Bool {
        let f = e.modifierFlags.intersection([.command, .option, .control, .shift])
        switch Int(e.keyCode) {
        case kVK_Escape: if query.isEmpty { hide() } else { query = "" }
        case kVK_DownArrow: index = min(max(0, list.count - 1), index + (grid ? Self.across : 1))
        case kVK_UpArrow: index = max(0, index - (grid ? Self.across : 1))
        case kVK_RightArrow where grid: index = min(max(0, list.count - 1), index + 1)
        case kVK_LeftArrow where grid: index = max(0, index - 1)
        case kVK_Return where f == .command: if list.indices.contains(index), list[index].id.hasPrefix("file:") { let p = String(list[index].id.dropFirst(5)); hide(); NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) }
        case kVK_Return, kVK_ANSI_KeypadEnter: if list.indices.contains(index) { use(list[index]) }
        default: if f == .command, let n = Int(e.charactersIgnoringModifiers ?? ""), n > 0, list.indices.contains(n - 1) { use(list[n - 1]); return true }; return false
        }
        return true
    }
}
struct CommandView: View {
    @ObservedObject var b = CommandBar.shared
    @FocusState private var typing: Bool
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) { Image(systemName: "command").foregroundStyle(Theme.accent); TextField("Search, calculate or run anything", text: $b.query).textFieldStyle(.plain).font(.system(size: 19)).focused($typing) }.padding(.horizontal, 20).frame(height: 60)
            Divider().overlay(.white.opacity(0.1))
            if b.grid { emoji } else { ScrollViewReader { r in ScrollView(showsIndicators: false) { LazyVStack(spacing: 2) { ForEach(Array(b.list.enumerated()), id: \.element.id) { i, c in
                HStack(spacing: 11) {
                    Group { if let m = c.icon { Image(nsImage: m).resizable() } else if c.id.hasPrefix("app:"), let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: String(c.id.dropFirst(4))) { Image(nsImage: NSWorkspace.shared.icon(forFile: u.path)).resizable() } else { Image(systemName: c.symbol).font(.system(size: 15)).foregroundStyle(Theme.accent) } }.frame(width: 24, height: 24)
                    Text(c.title).lineLimit(1).truncationMode(.middle).font(.system(size: c.id == "math" ? 18 : 14, weight: c.id == "math" ? .semibold : .regular)); Spacer(); Text(c.note).font(.system(size: 11.5)).foregroundStyle(Theme.dim).lineLimit(1)
                }.padding(.horizontal, 12).frame(height: 40).background(i == b.index ? Theme.accent.opacity(0.28) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle()).onTapGesture { b.use(c) }.modifier(Lift(path: c.id.hasPrefix("file:") ? String(c.id.dropFirst(5)) : nil)).id(c.id)
            } }.padding(8) }.onChange(of: b.index) { _, i in if b.list.indices.contains(i) { r.scrollTo(b.list[i].id) } } } }
        }.frame(width: 640, height: 430).modifier(PanelBack()).onAppear { typing = true }
    }
    private var emoji: some View {
        VStack(spacing: 0) {
            ScrollViewReader { r in ScrollView(showsIndicators: false) { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: CommandBar.across), spacing: 4) { ForEach(Array(b.list.enumerated()), id: \.element.id) { i, c in
                Text(String(c.id.dropFirst(6))).font(.system(size: 26)).frame(maxWidth: .infinity).frame(height: 44).background(i == b.index ? Theme.accent.opacity(0.3) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle()).onTapGesture { b.use(c) }.help(String(c.title.dropFirst(String(c.id.dropFirst(6)).count + 2))).id(c.id)
            } }.padding(10) }.onChange(of: b.index) { _, i in if b.list.indices.contains(i) { r.scrollTo(b.list[i].id) } } }
            Divider().overlay(.white.opacity(0.1))
            Text(b.list.indices.contains(b.index) ? String(b.list[b.index].title.dropFirst(String(b.list[b.index].id.dropFirst(6)).count + 2)).capitalized : "Nothing matches").font(.system(size: 12)).foregroundStyle(Theme.dim).frame(height: 32)
        }
    }
}
/// Lets a file be dragged out of a list.
struct Lift: ViewModifier { let path: String?; func body(content: Content) -> some View { if let p = path { content.onDrag { NSItemProvider(object: URL(fileURLWithPath: p) as NSURL) } } else { content } } }
enum Emoji {
    /// Names come from the Mac itself, so new emoji work as soon as macOS knows them.
    static let all: [(String, String)] = {
        [0x1F600...0x1F64F, 0x1F90C...0x1F93A, 0x1F970...0x1F97A, 0x1F440...0x1F4AF, 0x1F300...0x1F43F, 0x1F4B0...0x1F5FF, 0x1F680...0x1F6FF, 0x1F900...0x1F90B, 0x1F93B...0x1F96F, 0x1F97B...0x1F9FF, 0x1FA70...0x1FAFF, 0x2600...0x27BF].flatMap { $0 }.compactMap { UnicodeScalar($0) }.filter { $0.properties.isEmoji && !$0.properties.isEmojiModifier }.compactMap { s in s.properties.name.map { (s.properties.isEmojiPresentation ? String(s) : String(s) + "\u{FE0F}", $0.lowercased().replacingOccurrences(of: " face", with: "").replacingOccurrences(of: "heavy black heart", with: "red heart")) } }
    }()
    static func find(_ q: String) -> [(String, String)] { let k = q.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ": ")); guard k.count > 1 else { return [] }; return all.compactMap { e in Fuzzy.score(k, e.1).flatMap { $0 >= 400 ? (e, $0) : nil } }.sorted { $0.1 > $1.1 }.map(\.0) }
}

/// Every one-click action, shared by the command bar, the radial menu and the notch.
enum ToolList {
    static func dark() { let s = Switches.shared; s.refresh(); s.setDark(!s.dark) }
    private static func finder(_ k: String, _ now: Bool) { DispatchQueue.global().async { run("/usr/bin/defaults", ["write", "com.apple.finder", k, "-bool", now ? "false" : "true"]); run("/usr/bin/killall", ["Finder"]) } }
    private static func reads(_ k: String, _ d: Bool) -> Bool { CFPreferencesAppSynchronize("com.apple.finder" as CFString); return CFPreferencesCopyAppValue(k as CFString, "com.apple.finder" as CFString) as? Bool ?? d }
    static func emptyTrash() { let a = NSAlert(); a.messageText = "Empty the Trash?"; a.informativeText = "Everything in it is deleted permanently."; a.addButton(withTitle: "Empty Trash"); a.addButton(withTitle: "Cancel"); NSApp.activate(ignoringOtherApps: true); guard a.runModal() == .alertFirstButtonReturn else { return }; DispatchQueue.global().async { let r = run("/usr/bin/osascript", ["-e", "tell application \"Finder\" to empty trash"]); if r.code != 0 { DispatchQueue.main.async { Banner.shared.show("Finder couldn't empty the Trash", symbol: "trash.slash") } } } }
    static func ejectAll() {
        let v = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsEjectableKey, .volumeIsInternalKey], options: .skipHiddenVolumes) ?? []).filter { let r = try? $0.resourceValues(forKeys: [.volumeIsEjectableKey, .volumeIsInternalKey]); return r?.volumeIsEjectable == true || (r?.volumeIsInternal == false && $0.path.hasPrefix("/Volumes/")) }
        guard !v.isEmpty else { Banner.shared.show("Nothing to eject", symbol: "eject"); return }
        DispatchQueue.global().async { let bad = v.filter { (try? NSWorkspace.shared.unmountAndEjectDevice(at: $0)) == nil }; DispatchQueue.main.async { Banner.shared.show(bad.isEmpty ? "Ejected" : "\(bad[0].lastPathComponent) is in use", symbol: bad.isEmpty ? "eject" : "exclamationmark.triangle") } }
    }
    static var all: [Command] {
        let t = Tools.shared
        var l = [Command(id: "dark", title: "Switch light and dark", note: "Appearance", symbol: "moon.fill", run: dark), Command(id: "mic", title: "Mute or unmute the microphone", note: "Sound", symbol: "mic.slash") { MicMute.shared.toggle() }, Command(id: "awake", title: "Keep awake", note: "Energy", symbol: "cup.and.saucer") { Power.shared.setAwake(!Power.shared.awake); Banner.shared.show(Power.shared.awake ? "Staying awake" : "Your Mac can sleep", symbol: "cup.and.saucer") },
                 Command(id: "lock", title: "Lock the screen", note: "System", symbol: "lock") { onset_lock_screen() }, Command(id: "off", title: "Turn the display off", note: "System", symbol: "display") { Switches.shared.displayOff() }, Command(id: "saver", title: "Start the screen saver", note: "System", symbol: "sparkles.tv") { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app")) },
                 Command(id: "trash", title: "Empty the Trash", note: "Files", symbol: "trash", run: emptyTrash), Command(id: "eject", title: "Eject all disks", note: "Files", symbol: "eject", run: ejectAll), Command(id: "hidden", title: "Show or hide hidden files", note: "Files", symbol: "eye.slash") { finder("AppleShowAllFiles", reads("AppleShowAllFiles", false)) }, Command(id: "desktop", title: "Show or hide desktop icons", note: "Files", symbol: "menubar.dock.rectangle") { finder("CreateDesktop", reads("CreateDesktop", true)) },
                 Command(id: "launcher", title: "Open the launcher", note: "Onset", symbol: "square.grid.3x3") { Launcher.shared.show() }, Command(id: "convert", title: "Convert files", note: "Onset", symbol: "arrow.triangle.2.circlepath") { MainWindow.shared.show(.convert); ConvertDesk.shared.choose() }, Command(id: "notch", title: "Open the notch", note: "Onset", symbol: "rectangle.topthird.inset.filled") { NotchManager.shared.toggle() }]
        l += Act.all.filter { t.has($0.feat) && !["switch.windows", "switch.app", "bar.open"].contains($0.id) }.map { a in Command(id: "act:" + a.id, title: a.title, note: t.shortcuts[a.id]?.text ?? a.feat.title, symbol: a.feat.symbol, run: a.run) }
        l += Page.allCases.map { p in Command(id: "page:" + p.rawValue, title: p.title, note: "Onset window", symbol: p.symbol) { MainWindow.shared.show(p) } }
        return l
    }
}

// MARK: Apps, processes, packages

enum Quitter {
    static func apps() -> [NSRunningApplication] { NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() && $0.bundleIdentifier != "com.apple.finder" }.sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending } }
    static func all() { apps().forEach { $0.terminate() } }
}
final class Procs: ObservableObject {
    static let shared = Procs()
    @Published var list: [Proc] = []
    @Published var busy = false
    func refresh() {
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let me = Int(getuid())
            let l = String(decoding: run("/bin/ps", ["-Aceo", "pid=,uid=,pcpu=,rss=,comm=", "-r"]).out, as: UTF8.self).split(separator: "\n").compactMap { l -> Proc? in let f = l.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true); guard f.count == 5, let i = Int32(f[0]), let u = Int(f[1]) else { return nil }; return Proc(id: i, name: f[4].trimmingCharacters(in: .whitespaces), cpu: Double(f[2].replacingOccurrences(of: ",", with: ".")) ?? 0, memory: (Int64(f[3]) ?? 0) * 1024, mine: u == me) }
            DispatchQueue.main.async { self.list = l; self.busy = false }
        }
    }
    /// Asks politely first and only then insists. The name is checked again so a reused number never stops the wrong thing.
    func stop(_ pid: Int32, name: String, force: Bool) {
        guard pid > 1, pid != getpid() else { return }; let now = String(decoding: run("/bin/ps", ["-o", "comm=", "-c", "-p", "\(pid)"]).out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard now.hasPrefix(name.prefix(9)) else { refresh(); return }
        if kill(pid, force ? SIGKILL : SIGTERM) != 0 { Banner.shared.show("macOS protects \(name)", symbol: "lock") }; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.refresh() }
    }
}

/// Finds newer versions using each app's own update feed, the App Store and Homebrew.
final class AppUpdates: ObservableObject {
    static let shared = AppUpdates()
    struct Update: Identifiable, Equatable { let id: String, name: String, path: String, have: String, new: String, from: String, page: String }
    @Published private(set) var list: [Update] = []
    @Published private(set) var busy = false
    @Published private(set) var checked: Date?
    private var timer: Timer?
    func start() { timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in self?.due() }; timer?.tolerance = 600; DispatchQueue.main.asyncAfter(deadline: .now() + 40) { self.due() } }
    func stop() { timer?.invalidate(); timer = nil }
    private func due() { let l = UserDefaults.standard.double(forKey: "t.updatesAt"); if Tools.shared.has(.appUpdates), Date().timeIntervalSince1970 - l > Double(max(1, Tools.shared.tools.updateDays)) * 86400 { check(tell: true) } }
    func check(tell: Bool = false) {
        guard !busy else { return }; busy = true; let skip = Set(Tools.shared.tools.updateSkip)
        Task.detached {
            let apps = AppEntry.scan(["/Applications", NSHomeDirectory() + "/Applications"]).filter { !skip.contains($0.id) && !$0.id.hasPrefix("com.apple.") && $0.id != "app.cove.Cove" }
            let l = await withTaskGroup(of: Update?.self) { g -> [Update] in
                var out: [Update] = [], it = apps.makeIterator(); for _ in 0..<8 { if let a = it.next() { g.addTask { await Self.look(a) } } }
                while let r = await g.next() { if let r { out.append(r) }; if let a = it.next() { g.addTask { await Self.look(a) } } }; return out
            }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            await MainActor.run { let fresh = l.count > self.list.count; self.list = l; self.busy = false; self.checked = Date(); UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "t.updatesAt"); if tell, fresh { Banner.shared.show(l.count == 1 ? "\(l[0].name) has an update" : "\(l.count) apps have updates", symbol: "arrow.down.app") } }
        }
    }
    private static func get(_ u: URL) async -> Data? { var r = URLRequest(url: u, timeoutInterval: 12); r.setValue("Mozilla/5.0 (Macintosh)", forHTTPHeaderField: "User-Agent"); guard let (d, p) = try? await URLSession.shared.data(for: r), (p as? HTTPURLResponse)?.statusCode == 200, d.count < 8_000_000 else { return nil }; return d }
    private static func look(_ a: AppEntry) async -> Update? {
        guard let b = Bundle(path: a.path), let have = b.infoDictionary?["CFBundleShortVersionString"] as? String else { return nil }
        if FileManager.default.fileExists(atPath: a.path + "/Contents/_MASReceipt/receipt") {
            let land = Locale.current.region?.identifier.lowercased() ?? "us"
            guard let u = URL(string: "https://itunes.apple.com/lookup?bundleId=\(a.id)&country=\(land)&entity=macSoftware"), let d = await get(u), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let r = (o["results"] as? [[String: Any]])?.first, let v = r["version"] as? String, Version.newer(v, than: have) else { return nil }
            return Update(id: a.id, name: a.name, path: a.path, have: have, new: v, from: "App Store", page: (r["trackViewUrl"] as? String ?? "").replacingOccurrences(of: "https://", with: "macappstore://"))
        }
        guard let f = b.infoDictionary?["SUFeedURL"] as? String, f.hasPrefix("https://"), let u = URL(string: f), let d = await get(u), let v = Version.feed(String(decoding: d, as: UTF8.self)), Version.newer(v, than: have) else { return nil }
        return Update(id: a.id, name: a.name, path: a.path, have: have, new: v, from: "The developer", page: "")
    }
}

// MARK: Tidying

/// Wallpapers have an app of their own now. This puts back the picture that was there before Onset's video, once, and moves the video to the Trash.
enum Parting {
    static func wallpaper() {
        let d = UserDefaults.standard, home = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Onset/Wallpaper", isDirectory: true); defer { d.removeObject(forKey: "wall") }
        guard d.data(forKey: "wall") != nil, FileManager.default.fileExists(atPath: home.path) else { return }
        let was = (d.data(forKey: "wall").flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })?["before"] as? [String: String] ?? [:], ws = NSWorkspace.shared; var back = true
        for s in NSScreen.screens where ws.desktopImageURL(for: s)?.path.hasPrefix(home.path) == true {
            let old = was["\((s.deviceDescription[.init("NSScreenNumber")] as? NSNumber)?.intValue ?? 0)"]; if let o = old, FileManager.default.fileExists(atPath: o) { try? ws.setDesktopImageURL(URL(fileURLWithPath: o), for: s, options: [:]) } else { back = false }
        }
        if back { try? FileManager.default.trashItem(at: home, resultingItemURL: nil) } // otherwise the picture is still in use
    }
}
