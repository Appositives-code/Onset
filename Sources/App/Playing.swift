import AppKit

/// Steps out of the way while a game is in front. Onset then listens to no key, click, scroll or pointer movement, and draws nothing over the game. What moves on the desktop carries on, and stops only when none of it can be seen, as with any other app.
final class Playing {
    static let shared = Playing()
    private(set) var on = false
    private var started = false, checks: [DispatchWorkItem] = []
    /// Tools that watch the mouse or keep a clock running. They pick up again after the game.
    static let resting: [Feat] = [.lyrics, .downloads, .movingCovers]
    private var rested: [Feat] = []

    func start() {
        guard !KeyTap.quiet, !started else { return }; started = true; let w = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didTerminateApplicationNotification] { w.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.look() } }
        look()
    }
    /// Looks now, and twice more, because a game often fills the screen a moment after it comes forward.
    func look() {
        guard started else { return }
        checks.forEach { $0.cancel() }; checks = []; check()
        for d in [1.5, 6] { let k = DispatchWorkItem { [weak self] in self?.check() }; checks.append(k); DispatchQueue.main.asyncAfter(deadline: .now() + d, execute: k) }
    }
    private var filled = 0, watch: Timer?
    /// A known game counts at once. A window that merely covers the display has to stay for a moment, because screenshot tools and pop-ups do that too, and the notch vanished with them.
    private func check() {
        guard !Activities.shared.locked, let a = NSWorkspace.shared.frontmostApplication else { filled = 0; set(false); return }
        if Self.known(a) { filled = 0; set(true); return }
        filled = Self.over(a) ? filled + 1 : 0; set(filled > 1)
    }
    func set(_ v: Bool) {
        guard v != on else { return }; on = v; let t = Tools.shared
        // A real game is never looked at while it runs. For anything else that covers the display it looks again, so the notch comes back when the window closes and not only when the app changes.
        watch?.invalidate(); watch = nil; if v, started, NSWorkspace.shared.frontmostApplication.map(Self.known) != true { let k = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.check() }; k.tolerance = 0.8; RunLoop.main.add(k, forMode: .common); watch = k }
        if v { rested = Self.resting.filter(t.has); rested.forEach { Act.lifecycle[$0]?(false) } }
        NotchManager.shared.rest(v); Skyfall.shared.rest(v)
        if !v { rested.filter(t.has).forEach { Act.lifecycle[$0]?(true) }; rested = [] }
    }

    // MARK: What counts as a game

    static func known(_ a: NSRunningApplication) -> Bool {
        guard a.processIdentifier != getpid() else { return false }
        let kind = a.bundleURL.flatMap(Bundle.init(url:))?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
        return game(id: a.bundleIdentifier, kind: kind, path: a.executableURL?.path ?? "")
    }
    private static func over(_ a: NSRunningApplication) -> Bool { a.processIdentifier != getpid() && a.bundleIdentifier?.hasPrefix("com.apple.") != true && fills(a.processIdentifier) }
    /// macOS files games under their own category. Minecraft and its launchers run as plain Java, which has none.
    static func game(id: String?, kind: String?, path: String) -> Bool {
        if let k = kind?.lowercased(), k.hasPrefix("public.app-category."), k.hasSuffix("games") { return true }
        let p = path.lowercased(), file = (p as NSString).lastPathComponent
        return file == "java" || file == "javaw" || p.contains("/steamapps/common/") || id == "com.roblox.RobloxPlayer"
    }
    /// A window above the menu bar that covers a whole display. Games that take over the screen do this, and ordinary full screen apps don't.
    private static func fills(_ pid: pid_t) -> Bool {
        let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0; CGGetActiveDisplayList(16, &ids, &n); let screens = ids.prefix(Int(n)).map(CGDisplayBounds)
        return l.contains { w in
            guard w[kCGWindowOwnerPID as String] as? pid_t == pid, let r = (w[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { return false }
            return covers(level: w[kCGWindowLayer as String] as? Int ?? 0, r, screens)
        }
    }
    static func covers(level: Int, _ r: CGRect, _ screens: [CGRect]) -> Bool { level >= Int(CGWindowLevelForKey(.mainMenuWindow)) && screens.contains { r.contains($0) } }
}
