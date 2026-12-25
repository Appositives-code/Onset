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
    static let sources = [("apps", "Apps"), ("windows", "Open windows"), ("menus", "Menu commands of the front app"), ("tools", "Onset tools"), ("scripts", "My scripts"), ("math", "Sums and units"), ("clips", "Clipboard"), ("snippets", "Snippets"), ("files", "Files"), ("emoji", "Emoji"), ("web", "Web search")]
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
        front = NSWorkspace.shared.frontmostApplication; query = ""; index = 0; menus = []; windows = has("windows") ? WinItem.all(Tools.shared.windows) : []; scripts = has("scripts") ? Scripts.commands : []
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
        if has("tools") { add(ToolList.all, 40, q.isEmpty ? 6 : 6); if t.has(.finderNew), !q.isEmpty { add(Blank.commands, 20, 4) } }
        if has("scripts"), !q.isEmpty { add(scripts, 50, 5) }
        if !q.isEmpty {
            if has("math") {
                if let c = Calc.convert(q) { let s = Calc.text((c.value * 1e6).rounded() / 1e6) + " " + c.unit; out.append(Command(id: "math", title: s, note: "Return copies it", symbol: "arrow.left.arrow.right", score: 3000) { Self.copy(s) }) }
                else if let v = Calc.value(q) { let s = Calc.text(v); out.append(Command(id: "math", title: s, note: "Return copies it", symbol: "equal", score: 3000) { Self.copy(s) }) }
            }
            if has("menus") { add(menus, -40, 5) }
            if has("snippets"), t.has(.snippets) { add(t.keys.snippets.map { s in Command(id: "snip:\(s.id)", title: s.name.isEmpty ? String(s.text.prefix(40)) : s.name, note: "Snippet", symbol: "text.badge.plus") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { Clipboard.shared.insert(s) } } }, 0, 3) }
            if has("clips"), q.count > 2 { out += Clipboard.shared.clips.filter { $0.text.localizedStandardContains(q) || $0.label?.localizedStandardContains(q) == true }.prefix(3).map { c in Command(id: "clip:\(c.id)", title: c.label ?? String(c.line.prefix(80)), note: "Clipboard", symbol: "doc.on.clipboard", score: 250) { ClipWindow.shared.use(c) } } }
            if has("emoji"), q.count > 1 { out += Emoji.find(q).prefix(3).map(Self.emoji) }
            if q.hasPrefix("http://") || q.hasPrefix("https://") || q.range(of: "^[a-z0-9-]+(\\.[a-z0-9-]+)+(/\\S*)?$", options: [.regularExpression, .caseInsensitive]) != nil, let u = URL(string: q.contains("://") ? q : "https://" + q) { out.append(Command(id: "url", title: "Open \(q)", note: "Website", symbol: "safari", score: 800) { NSWorkspace.shared.open(u) }) }
            if has("web"), let e = q.addingPercentEncoding(withAllowedCharacters: .alphanumerics), let u = URL(string: "https://duckduckgo.com/?q=" + e) { out.append(Command(id: "web", title: "Search the web for “\(q)”", note: "DuckDuckGo", symbol: "magnifyingglass", score: -500) { NSWorkspace.shared.open(u) }) }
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
                 Command(id: "launcher", title: "Open the launcher", note: "Onset", symbol: "square.grid.3x3") { Launcher.shared.show() }, Command(id: "convert", title: "Convert files", note: "Onset", symbol: "arrow.triangle.2.circlepath") { MainWindow.shared.show(.convert); ConvertDesk.shared.choose() }, Command(id: "notch", title: "Open the island", note: "Onset", symbol: "rectangle.topthird.inset.filled") { NotchManager.shared.toggle() }]
        l += Act.all.filter { t.has($0.feat) && !["switch.windows", "switch.app", "bar.open"].contains($0.id) }.map { a in Command(id: "act:" + a.id, title: a.title, note: t.shortcuts[a.id]?.text ?? a.feat.title, symbol: a.feat.symbol, run: a.run) }
        l += Page.allCases.map { p in Command(id: "page:" + p.rawValue, title: p.title, note: "Onset window", symbol: p.symbol) { MainWindow.shared.show(p) } }
        return l
    }
}

// MARK: Radial menu

final class RadialMenu: ObservableObject {
    static let shared = RadialMenu()
    @Published var hover: Int?
    @Published private(set) var items: [ToolPrefs.Quick] = []
    /// The rings behind this one, when a group is open.
    @Published private(set) var above: [[ToolPrefs.Quick]] = []
    private var panel: KeyPanel?, monitors: [Any] = [], center = NSPoint.zero, held = false, app: NSRunningApplication?
    static let starter: [ToolPrefs.Quick] = [.init(name: "Command bar", target: "act:bar.open", symbol: "command"), .init(name: "Dark mode", target: "dark", symbol: "moon.fill"), .init(name: "Mute mic", target: "mic", symbol: "mic.slash"), .init(name: "Lock", target: "lock", symbol: "lock"), .init(name: "Launcher", target: "launcher", symbol: "square.grid.3x3"), .init(name: "Convert", target: "convert", symbol: "arrow.triangle.2.circlepath")]
    func toggle() { panel == nil ? show(held: false) : hide() }
    /// For pictures only.
    func preview(_ i: Int?, _ l: [ToolPrefs.Quick] = starter, inside: Bool = false) { items = l; hover = i; above = inside ? [Self.starter] : [] }
    func show(held h: Bool) {
        guard panel == nil else { return }; let r = Tools.shared.tools.ring; items = Array((r.isEmpty ? Self.starter : r).prefix(12)); app = NSWorkspace.shared.frontmostApplication; held = h; hover = nil; above = []
        let s = Wheel.size, m = NSEvent.mouseLocation, p = KeyPanel.make(NSSize(width: s, height: s), RadialView(), at: NSPoint(x: m.x - s / 2, y: m.y - s / 2)); p.hasShadow = false; p.acceptsMouseMovedEvents = true
        center = NSPoint(x: p.frame.midX, y: p.frame.midY); p.onKey = { [weak self] e in self?.key(e) ?? false }; p.onClose = { [weak self] in self?.hide() }; panel = p; p.makeKeyAndOrderFront(nil)
        let see: (NSEvent) -> Void = { [weak self] _ in self?.point() }, kinds: NSEvent.EventTypeMask = [.mouseMoved, .otherMouseDragged, .leftMouseDragged]
        monitors = [NSEvent.addGlobalMonitorForEvents(matching: kinds, handler: see) as Any, NSEvent.addLocalMonitorForEvents(matching: kinds) { see($0); return $0 } as Any, NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] e in self?.choose(); return nil } as Any]
    }
    private func point() { let m = NSEvent.mouseLocation, h = Wheel.slice(CGPoint(x: m.x - center.x, y: m.y - center.y), count: items.count); if h != hover { hover = h; if h != nil, Prefs.shared.look.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) } } }
    private func key(_ e: NSEvent) -> Bool {
        let n = items.count
        switch Int(e.keyCode) { case kVK_Escape: back(); case kVK_RightArrow, kVK_DownArrow: hover = ((hover ?? -1) + 1) % n; case kVK_LeftArrow, kVK_UpArrow: hover = ((hover ?? 0) - 1 + n) % n; case kVK_Return: choose(); default: if let k = Int(e.charactersIgnoringModifiers ?? ""), k > 0, k <= n { hover = k - 1; choose() } }
        return true
    }
    func release() { guard held, panel != nil else { return }; if hover != nil { choose() } else { held = false } }
    /// Opens a group in the same ring.
    func enter(_ g: ToolPrefs.Quick) { guard let l = g.items, !l.isEmpty else { return }; held = false; withAnimation(Theme.spring) { above.append(items); items = Array(l.prefix(12)); hover = nil } }
    func back() { if let l = above.last { withAnimation(Theme.spring) { above.removeLast(); items = l; hover = nil } } else { hide() } }
    func choose() { let i = hover.flatMap { items.indices.contains($0) ? items[$0] : nil }; if i == nil, !above.isEmpty { back(); return }; if let g = i, g.group { enter(g); return }; hide(); if let i { DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { Self.run(i) } } }
    func hide() { let p = panel; panel = nil; p?.onClose = nil; p?.orderOut(nil); monitors.forEach(NSEvent.removeMonitor); monitors = [] }
    static func run(_ i: ToolPrefs.Quick) {
        if i.target.hasPrefix("/") { NSWorkspace.shared.open(URL(fileURLWithPath: i.target)) } else if i.target.contains("://") { if let u = URL(string: i.target) { NSWorkspace.shared.open(u) } }
        else if i.target.hasPrefix("act:") { let k = i.target.dropFirst(4); Act.all.first { $0.id == k }?.run() } else { ToolList.all.first { $0.id == i.target }?.run() }
    }
}

// MARK: Scratchpad

final class Scratchpad: ObservableObject {
    static let shared = Scratchpad()
    @Published var tab = 0
    @Published var reading = false
    private var win: NSPanel?
    func toggle() { if let w = win, w.isVisible { w.orderOut(nil) } else { show() } }
    func show() {
        if win == nil {
            let w = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 440), styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
            w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.isFloatingPanel = true; w.level = .floating; w.hidesOnDeactivate = false; w.appearance = NSAppearance(named: .darkAqua); w.isOpaque = false; w.backgroundColor = .clear; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; w.minSize = NSSize(width: 300, height: 240)
            w.contentView = NSHostingView(rootView: ScratchView()); w.setFrameAutosaveName("OnsetScratchpad"); if !w.setFrameUsingName("OnsetScratchpad") { w.center() }; win = w
        }
        win?.makeKeyAndOrderFront(nil)
    }
    func export(_ n: ToolPrefs.Note) { let s = NSSavePanel(); s.nameFieldStringValue = Self.title(n) + ".md"; NSApp.activate(ignoringOtherApps: true); if s.runModal() == .OK, let u = s.url { try? n.text.write(to: u, atomically: true, encoding: .utf8) } }
    static func title(_ n: ToolPrefs.Note) -> String { let l = n.text.split(separator: "\n").first.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "# ")) } ?? ""; return l.isEmpty ? "Note" : String(l.prefix(24)).replacingOccurrences(of: "/", with: "-") }
}
struct ScratchView: View {
    @ObservedObject var s = Scratchpad.shared
    @ObservedObject var t = Tools.shared
    var bare = false
    var body: some View {
        let n = t.tools.notes, i = min(s.tab, max(0, n.count - 1))
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 4) { ForEach(Array(n.enumerated()), id: \.element.id) { k, x in Button { s.tab = k } label: { Text(Scratchpad.title(x)).font(.system(size: 11.5, weight: k == i ? .semibold : .regular)).lineLimit(1).padding(.horizontal, 9).padding(.vertical, 5).background(k == i ? Theme.faint : .clear, in: Capsule()) }.buttonStyle(.plain).contextMenu { Button("Save as Markdown…") { s.export(x) }; Button("Delete", role: .destructive) { t.tools.notes.removeAll { $0.id == x.id }; if t.tools.notes.isEmpty { t.tools.notes = [.init()] }; s.tab = 0 } } } } }
                Button { t.tools.notes.append(.init()); s.tab = t.tools.notes.count - 1; s.reading = false } label: { Image(systemName: "plus") }.accessibilityLabel("New note"); Button { s.reading.toggle() } label: { Image(systemName: s.reading ? "pencil" : "eye") }.accessibilityLabel(s.reading ? "Edit" : "Preview")
            }.buttonStyle(.plain).font(.system(size: 12)).padding(.horizontal, 12).padding(.leading, bare ? 0 : 56).frame(height: bare ? 30 : 38)
            if n.indices.contains(i) {
                if s.reading { ScrollView { VStack(alignment: .leading, spacing: 7) { ForEach(Array(n[i].text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, l in line(l) } }.frame(maxWidth: .infinity, alignment: .leading).padding(16) } }
                else { TextEditor(text: Binding(get: { t.tools.notes.indices.contains(i) ? t.tools.notes[i].text : "" }, set: { if t.tools.notes.indices.contains(i) { t.tools.notes[i].text = $0 } })).font(.system(size: t.tools.noteSize)).scrollContentBackground(.hidden).padding(.horizontal, 11).padding(.vertical, 6) }
            }
            if !bare { HStack { Text("\(n.indices.contains(i) ? n[i].text.split { $0.isWhitespace }.count : 0) words"); Spacer(); Text("Saved on this Mac") }.font(.system(size: 10.5)).foregroundStyle(Theme.dim).padding(.horizontal, 16).frame(height: 26) }
        }.modifier(ScratchBack(bare: bare))
    }
    @ViewBuilder private func line(_ l: String) -> some View {
        let h = l.prefix { $0 == "#" }.count, body = (try? AttributedString(markdown: h > 0 ? String(l.dropFirst(h)).trimmingCharacters(in: .whitespaces) : l.replacingOccurrences(of: "^\\s*[-*] \\[ \\] ", with: "☐ ", options: .regularExpression).replacingOccurrences(of: "^\\s*[-*] \\[[xX]\\] ", with: "☑ ", options: .regularExpression).replacingOccurrences(of: "^\\s*[-*] ", with: "•  ", options: .regularExpression), options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(l)
        Text(body).font(.system(size: h == 1 ? 21 : h == 2 ? 17 : h > 2 ? 15 : t.tools.noteSize, weight: h > 0 ? .bold : .regular)).textSelection(.enabled)
    }
}
private struct ScratchBack: ViewModifier { let bare: Bool; func body(content: Content) -> some View { if bare { content } else { content.modifier(PanelBack(corner: 12)) } } }

// MARK: Cleaning mode and camera

/// Locks the keyboard for wiping. Holding both Command keys, or clicking the button, ends it.
final class Cleaning: ObservableObject {
    static let shared = Cleaning()
    @Published private(set) var on = false
    private var panels: [NSPanel] = [], hold: DispatchWorkItem?, limit: DispatchWorkItem?
    func start() {
        guard !on else { return }; guard AXIsProcessTrusted() else { KeyTap.ask(); return }; on = true; Input.shared.locked = true; let dark = Tools.shared.tools.cleanDark
        for s in dark ? NSScreen.screens : [NSScreen.main].compactMap({ $0 }) {
            let f = dark ? s.frame : NSRect(x: s.frame.midX - 190, y: s.visibleFrame.minY + 60, width: 380, height: 120), p = NSPanel(contentRect: f, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.level = .screenSaver; p.isReleasedWhenClosed = false; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; p.contentView = NSHostingView(rootView: CleaningView(dark: dark).environment(\.colorScheme, .dark)); p.setFrame(f, display: true); p.orderFrontRegardless(); panels.append(p)
        }
        // A safety net, so a broken trackpad can never lock anyone out.
        let l = DispatchWorkItem { [weak self] in self?.stop() }; limit = l; DispatchQueue.main.asyncAfter(deadline: .now() + 300, execute: l)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { if self.on, !Input.shared.running { self.stop(); Banner.shared.show("Allow Accessibility access first", symbol: "lock.open") } }
    }
    func key(_ t: CGEventType, _ c: Int, _ f: CGEventFlags) {
        guard on, t == .flagsChanged else { return }; let both = f.rawValue & 0x8 != 0 && f.rawValue & 0x10 != 0; hold?.cancel(); hold = nil
        if both { let w = DispatchWorkItem { [weak self] in self?.stop() }; hold = w; DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: w) }
    }
    func stop() { guard on else { return }; on = false; hold?.cancel(); limit?.cancel(); Input.shared.locked = false; panels.forEach { $0.orderOut(nil) }; panels = [] }
}
struct CleaningView: View {
    let dark: Bool
    var body: some View {
        ZStack { if dark { Color.black } else { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(white: 0.07).opacity(0.95)) }
            VStack(spacing: 10) { Text("The keyboard is locked").font(.system(size: dark ? 24 : 15, weight: .semibold)); Text("Hold both Command keys to finish. It also ends by itself after five minutes.").font(.system(size: 12.5)).foregroundStyle(Theme.dim).multilineTextAlignment(.center); Button("Unlock") { Cleaning.shared.stop() }.buttonStyle(.borderedProminent).tint(Theme.accent) }.foregroundStyle(.white).padding() }
    }
}
final class Mirror: ObservableObject {
    static let shared = Mirror()
    @Published private(set) var denied = false
    @Published private(set) var name = ""
    let session = AVCaptureSession(); private let q = DispatchQueue(label: "app.cove.camera"); private var win: NSPanel?, close: Any?, users = 0
    static var cameras: [AVCaptureDevice] { AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera], mediaType: .video, position: .unspecified).devices }
    func want(_ on: Bool) { users = max(0, users + (on ? 1 : -1)); users > 0 ? run() : q.async { if self.session.isRunning { self.session.stopRunning() } } }
    private func run() { AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async { self.denied = !ok; if ok, self.users > 0 { self.use(self.session.inputs.isEmpty ? Self.cameras.first ?? .default(for: .video) : nil) } } } }
    func use(_ d: AVCaptureDevice?) {
        if let d { name = d.localizedName }
        q.async { if let d, let i = try? AVCaptureDeviceInput(device: d) { self.session.beginConfiguration(); self.session.inputs.forEach(self.session.removeInput); if self.session.canAddInput(i) { self.session.addInput(i) }; self.session.commitConfiguration() }; if !self.session.isRunning { self.session.startRunning() } }
    }
    func toggle() {
        if win != nil { win?.close(); return }
        let w = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 240), styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.level = .floating; w.hidesOnDeactivate = false; w.backgroundColor = .black; w.contentAspectRatio = NSSize(width: 3, height: 2); w.contentView = NSHostingView(rootView: MirrorView()); w.center(); win = w; w.orderFrontRegardless()
        close = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in self?.win?.contentView = nil; self?.win = nil; if let c = self?.close { NotificationCenter.default.removeObserver(c) } }
    }
}
struct CameraLayer: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { let v = NSView(), l = AVCaptureVideoPreviewLayer(session: Mirror.shared.session); l.videoGravity = .resizeAspectFill; v.layer = l; v.wantsLayer = true; if let c = l.connection, c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = true }; return v }
    func updateNSView(_ v: NSView, context: Context) { if let c = (v.layer as? AVCaptureVideoPreviewLayer)?.connection, c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = true } }
}
struct MirrorView: View {
    @ObservedObject var m = Mirror.shared
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.black; if m.denied { VStack(spacing: 10) { Text("Onset can't use the camera").font(.system(size: 13, weight: .semibold)); Button("Open Settings") { openPrivacy("Privacy_Camera") } }.foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity) } else { CameraLayer() }
            if Mirror.cameras.count > 1, !m.denied { Menu { ForEach(Mirror.cameras, id: \.uniqueID) { c in Button(c.localizedName) { m.use(c) } } } label: { Image(systemName: "camera.rotate") }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(8).background(.black.opacity(0.5), in: Circle()).padding(8).accessibilityLabel("Choose a camera") }
        }.onAppear { m.want(true) }.onDisappear { m.want(false) }
    }
}

// MARK: Apps, processes, packages

enum Quitter {
    static func apps() -> [NSRunningApplication] { NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() && $0.bundleIdentifier != "com.apple.finder" }.sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending } }
    static func all(butFront: Bool = false) { let f = NSWorkspace.shared.frontmostApplication, k = Tools.shared.tools.quitKeep; apps().filter { !k.contains($0.bundleIdentifier ?? "") && !(butFront && $0 == f) }.forEach { $0.terminate() } }
}
final class Procs: ObservableObject {
    static let shared = Procs()
    @Published var ports: [Port] = []
    @Published var list: [Proc] = []
    @Published var busy = false
    func refresh() {
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let p = (Port.parse(String(decoding: run("/usr/sbin/lsof", ["-nP", "-iTCP", "-sTCP:LISTEN", "-F", "pcn"]).out, as: UTF8.self)) + Port.parse(String(decoding: run("/usr/sbin/lsof", ["-nP", "-iUDP", "-F", "pcn"]).out, as: UTF8.self), udp: true)).sorted { ($0.port, $0.pid) < ($1.port, $1.pid) }, me = Int(getuid())
            let l = String(decoding: run("/bin/ps", ["-Aceo", "pid=,uid=,pcpu=,rss=,comm=", "-r"]).out, as: UTF8.self).split(separator: "\n").compactMap { l -> Proc? in let f = l.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true); guard f.count == 5, let i = Int32(f[0]), let u = Int(f[1]) else { return nil }; return Proc(id: i, name: f[4].trimmingCharacters(in: .whitespaces), cpu: Double(f[2].replacingOccurrences(of: ",", with: ".")) ?? 0, memory: (Int64(f[3]) ?? 0) * 1024, mine: u == me) }
            DispatchQueue.main.async { self.ports = p; self.list = l; self.busy = false }
        }
    }
    /// Asks politely first and only then insists. The name is checked again so a reused number never stops the wrong thing.
    func stop(_ pid: Int32, name: String, force: Bool) {
        guard pid > 1, pid != getpid() else { return }; let now = String(decoding: run("/bin/ps", ["-o", "comm=", "-c", "-p", "\(pid)"]).out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard now.hasPrefix(name.prefix(9)) else { refresh(); return }
        if kill(pid, force ? SIGKILL : SIGTERM) != 0 { Banner.shared.show("macOS protects \(name)", symbol: "lock") }; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.refresh() }
    }
}
final class BrewDesk: ObservableObject {
    static let shared = BrewDesk()
    @Published var list: [Brew] = []
    @Published var found: [String] = []
    @Published var busy: String?
    @Published var log = ""
    static var path: String? { ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) } }
    private static func brew(_ a: [String]) -> (code: Int32, out: Data, err: String) { guard let p = path else { return (-1, Data(), "Homebrew isn't installed.") }; return run("/usr/bin/env", ["HOMEBREW_NO_AUTO_UPDATE=1", "HOMEBREW_NO_ENV_HINTS=1", "PATH=\((p as NSString).deletingLastPathComponent):/usr/bin:/bin:/usr/sbin:/sbin", p] + a) }
    func load() { guard busy == nil, Self.path != nil else { return }; busy = "Reading packages"; DispatchQueue.global().async { let l = Brew.parse(Self.brew(["info", "--json=v2", "--installed"]).out); DispatchQueue.main.async { self.list = l; self.busy = nil } } }
    static func valid(_ n: String) -> Bool { n.range(of: "^[A-Za-z0-9][A-Za-z0-9@+._/-]*$", options: .regularExpression) != nil }
    func search(_ q: String) { guard busy == nil, Self.valid(q) else { return }; busy = "Searching"; DispatchQueue.global().async { let r = ["--formula", "--cask"].flatMap { k in String(decoding: Self.brew(["search", k, q]).out, as: UTF8.self).split(separator: "\n").map(String.init).filter { Self.valid($0) }.prefix(30).map { (k == "--cask" ? "c:" : "f:") + $0 } }; DispatchQueue.main.async { self.found = r; self.busy = nil } } }
    func act(_ what: String, _ title: String, _ args: [String]) { guard busy == nil else { return }; busy = title; log = ""; DispatchQueue.global().async { let r = Self.brew([what] + args); DispatchQueue.main.async { self.busy = nil; self.log = r.code == 0 ? "Done" : String(r.err.suffix(600)); self.load() } } }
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

// MARK: Wallpaper and tidying

final class Wallpapers: ObservableObject {
    static let shared = Wallpapers()
    @Published var list: [URL] = []
    func load() {
        DispatchQueue.global().async { let own = UserDefaults.standard.stringArray(forKey: "t.walls") ?? []
            let l = (["/System/Library/Desktop Pictures", "/Library/Desktop Pictures"] + own).flatMap { d in ((try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: d), includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []) }.filter { ["heic", "jpg", "jpeg", "png", "tiff"].contains($0.pathExtension.lowercased()) }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            DispatchQueue.main.async { self.list = l } }
    }
    func addFolder() { let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; NSApp.activate(ignoringOtherApps: true); if p.runModal() == .OK, let u = p.url { let d = UserDefaults.standard, l = d.stringArray(forKey: "t.walls") ?? []; if !l.contains(u.path) { d.set(l + [u.path], forKey: "t.walls") }; load() } }
    func use(_ u: URL, everywhere: Bool) { for s in everywhere ? NSScreen.screens : [NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main].compactMap({ $0 }) { do { try NSWorkspace.shared.setDesktopImageURL(u, for: s, options: [:]) } catch { Banner.shared.show("macOS refused that picture", symbol: "photo") } } }
}
/// Cleans caches and logs on a schedule. Only what the Cleaner page selects by itself is touched.
final class AutoClean {
    static let shared = AutoClean()
    private var timer: Timer?
    func start() { guard timer == nil else { return }; timer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in self?.due() }; timer?.tolerance = 300 }
    func stop() { timer?.invalidate(); timer = nil }
    private func due() {
        let d = UserDefaults.standard, last = d.double(forKey: "t.cleanedAt"), now = Date().timeIntervalSince1970; if last == 0 { d.set(now, forKey: "t.cleanedAt"); return }
        guard now - last > Double(max(1, Tools.shared.tools.cleanEvery)) * 86400, CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) > 120 else { return }; d.set(now, forKey: "t.cleanedAt")
        let open = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        DispatchQueue.global(qos: .utility).async { let e = CleanEngine(home: FileManager.default.homeDirectoryForCurrentUser, running: open), c = e.scan().filter { ["caches", "logs"].contains($0.id) }, r = e.clean(c); if r.freed + r.trashed > 0 { DispatchQueue.main.async { Banner.shared.show(Cleaner.words(r.freed, r.trashed), symbol: "sparkles") } } }
    }
}
/// Notices an app landing in the Trash and offers to remove the rest of it.
final class TrashWatch {
    static let shared = TrashWatch()
    private var source: DispatchSourceFileSystemObject?, before: [String: String] = [:]
    private static let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
    private static func apps(_ d: URL) -> [String: String] { ((try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "app" }.reduce(into: [:]) { if let b = Bundle(url: $1)?.bundleIdentifier { $0[$1.path] = b } } }
    func start() {
        guard source == nil else { return }; let f = open(Self.dir.path, O_EVTONLY); guard f >= 0 else { Banner.shared.show("Onset needs Full Disk Access to watch the Trash", symbol: "lock"); return }
        before = Self.apps(Self.dir); let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: f, eventMask: .write, queue: .main); s.setEventHandler { [weak self] in DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self?.look() } }; s.setCancelHandler { close(f) }; s.resume(); source = s
    }
    func stop() { source?.cancel(); source = nil }
    private func look() {
        let now = Self.apps(Self.dir), new = now.filter { before[$0.key] == nil }; before = now
        for (p, id) in new where !id.hasPrefix("com.apple.") && id != "app.cove.Cove" && NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map({ $0.path.contains("/.Trash/") }) ?? true {
            let app = InstalledApp(url: URL(fileURLWithPath: p), name: URL(fileURLWithPath: p).deletingPathExtension().lastPathComponent, bundleID: id), name = app.name
            DispatchQueue.global().async {
                let e = UninstallEngine(), left = e.leftovers(app, all: e.apps()).dropFirst().filter { !$0.needsAdmin }; guard !left.isEmpty else { return }; let size = left.reduce(0) { $0 + $1.size }
                DispatchQueue.main.async { let a = NSAlert(); a.messageText = "Remove what \(name) left behind?"; a.informativeText = "\(left.count) item\(left.count == 1 ? "" : "s"), \(bytes(size)). They move to the Trash too."; a.addButton(withTitle: "Move to Trash"); a.addButton(withTitle: "Keep"); NSApp.activate(ignoringOtherApps: true); if a.runModal() == .alertFirstButtonReturn { for x in left { try? FileManager.default.trashItem(at: x.url, resultingItemURL: nil) } } } }
        }
    }
}
