import AppKit
import Carbon.HIToolbox
import SwiftUI
import UniformTypeIdentifiers

struct Shortcut: Codable, Equatable {
    var code: UInt32, mods: UInt32
    /// Stands in for a key when a shortcut is only modifiers, tapped together.
    static let noKey = UInt32(0xFFFF)
    var tap: Bool { code == Self.noKey }
    static func tap(_ m: Int) -> Shortcut { Shortcut(code: noKey, mods: UInt32(m)) }
    static func carbon(_ f: NSEvent.ModifierFlags) -> UInt32 { (f.contains(.command) ? UInt32(cmdKey) : 0) | (f.contains(.shift) ? UInt32(shiftKey) : 0) | (f.contains(.option) ? UInt32(optionKey) : 0) | (f.contains(.control) ? UInt32(controlKey) : 0) }
    /// A plain letter would swallow normal typing, so those need Command, Option or Control. Function keys may stand alone.
    static func ok(code: UInt32, mods: UInt32) -> Bool { mods & UInt32(cmdKey | optionKey | controlKey) != 0 || functionKeys.keys.contains(Int(code)) }
    private static let functionKeys = [kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15"]
    private static let named = [kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab", kVK_Escape: "Esc", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "Home", kVK_End: "End", kVK_PageUp: "Page Up", kVK_PageDown: "Page Down"]
    var text: String {
        let m = (mods & UInt32(controlKey) != 0 ? "⌃" : "") + (mods & UInt32(optionKey) != 0 ? "⌥" : "") + (mods & UInt32(shiftKey) != 0 ? "⇧" : "") + (mods & UInt32(cmdKey) != 0 ? "⌘" : "")
        if tap { return m }
        return m + (Self.functionKeys[Int(code)] ?? Self.named[Int(code)] ?? Self.letter(code))
    }
    private static func letter(_ c: UInt32) -> String {
        guard let s = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(), let p = TISGetInputSourceProperty(s, kTISPropertyUnicodeKeyLayoutData) else { return "Key \(c)" }
        let d = Unmanaged<CFData>.fromOpaque(p).takeUnretainedValue() as Data; var dead: UInt32 = 0, n = 0, out = [UniChar](repeating: 0, count: 4)
        d.withUnsafeBytes { b in _ = UCKeyTranslate(b.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(c), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &n, &out) }
        return n > 0 ? String(utf16CodeUnits: out, count: n).uppercased() : "Key \(c)"
    }
}

struct LaunchPrefs: Codable, Equatable {
    enum Corner: String, Codable, CaseIterable, Identifiable {
        case off, topLeft, topRight, bottomLeft, bottomRight
        var id: String { rawValue }
        var title: String { ["off": "Off", "topLeft": "Top left", "topRight": "Top right", "bottomLeft": "Bottom left", "bottomRight": "Bottom right"][rawValue]! }
    }
    var on = true, compact = false
    /// A wheel of chosen apps around the pointer. Off brings back the grid of every app.
    var wheel = true
    /// The chosen apps in order, or nil until some are chosen.
    var ring: [String]?
    var columns = 7, rows = 5, icon = 72.0, panel = 1.0
    var vertical = false, autoFill = true
    var skin = Skin(.frosted, RGB(hex: 0x05070b), RGB(hex: 0x16407f), tint: 0.35)
    /// 0 returns to the last page, otherwise the page to open on.
    var home = 1
    var scanHome = false, hidden: [String] = [], names: [String: String] = [:]
    var corner = Corner.off
    var shortcut: Shortcut? = Shortcut.tap(controlKey | cmdKey)
    var modeShortcut: Shortcut?
    static let columnRange = 3...10, rowRange = 2...7
    var cols: Int { min(10, max(3, columns)) }
    var lines: Int { min(7, max(2, rows)) }
    var capacity: Int { cols * lines }
}

/// The order of apps and folders. It holds no drawing, so every rule can be tested.
struct Layout: Codable, Equatable {
    struct Tile: Codable, Equatable, Identifiable {
        var id: String; var name: String?; var apps: [String]?
        var isFolder: Bool { apps != nil }
        static func app(_ id: String) -> Tile { Tile(id: id) }
        static func folder(_ name: String, _ apps: [String]) -> Tile { Tile(id: "folder:" + UUID().uuidString, name: name, apps: apps) }
    }
    var pages: [[Tile]] = [[]]
    var all: [Tile] { pages.flatMap { $0 } }
    var apps: [String] { all.flatMap { $0.apps ?? [$0.id] } }

    /// Drops apps that are gone and adds new ones at the end, keeping everything else where it was.
    mutating func sync(_ installed: [String]) {
        let have = Set(installed); var seen = Set<String>()
        for p in pages.indices {
            pages[p] = pages[p].compactMap { t in
                if var a = t.apps { let was = a.count; a = a.filter { have.contains($0) && seen.insert($0).inserted }; var f = t; f.apps = a; return a.isEmpty && was > 0 ? nil : f }
                return have.contains(t.id) && seen.insert(t.id).inserted ? t : nil
            }
        }
        let new = installed.filter { !seen.contains($0) }
        if !new.isEmpty { if pages.isEmpty { pages = [[]] }; pages[pages.count - 1] += new.map(Tile.app) }
        tidy()
    }
    private mutating func tidy() { pages.removeAll(where: \.isEmpty); if pages.isEmpty { pages = [[]] } }
    /// Pages as shown for a grid of this size. The saved order is untouched, so a larger grid brings the original pages back.
    func shown(_ capacity: Int, fill: Bool, hidden: Set<String> = []) -> [[Tile]] {
        let n = max(1, capacity)
        let clean = pages.map { $0.compactMap { t -> Tile? in
            guard let a = t.apps else { return hidden.contains(t.id) ? nil : t }
            var f = t; f.apps = a.filter { !hidden.contains($0) }; return f.apps!.isEmpty && !a.isEmpty ? nil : f } }
        func cut(_ l: [Tile]) -> [[Tile]] { stride(from: 0, to: l.count, by: n).map { Array(l[$0..<min(l.count, $0 + n)]) } }
        let r = fill ? cut(clean.flatMap { $0 }) : clean.flatMap(cut); return r.isEmpty ? [[]] : r
    }
    private func find(_ id: String) -> (Int, Int)? { for p in pages.indices { if let i = pages[p].firstIndex(where: { $0.id == id }) { return (p, i) } }; return nil }
    private mutating func take(_ id: String) -> Tile? {
        if let (p, i) = find(id) { return pages[p].remove(at: i) }
        for p in pages.indices { for i in pages[p].indices { if let k = pages[p][i].apps?.firstIndex(of: id) { pages[p][i].apps!.remove(at: k); if pages[p][i].apps!.isEmpty { pages[p].remove(at: i) }; return .app(id) } } }
        return nil
    }
    /// Moves a tile to where another one is. The rest shift along.
    mutating func move(_ id: String, onto target: String) {
        guard id != target, let to = find(target) else { return }
        let from = find(id), after = from.map { $0.0 == to.0 && $0.1 < to.1 } ?? false
        guard let t = take(id) else { return }
        guard let now = find(target) else { pages[min(to.0, pages.count - 1)].append(t); return }
        pages[now.0].insert(t, at: now.1 + (after ? 1 : 0)); tidy()
    }
    mutating func swap(_ a: String, _ b: String) { guard a != b, let x = find(a), let y = find(b) else { return }; let t = pages[x.0][x.1]; pages[x.0][x.1] = pages[y.0][y.1]; pages[y.0][y.1] = t }
    /// Puts apps into a folder, or makes a folder out of two apps.
    @discardableResult mutating func group(_ ids: [String], into target: String) -> String? {
        let add = ids.filter { i in i != target && !(find(i).map { pages[$0.0][$0.1].isFolder } ?? false) }; guard !add.isEmpty, find(target) != nil else { return nil }
        add.forEach { _ = take($0) }
        guard let (p, i) = find(target) else { return nil }
        if pages[p][i].isFolder { pages[p][i].apps! += add } else { pages[p][i] = .folder("New folder", [target] + add) }
        let id = pages[p][i].id; tidy(); return id
    }
    mutating func leave(_ id: String, folder: String) { guard let (p, i) = find(folder), pages[p][i].apps?.contains(id) == true else { return }; _ = take(id); pages[p].insert(.app(id), at: min(i + 1, pages[p].count)); tidy() }
    mutating func dissolve(_ folder: String) { guard let (p, i) = find(folder), let a = pages[p][i].apps else { return }; pages[p].replaceSubrange(i...i, with: a.map(Tile.app)); tidy() }
    mutating func rename(_ folder: String, _ n: String) { if let (p, i) = find(folder), pages[p][i].isFolder { let t = n.trimmingCharacters(in: .whitespacesAndNewlines); pages[p][i].name = t.isEmpty ? "New folder" : t } }
    /// Moves tiles to the end of a page. A page number past the end makes a new page there.
    mutating func send(_ ids: [String], toPage n: Int) {
        guard n >= 0 else { return }
        let t = ids.compactMap { take($0) }; guard !t.isEmpty else { return }
        if n >= pages.count { pages.append(t) } else { pages[n] += t }; tidy()
    }
    mutating func insertPage(_ ids: [String], at n: Int) { let t = ids.compactMap { take($0) }; if !t.isEmpty { pages.insert(t, at: min(max(0, n), pages.count)) }; tidy() }
    mutating func reset(_ sorted: [String]) { pages = [sorted.map(Tile.app)]; tidy() }
    mutating func sort(_ name: (Tile) -> String) { let l = all.sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }; pages = [l]; tidy() }
}

struct AppEntry: Identifiable, Equatable {
    let id: String, path: String, name: String, file: String
    /// How well this app answers a search, or nil if it does not. Case and accents are ignored, and either language's name works.
    func score(_ q: String, custom: String?) -> Int? {
        func f(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current) }
        let k = f(q).trimmingCharacters(in: .whitespaces); guard !k.isEmpty else { return 0 }
        var best: Int?
        for n in [custom, name, file].compactMap({ $0 }).map(f) {
            let words = n.split(whereSeparator: { !$0.isLetter && !$0.isNumber }), initials = String(words.compactMap(\.first))
            let s = n == k ? 0 : n.hasPrefix(k) ? 1 : words.contains { $0.hasPrefix(k) } ? 2 : k.count > 1 && initials.hasPrefix(k) ? 3 : n.contains(k) ? 4 : nil
            if let s { best = min(best ?? 9, s) }
        }
        return best ?? (k.count > 2 && f(id).contains(k) ? 5 : nil)
    }
    static func search(_ q: String, _ l: [AppEntry], names: [String: String]) -> [AppEntry] {
        var found: [(app: AppEntry, rank: Int)] = []
        for a in l { if let r = a.score(q, custom: names[a.id]) { found.append((app: a, rank: r)) } }
        found.sort { x, y in x.rank != y.rank ? x.rank < y.rank : x.app.name.localizedStandardCompare(y.app.name) == .orderedAscending }
        return found.map(\.app)
    }
    static func scan(_ roots: [String]) -> [AppEntry] {
        var out: [AppEntry] = [], seen = Set<String>(); let fm = FileManager.default
        func look(_ d: String, _ depth: Int) {
            for n in ((try? fm.contentsOfDirectory(atPath: d)) ?? []).sorted() where !n.hasPrefix(".") {
                let p = d + "/" + n
                if n.hasSuffix(".app") {
                    let i = NSDictionary(contentsOfFile: p + "/Contents/Info.plist"), id = i?["CFBundleIdentifier"] as? String ?? p, file = String(n.dropLast(4))
                    if (i?["LSBackgroundOnly"] as? NSNumber)?.boolValue == true || !seen.insert(id).inserted { continue }
                    let shown = fm.displayName(atPath: p); out.append(AppEntry(id: id, path: p, name: shown.hasSuffix(".app") ? String(shown.dropLast(4)) : shown, file: file))
                } else if depth > 0 { var dir: ObjCBool = false; if fm.fileExists(atPath: p, isDirectory: &dir), dir.boolValue { look(p, depth - 1) } }
            }
        }
        roots.forEach { look($0, 2) }; return out.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

private final class LaunchPanel: NSPanel { override var canBecomeKey: Bool { true }; override var canBecomeMain: Bool { true }; override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r } }

final class Launcher: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = Launcher()
    @Published var apps: [AppEntry] = []
    @Published var layout = Layout() { didSet { if layout != oldValue { save() } } }
    @Published var page = 0
    @Published var query = "" { didSet { if query != oldValue { if !query.isEmpty { folder = nil }; cursor = 0 } } }
    @Published var cursor: Int?
    @Published var folder: String? { didSet { if folder != oldValue { cursor = nil } } }
    @Published var picked: Set<String> = []
    @Published var renaming: String?
    @Published var dragging: String?
    private(set) var panel: NSPanel?
    private var held: Timer?
    private var monitors: [Any] = [], icons: [String: NSImage] = [:]
    private var closedAt = Date.distantPast, armed = true, swipe = CGFloat(0), spent = false, live = false
    private var p: LaunchPrefs { Prefs.shared.launch }
    var visible: Bool { panel != nil }
    var byID: [String: AppEntry] { Dictionary(apps.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }

    func start() {
        live = true
        if let d = UserDefaults.standard.data(forKey: "launchLayout"), let l = try? JSONDecoder().decode(Layout.self, from: d) { layout = l }
        settingsChanged(from: nil); reload()
    }
    func settingsChanged(from old: LaunchPrefs?) {
        guard live else { return }
        if old == nil || old!.shortcut != p.shortcut || old!.modeShortcut != p.modeShortcut || old!.on != p.on { register() }
        if let old, old.scanHome != p.scanHome { reload() }
        if let old, visible, old.wheel != p.wheel || old.compact != p.compact || old.panel != p.panel || old.skin.finish != p.skin.finish { hide(keep: true); show() }
        if !p.on { hide() }
    }
    func reload() {
        let roots = ["/Applications", "/System/Applications", "/System/Cryptexes/App/System/Applications"] + (p.scanHome ? [NSHomeDirectory() + "/Applications"] : [])
        DispatchQueue.global(qos: .userInitiated).async { let a = AppEntry.scan(roots); DispatchQueue.main.async { if a != self.apps { self.apps = a }; if !a.isEmpty { var l = self.layout; l.sync(a.map(\.id)); self.layout = l } } }
    }
    func icon(_ a: AppEntry) -> NSImage { if let i = icons[a.path] { return i }; let f = NSWorkspace.shared.icon(forFile: a.path); f.size = NSSize(width: 128, height: 128); let i = f.compact(256); icons[a.path] = i; return i }
    /// The icons are drawn again the next time the launcher opens.
    func letGo() { if !visible { icons = [:] } }
    func title(_ id: String) -> String { p.names[id] ?? byID[id]?.name ?? id }

    // MARK: What is on screen

    var pages: [[Layout.Tile]] { layout.shown(p.capacity, fill: p.autoFill, hidden: Set(p.hidden)) }
    var results: [AppEntry] { let h = Set(p.hidden); return AppEntry.search(query, apps.filter { !h.contains($0.id) }, names: p.names) }
    var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }
    /// Changes start from what is on screen, which then becomes the saved layout. Hidden apps keep their place at the end.
    func edit(_ f: (inout Layout) -> Void) {
        let shown = pages, seen = Set(shown.flatMap { $0 }.flatMap { $0.apps ?? [$0.id] })
        var l = Layout(pages: shown); let rest = layout.apps.filter { !seen.contains($0) }
        f(&l); if !rest.isEmpty { l.pages[l.pages.count - 1] += rest.map(Layout.Tile.app) }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { layout = l }
        page = min(page, max(0, pages.count - 1))
    }
    func turn(_ n: Int) { withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) { page = min(max(0, page + n), max(0, pages.count - 1)) }; cursor = nil }
    func open(_ a: AppEntry) { hide(); NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: a.path), configuration: .init()) }

    // MARK: Opening and closing

    func toggle() { visible ? hide() : show() }
    func show() {
        guard p.on, panel == nil, !Activities.shared.locked else { return }
        let s = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main!
        reload(); query = ""; cursor = nil; picked = []; renaming = nil
        if Date().timeIntervalSince(closedAt) > 90 { folder = nil; if p.home > 0 { page = p.home - 1 } }
        page = min(max(0, page), max(0, pages.count - 1))
        if p.wheel { showWheel(); return }
        var f = s.frame
        if p.compact { let k = min(1.3, max(0.7, p.panel)), w = min(860 * k, f.width - 40), h = min(600 * k, f.height - 80); f = NSRect(x: f.midX - w / 2, y: f.midY - h / 2, width: w, height: h) }
        let w = LaunchPanel(contentRect: f, styleMask: [.borderless, .fullSizeContentView], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = p.compact; w.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1); w.isReleasedWhenClosed = false
        w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]; w.hidesOnDeactivate = false; w.acceptsMouseMovedEvents = true; w.delegate = self; w.appearance = NSAppearance(named: .darkAqua)
        w.contentView = NSHostingView(rootView: LauncherView(compact: p.compact)); w.setFrame(f, display: true); w.alphaValue = 0
        panel = w; NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { $0.duration = 0.14; w.animator().alphaValue = 1 }
        monitors = [NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in self?.key(e) == true ? nil : e } as Any, NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in self?.scroll(e) == true ? nil : e } as Any]
    }
    private func showWheel() {
        let n = ringApps.count; guard n > 0 else { if !apps.isEmpty { MainWindow.shared.show(.launcher) }; return }
        let g = AppRing(n), m = NSEvent.mouseLocation, w = KeyPanel.make(NSSize(width: g.size, height: g.size), AppWheelView(), at: NSPoint(x: m.x - g.size / 2, y: m.y - g.size / 2))
        w.hasShadow = false; w.isMovableByWindowBackground = false; w.acceptsMouseMovedEvents = true; w.delegate = self; panel = w; w.makeKeyAndOrderFront(nil)
        let see: () -> Void = { [weak self] in guard let self, let w = self.panel else { return }; let m = NSEvent.mouseLocation; self.aim(CGPoint(x: m.x - w.frame.midX, y: m.y - w.frame.midY)) }
        monitors = [NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in self?.key(e) == true ? nil : e } as Any,
                    NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { see(); return $0 } as Any, NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { _ in see() } as Any,
                    NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] e in guard let self, e.window === self.panel, !e.modifierFlags.contains(.control) else { return e }; see(); self.choose(); return nil } as Any,
                    NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in self?.hide() } as Any]
    }
    /// Points at an app on the wheel, measured from the middle with y pointing up.
    func aim(_ p: CGPoint) { let h = AppRing(ringApps.count).hit(p); if h != cursor { cursor = h; if h != nil, Prefs.shared.look.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) } } }
    /// Opens the app pointed at, or just closes when the middle is clicked.
    func choose() { let a = ringApps; if let i = cursor, a.indices.contains(i) { open(a[i]) } else { hide() } }
    /// Arrows go around, a number opens that app, and a letter jumps to the next app starting with it.
    func wheelKey(_ k: Int, _ typed: String) {
        let a = ringApps, n = a.count; guard n > 0 else { return }
        switch k {
        case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Space: choose()
        case kVK_RightArrow, kVK_DownArrow, kVK_Tab: cursor = ((cursor ?? -1) + 1) % n
        case kVK_LeftArrow, kVK_UpArrow: cursor = ((cursor ?? 0) - 1 + n) % n
        default:
            if let d = Int(typed) { if d > 0, d <= n { cursor = d - 1; choose() }; return }
            guard !typed.isEmpty else { return }; let from = (cursor ?? -1) + 1
            if let i = (0..<n).map({ ($0 + from) % n }).first(where: { title(a[$0].id).range(of: typed, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil }) { cursor = i }
        }
    }
    func hide(keep: Bool = false) {
        guard let w = panel else { return }
        panel = nil; monitors.forEach(NSEvent.removeMonitor); monitors = []; closedAt = Date(); dragging = nil; if !keep { renaming = nil }
        w.delegate = nil; w.orderOut(nil); w.close(); DispatchQueue.main.async { w.contentView = nil } // the contents go once this click is over, whoever still holds the window
        DispatchQueue.main.asyncAfter(deadline: .now() + 180) { [weak self] in guard let self, !self.visible, Date().timeIntervalSince(self.closedAt) > 175 else { return }; self.letGo(); Footprint.trim() }
    }
    func windowDidResignKey(_ n: Notification) { if dragging == nil { hide() } }
    /// Notes the app being dragged. A drag that ends outside the launcher or is cancelled reports nothing, so the mouse button is watched as well.
    func drag(_ id: String) {
        dragging = id; held?.invalidate()
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] t in
            guard NSEvent.pressedMouseButtons & 1 == 0 else { return }; t.invalidate()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { guard let self, NSEvent.pressedMouseButtons & 1 == 0 else { return }; if self.dragging != nil { self.dragging = nil }; if let w = self.panel, !w.isKeyWindow { self.hide() } }
        }
        RunLoop.main.add(t, forMode: .common); held = t
    }
    /// The apps shown in the open folder, and how many sit side by side.
    var inside: [String]? { folder.flatMap { f in layout.all.first { $0.id == f }?.apps }.map { a in a.filter { !p.hidden.contains($0) } } }
    static func folderColumns(_ n: Int) -> Int { min(5, max(3, n)) }
    func flip() { if !p.wheel { flipSize() } }
    private func flipSize() { Prefs.shared.launch.compact.toggle() }

    /// Escape steps back one thing at a time.
    func back() { if renaming != nil { renaming = nil } else if !picked.isEmpty { picked = [] } else if folder != nil { folder = nil } else if !query.isEmpty { query = "" } else { hide() } }
    private func key(_ e: NSEvent) -> Bool {
        guard panel != nil, e.window === panel else { return false }
        let f = e.modifierFlags.intersection([.command, .control, .option, .shift]), k = Int(e.keyCode)
        if k == kVK_Escape { back(); return true }
        if renaming != nil { return false }
        if f == .control, let c = e.charactersIgnoringModifiers, let n = Int(c) { let t = n == 0 ? 9 : n - 1; if t < pages.count { withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) { page = t } }; return true }
        if f == .command, e.charactersIgnoringModifiers == "," { hide(); MainWindow.shared.show(.launcher); return true }
        guard f.isEmpty || f == .function else { return false }
        if p.wheel { wheelKey(k, e.charactersIgnoringModifiers ?? ""); return true }
        let apps = searching ? nil : inside, tiles = pages.indices.contains(page) ? pages[page] : [], count = searching ? results.count : apps?.count ?? tiles.count
        func step(_ n: Int) { guard count > 0 else { return }; cursor = min(max(0, (cursor ?? (n > 0 ? -n : count)) + n), count - 1) }
        // An open folder covers the page, so the keys belong to it.
        if let apps {
            let wide = Self.folderColumns(apps.count)
            switch k {
            case kVK_Return, kVK_ANSI_KeypadEnter: if let i = cursor, apps.indices.contains(i), let a = byID[apps[i]] { open(a) }; return true
            case kVK_LeftArrow: step(-1); return true
            case kVK_RightArrow: step(1); return true
            case kVK_DownArrow: cursor == nil ? step(1) : step(wide); return true
            case kVK_UpArrow: step(cursor == nil ? -1 : -wide); return true
            default: return false
            }
        }
        switch k {
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if searching { if let i = cursor ?? 0 as Int?, results.indices.contains(i) { open(results[i]) } }
            else if let i = cursor, tiles.indices.contains(i) { if tiles[i].isFolder { folder = tiles[i].id } else if let a = byID[tiles[i].id] { open(a) } }
            return true
        case kVK_LeftArrow: if searching || cursor != nil { if !searching, cursor == 0, page > 0 { turn(-1) } else { step(-1) } } else { turn(-1) }; return true
        case kVK_RightArrow: if searching || cursor != nil { if !searching, cursor == count - 1, page < pages.count - 1 { turn(1) } else { step(1) } } else { turn(1) }; return true
        case kVK_DownArrow: if !searching && cursor == nil && p.vertical { turn(1) } else { cursor == nil ? step(1) : step(p.cols) }; return true
        case kVK_UpArrow: if !searching && cursor == nil && p.vertical { turn(-1) } else if let c = cursor, c < p.cols, !searching { cursor = nil } else { step(-p.cols) }; return true
        default: return false
        }
    }
    private func scroll(_ e: NSEvent) -> Bool {
        guard panel != nil, e.window === panel, !searching, folder == nil else { return false }
        if e.phase == .began || e.phase == .mayBegin { swipe = 0; spent = false }
        guard e.momentumPhase == [] else { return true }
        let dx = e.scrollingDeltaX, dy = e.scrollingDeltaY, d = p.vertical || abs(dy) > abs(dx) && !e.hasPreciseScrollingDeltas ? dy : dx
        if !e.hasPreciseScrollingDeltas { if d != 0, Date().timeIntervalSince(wheelAt) > 0.25 { wheelAt = Date(); turn(d < 0 ? 1 : -1) }; return true }
        swipe += d; if !spent, abs(swipe) > 45 { spent = true; turn(swipe < 0 ? 1 : -1) }
        return true
    }
    private var wheelAt = Date.distantPast
    /// Opens when the pointer is pushed into the chosen corner. It must leave the corner before it can open again.
    func pointer(_ m: NSPoint) {
        guard p.on, p.corner != .off, let s = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(m) }) else { return }
        let d = Self.distance(m, s.frame, p.corner)
        if d > 40 { armed = true } else if d < 3, armed, NSEvent.pressedMouseButtons == 0 { armed = false; toggle() }
    }
    static func distance(_ m: NSPoint, _ f: NSRect, _ c: LaunchPrefs.Corner) -> CGFloat {
        let x = c == .topLeft || c == .bottomLeft ? f.minX : f.maxX, y = c == .topLeft || c == .topRight ? f.maxY : f.minY; return max(abs(m.x - x), abs(m.y - y))
    }

    // MARK: Shortcuts, saving and backups

    private(set) var shortcutFailed = false
    static let spare = Shortcut(code: UInt32(kVK_Space), mods: UInt32(cmdKey | shiftKey))
    /// Moves the shortcut everyone started with to Control and Command, once. One you chose yourself stays.
    static func newShortcut(_ d: UserDefaults = .standard) { guard !d.bool(forKey: "launchTap") else { return }; d.set(true, forKey: "launchTap"); if Prefs.shared.launch.shortcut == spare { Prefs.shared.launch.shortcut = LaunchPrefs().shortcut } }
    func register() {
        let a = Hotkeys.shared.bind("launcher", p.on ? p.shortcut : nil) { Launcher.shared.toggle() }, b = Hotkeys.shared.bind("launcher.mode", p.on ? p.modeShortcut : nil) { Launcher.shared.flip() }
        // Watching modifiers needs Accessibility. Until that is allowed, the older shortcut keeps the launcher reachable.
        Hotkeys.shared.bind("launcher.spare", p.on && p.shortcut?.tap == true && !AXIsProcessTrusted() ? Self.spare : nil) { Launcher.shared.toggle() }
        shortcutFailed = !a || !b
        objectWillChange.send()
    }
    struct Backup: Codable { var layout: Layout, hidden: [String], names: [String: String] }
    private func save() { guard live, let d = try? JSONEncoder().encode(layout) else { return }; UserDefaults.standard.set(d, forKey: "launchLayout"); Self.keep(backupData(), in: Self.backups) }
    func backupData() -> Data { (try? JSONEncoder().encode(Backup(layout: layout, hidden: p.hidden, names: p.names))) ?? Data() }
    static let backups = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Onset/Launcher backups")
    /// Keeps a copy at most every two days, and the latest 14.
    static func keep(_ d: Data, in dir: URL, now: Date = Date()) {
        let fm = FileManager.default; try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HHmmss"; f.timeZone = TimeZone(identifier: "UTC")
        let old = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted()
        if let l = old.last { if let t = f.date(from: String(l.dropLast(5))), now.timeIntervalSince(t) < 48 * 3600 { return }; if (try? Data(contentsOf: dir.appendingPathComponent(l))) == d { return } }
        guard (try? d.write(to: dir.appendingPathComponent(f.string(from: now) + ".json"), options: .atomic)) != nil else { return }
        for x in old.prefix(max(0, old.count + 1 - 14)) { try? fm.removeItem(at: dir.appendingPathComponent(x)) }
    }
    func export() { let s = NSSavePanel(); s.nameFieldStringValue = "Onset launcher.json"; s.allowedContentTypes = [.json]; NSApp.activate(ignoringOtherApps: true); if s.runModal() == .OK, let u = s.url { try? backupData().write(to: u) } }
    func restore() -> String? {
        let o = NSOpenPanel(); o.allowedContentTypes = [.json]; o.directoryURL = Self.backups; NSApp.activate(ignoringOtherApps: true)
        guard o.runModal() == .OK, let u = o.url else { return nil }
        guard let d = try? Data(contentsOf: u), let b = try? JSONDecoder().decode(Backup.self, from: d) else { return "That file isn't an Onset launcher backup." }
        Prefs.shared.launch.hidden = b.hidden; Prefs.shared.launch.names = b.names; var l = b.layout; l.sync(apps.map(\.id)); layout = l; return "Restored."
    }
}

// MARK: Views

struct LauncherView: View {
    @ObservedObject var l = Launcher.shared
    @ObservedObject var prefs = Prefs.shared
    let compact: Bool
    @FocusState private var typing: Bool
    private var p: LaunchPrefs { prefs.launch }
    var body: some View {
        GeometryReader { g in
            let pages = l.pages, top: CGFloat = compact ? 62 : max(96, g.size.height * 0.11), bottom: CGFloat = compact ? 34 : 74, side: CGFloat = compact ? 18 : g.size.width * 0.07
            let area = CGSize(width: g.size.width - side * 2, height: g.size.height - top - bottom), cell = CGSize(width: area.width / CGFloat(p.cols), height: area.height / CGFloat(p.lines))
            let icon = min(CGFloat(p.icon), cell.width - 18, cell.height - 30)
            ZStack(alignment: .top) {
                SkinFill(skin: p.skin, corner: compact ? 26 : 0).contentShape(Rectangle()).onTapGesture { tapOutside() }
                    .contextMenu { Button("New Folder") { l.edit { $0.pages[min(l.page, $0.pages.count - 1)].append(.folder("New folder", [])) } }; Button("Sort by Name") { l.edit { $0.sort { $0.name ?? l.title($0.id) } } }; Divider(); Button(compact ? "Use Full Screen" : "Use Compact Panel") { l.flip() }; Button("Launcher Settings…") { l.hide(); MainWindow.shared.show(.launcher) } }
                if l.searching { results(cell, icon, area).padding(.top, top) }
                else {
                    ZStack {
                        ForEach(Array(pages.enumerated()), id: \.offset) { n, tiles in
                            if abs(n - l.page) <= 1 { grid(tiles, cell, icon, n).frame(width: area.width, height: area.height, alignment: .topLeading)
                                .offset(x: p.vertical ? 0 : CGFloat(n - l.page) * g.size.width, y: p.vertical ? CGFloat(n - l.page) * g.size.height : 0) }
                        }
                    }.frame(width: g.size.width, height: area.height).padding(.top, top)
                    if l.dragging != nil { HStack { EdgeTurn(n: -1); Spacer(); EdgeTurn(n: 1) }.padding(.vertical, top) }
                    if pages.count > 1 { HStack(spacing: 9) { ForEach(pages.indices, id: \.self) { n in Button { l.turn(n - l.page) } label: { Circle().fill(.white.opacity(n == l.page ? 0.95 : 0.3)).frame(width: 7, height: 7).padding(3).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Page \(n + 1)") } }.frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, compact ? 12 : 34) }
                }
                search.padding(.top, compact ? 16 : top * 0.42)
                if !l.picked.isEmpty { batch.frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, compact ? 34 : 64) }
                if let id = l.folder, let f = l.layout.all.first(where: { $0.id == id }) { folderCard(f, icon, g.size) }
            }.clipShape(RoundedRectangle(cornerRadius: compact ? 26 : 0, style: .continuous))
                .overlay { if compact { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 1) } }
        }.ignoresSafeArea().foregroundStyle(.white).environment(\.colorScheme, .dark).onAppear { typing = true }
            .onChange(of: l.renaming) { _, r in if r == nil { typing = true } }
    }
    private func tapOutside() { if l.folder != nil { if NSEvent.modifierFlags.intersection([.shift, .option]).isEmpty { l.folder = nil } else { l.hide() } } else if !l.picked.isEmpty { l.picked = [] } else { l.hide() } }
    private var search: some View {
        HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.6)); TextField("Search apps", text: $l.query).textFieldStyle(.plain).focused($typing); if !l.query.isEmpty { Button { l.query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.white.opacity(0.6)).accessibilityLabel("Clear search") } }
            .font(.system(size: 14)).padding(.horizontal, 12).frame(width: 270, height: 34).background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
    }
    private var batch: some View {
        HStack(spacing: 12) { Text("\(l.picked.count) selected").font(.system(size: 12.5, weight: .semibold))
            Button("Make folder") { let i = l.pages.flatMap { $0 }.map(\.id).filter(l.picked.contains); if let f = i.first { var id: String?; l.edit { id = $0.group(Array(i.dropFirst()), into: f) }; l.folder = id }; l.picked = [] }.disabled(l.picked.count < 2)
            Button("New page") { let i = Array(l.picked); l.edit { $0.send(i, toPage: $0.pages.count) }; l.picked = [] }
            Button("Hide") { prefs.launch.hidden += l.picked.filter { !$0.hasPrefix("folder:") }; l.picked = [] }; Button("Done") { l.picked = [] } }
            .buttonStyle(.plain).font(.system(size: 12.5)).padding(.horizontal, 18).frame(height: 38).background(Color(white: 0.1).opacity(0.92), in: Capsule())
    }
    private func grid(_ tiles: [Layout.Tile], _ c: CGSize, _ icon: CGFloat, _ n: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(c.width), spacing: 0), count: p.cols), spacing: 0) {
            ForEach(Array(tiles.enumerated()), id: \.element.id) { i, t in TileView(tile: t, icon: icon, on: n == l.page && l.folder == nil && l.cursor == i, folder: nil).frame(width: c.width, height: c.height) }
        }
    }
    @ViewBuilder private func results(_ c: CGSize, _ icon: CGFloat, _ area: CGSize) -> some View {
        let r = l.results
        if r.isEmpty { VStack(spacing: 6) { Text("No apps found").font(.system(size: 18, weight: .semibold)); Text("Try part of the name.").foregroundStyle(.white.opacity(0.6)) }.frame(height: area.height * 0.6) }
        else { ScrollViewReader { s in ScrollView(showsIndicators: false) { LazyVGrid(columns: Array(repeating: GridItem(.fixed(c.width), spacing: 0), count: p.cols), spacing: 0) {
            ForEach(Array(r.enumerated()), id: \.element.id) { i, a in TileView(tile: .app(a.id), icon: icon, on: (l.cursor ?? 0) == i, folder: nil).frame(width: c.width, height: c.height).id(i) } } }.frame(width: area.width, height: area.height).onChange(of: l.cursor) { _, n in if let n { s.scrollTo(n) } } } }
    }
    private func folderCard(_ f: Layout.Tile, _ icon: CGFloat, _ size: CGSize) -> some View {
        let apps = (f.apps ?? []).filter { !p.hidden.contains($0) }, cols = Launcher.folderColumns(apps.count), cell = icon + 40, w = min(size.width - 40, CGFloat(cols) * cell + 40)
        return ZStack {
            Color.black.opacity(0.4).contentShape(Rectangle()).onTapGesture { tapOutside() }
                .onDrop(of: [.text], delegate: TileDrop { id, _ in l.edit { $0.leave(id, folder: f.id) }; l.folder = nil })
            VStack(spacing: 14) {
                NameField(id: f.id, name: f.name ?? "", size: 19) { n in l.edit { $0.rename(f.id, n) } }
                if apps.isEmpty { Text("Hold Option and drag an app onto this folder to add it.").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.6)).frame(height: cell) }
                ScrollView(showsIndicators: false) { LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell), spacing: 0), count: cols), spacing: 8) { ForEach(Array(apps.enumerated()), id: \.element) { i, a in TileView(tile: .app(a), icon: icon, on: l.cursor == i, folder: f.id).frame(width: cell, height: cell) } } }.frame(height: min(size.height - 180, CGFloat((max(1, apps.count) + cols - 1) / cols) * (cell + 8)))
            }.padding(22).frame(width: w).background(Color(white: 0.11).opacity(0.94), in: RoundedRectangle(cornerRadius: 26, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
        }.transition(.opacity)
    }
}
/// Holding a dragged app at the side turns the page.
private struct EdgeTurn: View {
    let n: Int; @State private var over = false; @State private var timer: Timer?
    var body: some View {
        Color.white.opacity(over ? 0.10 : 0.001).frame(width: 46).clipShape(RoundedRectangle(cornerRadius: 14)).onDrop(of: [.text], isTargeted: $over) { _ in false }
            .onChange(of: over) { _, o in timer?.invalidate(); timer = nil; if o { timer = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { _ in Launcher.shared.turn(n) } } }
            .onDisappear { timer?.invalidate() }
    }
}
private struct TileDrop: DropDelegate {
    let act: (String, NSEvent.ModifierFlags) -> Void
    func validateDrop(info: DropInfo) -> Bool { Launcher.shared.dragging != nil }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool { guard let id = Launcher.shared.dragging else { return false }; Launcher.shared.dragging = nil; act(id, NSEvent.modifierFlags); return true }
}
private struct NameField: View {
    let id: String, name: String, size: CGFloat, done: (String) -> Void
    @ObservedObject var l = Launcher.shared
    @State private var text = ""; @FocusState private var on: Bool
    var body: some View {
        if l.renaming == id { TextField("Name", text: $text).textFieldStyle(.plain).multilineTextAlignment(.center).font(.system(size: size, weight: .semibold)).focused($on).onAppear { text = name; on = true }.onSubmit { done(text); l.renaming = nil }.padding(.vertical, 2).background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 6)) }
        else { Text(name).font(.system(size: size, weight: size > 14 ? .semibold : .medium)).lineLimit(1).truncationMode(.tail).onTapGesture(count: size > 14 ? 1 : 2) { l.renaming = id } }
    }
}
struct TileView: View {
    let tile: Layout.Tile, icon: CGFloat, on: Bool, folder: String?
    @ObservedObject var l = Launcher.shared
    @State private var over = false
    var body: some View {
        let chosen = l.picked.contains(tile.id)
        VStack(spacing: 6) {
            picture.scaleEffect(over ? 1.08 : 1).overlay(alignment: .topTrailing) { if chosen { Image(systemName: "checkmark.circle.fill").font(.system(size: 18)).foregroundStyle(.black, Theme.accent) } }
            NameField(id: tile.id, name: tile.name ?? l.title(tile.id), size: 12) { n in if tile.isFolder { l.edit { $0.rename(tile.id, n) } } else { let t = n.trimmingCharacters(in: .whitespaces); Prefs.shared.launch.names[tile.id] = t.isEmpty || t == l.byID[tile.id]?.name ? nil : t } }.frame(maxWidth: icon + 34).shadow(color: .black.opacity(0.5), radius: 2, y: 1)
        }
        .padding(8).background((on || chosen) ? Color.white.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous)).contentShape(Rectangle())
        .onTapGesture { if NSEvent.modifierFlags.contains(.command) || !l.picked.isEmpty { if chosen { l.picked.remove(tile.id) } else { l.picked.insert(tile.id) } } else if tile.isFolder { withAnimation(.easeOut(duration: 0.15)) { l.folder = tile.id } } else if let a = l.byID[tile.id] { l.open(a) } }
        .onDrag { l.drag(tile.id); return NSItemProvider(object: tile.id as NSString) }
        .onDrop(of: [.text], isTargeted: $over) { _ in dropped() }
        .contextMenu { menu }.animation(.easeOut(duration: 0.12), value: over)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityLabel(tile.name.map { "\($0), folder" } ?? l.title(tile.id))
    }
    /// A plain drop reorders, Shift swaps, and Option makes a folder. Dropping an app on a folder always adds it.
    private func dropped() -> Bool {
        guard let id = l.dragging else { return false }; l.dragging = nil
        guard id != tile.id, folder == nil else { return false }
        let f = NSEvent.modifierFlags
        l.edit { if f.contains(.shift) { $0.swap(id, tile.id) } else if f.contains(.option) || (tile.isFolder && !id.hasPrefix("folder:")) { $0.group([id], into: tile.id) } else { $0.move(id, onto: tile.id) } }
        return true
    }
    @ViewBuilder private var picture: some View {
        if let a = tile.apps {
            RoundedRectangle(cornerRadius: icon * 0.23, style: .continuous).fill(.white.opacity(0.16)).frame(width: icon, height: icon).overlay {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(icon * 0.24), spacing: icon * 0.04), count: 3), spacing: icon * 0.04) { ForEach(a.prefix(9), id: \.self) { i in if let e = l.byID[i] { Image(nsImage: l.icon(e)).resizable().frame(width: icon * 0.24, height: icon * 0.24) } } }.padding(icon * 0.09).frame(width: icon, height: icon, alignment: .topLeading) }
        } else if let e = l.byID[tile.id] { Image(nsImage: l.icon(e)).resizable().interpolation(.high).frame(width: icon, height: icon) } else { Color.clear.frame(width: icon, height: icon) }
    }
    @ViewBuilder private var menu: some View {
        if tile.isFolder {
            Button("Open") { l.folder = tile.id }; Button("Rename") { l.renaming = tile.id }; Button("Remove Folder, Keep Apps") { l.edit { $0.dissolve(tile.id) } }
        } else if let a = l.byID[tile.id] {
            Button("Open") { l.open(a) }; Button("Show in Finder") { l.hide(); NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: a.path)]) }; Button("Rename") { l.renaming = tile.id }
            if Prefs.shared.launch.names[tile.id] != nil { Button("Use Original Name") { Prefs.shared.launch.names[tile.id] = nil } }
            Button("Hide") { Prefs.shared.launch.hidden.append(tile.id) }
            if let f = folder { Button("Take Out of Folder") { l.edit { $0.leave(tile.id, folder: f) } } } else { Button(l.picked.contains(tile.id) ? "Deselect" : "Select") { if l.picked.remove(tile.id) == nil { l.picked.insert(tile.id) } } }
        }
        if folder == nil {
            Menu("Move to Page") { ForEach(l.pages.indices, id: \.self) { n in Button("Page \(n + 1)") { l.edit { $0.send([tile.id], toPage: n) } }.disabled(n == l.page) }; Divider(); Button("New Page at Start") { l.edit { $0.insertPage([tile.id], at: 0) } }; Button("New Page After This") { let n = l.page + 1; l.edit { $0.insertPage([tile.id], at: n) } }; Button("New Page at End") { l.edit { $0.send([tile.id], toPage: $0.pages.count) } } }
                .disabled(Prefs.shared.launch.autoFill).help("Turn off Fill gaps to keep apps on separate pages")
            let f = l.layout.all.filter { $0.isFolder && $0.id != tile.id }
            if !tile.isFolder, !f.isEmpty { Menu("Add to Folder") { ForEach(f) { x in Button(x.name ?? "Folder") { l.edit { $0.group([tile.id], into: x.id) } } } } }
        }
    }
}

/// Records the next key press as a shortcut.
struct ShortcutField: View {
    @Binding var value: Shortcut?
    @State private var recording = false; @State private var monitor: Any?; @State private var note: String?; @State private var held: UInt32 = 0
    var body: some View {
        HStack(spacing: 6) {
            if let n = note { Text(n).font(.system(size: 11)).foregroundStyle(.secondary) }
            Button(recording ? "Press keys" : value?.text ?? "Set shortcut") { recording ? stop() : start() }.frame(minWidth: 100)
            if value != nil { Button { value = nil } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Remove shortcut") }
        }.onDisappear { stop() }
    }
    private func start() {
        recording = true; note = nil; held = 0; Hotkeys.shared.paused = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { e in
            if e.type == .flagsChanged { // two or more modifiers let go without a key are a shortcut too
                let m = Shortcut.carbon(e.modifierFlags); held |= m
                if m == 0 { if held.nonzeroBitCount > 1 { value = Shortcut.tap(Int(held)); stop() }; held = 0 }
                return e
            }
            if Int(e.keyCode) == kVK_Escape { stop(); return nil }
            let m = Shortcut.carbon(e.modifierFlags), c = UInt32(e.keyCode)
            if Shortcut.ok(code: c, mods: m) { value = Shortcut(code: c, mods: m); stop() } else { note = "Add Command, Option or Control" }
            return nil
        }
    }
    private func stop() { if recording { DispatchQueue.main.async { Hotkeys.shared.paused = false } }; recording = false; if let m = monitor { NSEvent.removeMonitor(m); monitor = nil } }
}
struct LauncherPage: View {
    @ObservedObject var p = Prefs.shared
    @ObservedObject var l = Launcher.shared
    @State private var confirm = false; @State private var note: String?
    var body: some View {
        Scroll {
            Head(t: "Launcher", d: p.launch.wheel ? "Your apps in a wheel around the pointer" : "Every app on this Mac, one shortcut away") { Button("Open launcher") { l.show() }.buttonStyle(.borderedProminent).disabled(!p.launch.on) }
            Panel {
                Toggle("Use the launcher", isOn: $p.launch.on)
                HStack { Text("Open and close").font(.system(size: 13)); Spacer(); ShortcutField(value: $p.launch.shortcut) }
                if !p.launch.wheel { HStack { Text("Switch between full screen and compact").font(.system(size: 13)); Spacer(); ShortcutField(value: $p.launch.modeShortcut) } }
                if p.launch.shortcut?.tap == true { Text(AXIsProcessTrusted() ? "Press \(p.launch.shortcut!.text) together and let go." : "\(p.launch.shortcut!.text) needs Accessibility access. Until you allow it, use \(Launcher.spare.text).").font(.system(size: 12)).foregroundStyle(.secondary) }
                if l.shortcutFailed { Text("Another app already uses that shortcut. Choose a different one.").font(.system(size: 12)).foregroundStyle(Theme.ember) }
                HStack { Text("Open from a screen corner").font(.system(size: 13)); Spacer(); Picker("Corner", selection: $p.launch.corner) { ForEach(LaunchPrefs.Corner.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 150, alignment: .trailing) }
                HStack { Text("Style").font(.system(size: 13)); Spacer(); Picker("Style", selection: style) { Text("Wheel").tag(0); Text("Full screen").tag(1); Text("Compact").tag(2) }.pickerStyle(.segmented).labelsHidden().frame(width: 260, alignment: .trailing) }
            }.toggleStyle(Trailing())
            if p.launch.wheel { Panel { RingPicker(); Toggle("Include apps in your home folder", isOn: $p.launch.scanHome).toggleStyle(Trailing()) } } else { layout }
            Panel { Text("Background").font(.headline); SkinEditor(skin: $p.launch.skin, finishes: [.solid, .gradient, .moonlight, .clear, .frosted]) }
            if !p.launch.wheel { arrangement }
        }.alert("Reset the arrangement?", isPresented: $confirm) { Button("Reset", role: .destructive) { l.layout.reset(l.apps.map(\.id)) }; Button("Cancel", role: .cancel) {} } message: { Text("Apps go back to alphabetical order and folders are removed. Names and hidden apps stay.") }
    }
    private var style: Binding<Int> { Binding(get: { p.launch.wheel ? 0 : p.launch.compact ? 2 : 1 }, set: { var n = p.launch; n.wheel = $0 == 0; if $0 > 0 { n.compact = $0 == 2 }; p.launch = n }) }
    private var layout: some View {
            Panel {
                Text("Layout").font(.headline)
                if p.launch.compact { slide("Panel size", $p.launch.panel, 0.7...1.3, "\(Int(p.launch.panel * 100))%") }
                HStack { Text("Grid").font(.system(size: 13)); Spacer(); ForEach([("Small", 7, 5, 72.0), ("Medium", 6, 4, 88.0), ("Large", 5, 3, 112.0)], id: \.0) { x in Button(x.0) { p.launch.columns = x.1; p.launch.rows = x.2; p.launch.icon = x.3 }.controlSize(.small) } }
                Stepper(value: $p.launch.columns, in: LaunchPrefs.columnRange) { HStack { Text("Columns"); Spacer(); Text("\(p.launch.columns)").monospacedDigit().foregroundStyle(.secondary) }.font(.system(size: 13)) }
                Stepper(value: $p.launch.rows, in: LaunchPrefs.rowRange) { HStack { Text("Rows"); Spacer(); Text("\(p.launch.rows)").monospacedDigit().foregroundStyle(.secondary) }.font(.system(size: 13)) }
                slide("Icon size", $p.launch.icon, 48...128, "\(Int(p.launch.icon)) pt")
                HStack { Text("Turn pages").font(.system(size: 13)); Spacer(); Picker("Turn pages", selection: $p.launch.vertical) { Text("Sideways").tag(false); Text("Up and down").tag(true) }.pickerStyle(.segmented).labelsHidden().frame(width: 210, alignment: .trailing) }
                HStack { Text("Open on").font(.system(size: 13)); Spacer(); Picker("Open on", selection: $p.launch.home) { Text("The last page").tag(0); ForEach(1...max(1, l.pages.count, p.launch.home), id: \.self) { Text("Page \($0)").tag($0) } }.labelsHidden().frame(width: 150, alignment: .trailing) }
                Toggle(isOn: $p.launch.autoFill) { label("Fill gaps", "Keeps every page full. Turn this off to arrange pages yourself.") }
                Toggle("Include apps in your home folder", isOn: $p.launch.scanHome)
            }.toggleStyle(Trailing())
    }
    @ViewBuilder private var arrangement: some View {
            if !p.launch.hidden.isEmpty { Panel { Text("Hidden apps").font(.headline); ForEach(p.launch.hidden, id: \.self) { h in HStack { if let a = l.byID[h] { Image(nsImage: l.icon(a)).resizable().frame(width: 20, height: 20) }; Text(l.title(h)).font(.system(size: 12.5)); Spacer(); Button("Show") { p.launch.hidden.removeAll { $0 == h } }.controlSize(.small) } } } }
            Panel {
                Text("Arrangement").font(.headline)
                HStack { Button("Export") { l.export() }; Button("Restore") { note = l.restore() }; Spacer(); Button("Reset arrangement") { confirm = true } }.controlSize(.small)
                Text(note ?? "Onset also saves a copy every two days and keeps the last 14.").font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            Text("Drag to reorder. Hold Option while dropping to make a folder, or Shift to swap two apps. Command-click selects several.").font(.system(size: 12)).foregroundStyle(.secondary)
    }
}
