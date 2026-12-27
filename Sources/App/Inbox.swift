import AppKit
import ApplicationServices
import SwiftUI

/// A plain copy of the bits of an on-screen element Onset looks at, so the reading rules can be tested.
struct ScreenNode { var subrole = "", describe = "", ident = "", value = "", stacking = "", children: [ScreenNode] = [], element: AXUIElement? }

struct Note: Identifiable, Equatable {
    let id = UUID()
    var app: String, bundle: String?, title: String, body: String, date = Date()
    /// macOS's own banner, while it is there. Pressing it opens the very message.
    var element: AXUIElement?
    var key: String { [app, title, body].joined(separator: "\u{1}") }
    static func == (a: Note, b: Note) -> Bool { a.id == b.id }
}
struct Badge: Identifiable, Equatable { var id: String { name }; let name: String, path: String?, label: String; var count: Int { Int(label) ?? 0 } }

/// Shows notification banners from every app, plus the unread badges on the Dock.
/// It reads what is on screen through Accessibility and keeps it in memory only.
final class Inbox: ObservableObject {
    static let shared = Inbox()
    @Published var notes: [Note] = []
    @Published var badges: [Badge] = []
    @Published var unseen = 0
    /// Someone looked. Says so only when it changes something, because every page listens.
    func read() { if unseen != 0 { unseen = 0 } }
    var unread: Int { badges.reduce(0) { $0 + $1.count } }
    private let q = DispatchQueue(label: "app.cove.inbox", qos: .utility)
    private var timer: DispatchSourceTimer?, visible = Set<String>(), ticks = 0

    func start() {
        let t = DispatchSource.makeTimerSource(queue: q)
        t.schedule(deadline: .now() + 1, repeating: 5, leeway: .seconds(1)); t.setEventHandler { [weak self] in self?.poll() }; t.resume(); timer = t
    }
    private func poll() {
        guard AXIsProcessTrusted() else { return }
        ticks += 1; Banners.shared.ensure()
        // Banners announce themselves. Only the numbers on the Dock have to be looked at, and rarely while nobody sees them.
        if ticks % 6 == 1 || DispatchQueue.main.sync(execute: { Stats.shared.watchers > 0 }) {
            let b = Self.dockBadges()
            DispatchQueue.main.async { if b != self.badges { self.badges = b } }
        }
    }
    /// Returns notes that were not on screen a moment ago. Opening Notification Center shows many old ones at once; those are skipped.
    func take(_ now: [Note]) -> [Note] {
        let fresh = now.filter { !visible.contains($0.key) }
        visible = Set(now.map(\.key))
        return fresh.count > 3 ? [] : fresh
    }
    func deliver(_ n: Note) {
        guard n.bundle != "app.cove.Cove", !Prefs.shared.mutedApps.contains(n.app) else { return }
        notes = Array(([n] + notes).prefix(40)); unseen += 1
        Activities.shared.present(.message(n), for: 5)
    }
    func open(_ n: Note) {
        if let e = n.element { DispatchQueue.global(qos: .userInitiated).async { if AXUIElementPerformAction(e, kAXPressAction as CFString) != .success { DispatchQueue.main.async { self.launch(n) } } } } else { launch(n) }
    }
    private func launch(_ n: Note) {
        if let b = n.bundle, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b) { NSWorkspace.shared.openApplication(at: u, configuration: .init()) }
    }

    static func parse(_ root: ScreenNode) -> [Note] {
        if root.subrole == "AXNotificationCenterBanner" || root.subrole == "AXNotificationCenterAlert" { return note(root).map { [$0] } ?? [] }
        return root.children.flatMap(parse)
    }
    private static func note(_ n: ScreenNode) -> Note? {
        var named: [String: String] = [:], loose: [String] = []
        func walk(_ x: ScreenNode) {
            if !x.value.isEmpty { if ["title", "subtitle", "body"].contains(x.ident) { named[x.ident] = x.value } else { loose.append(x.value) } }
            x.children.forEach(walk)
        }
        n.children.forEach(walk)
        // The spoken description starts with the app's name: "Messages, Sam, See you at 6".
        let parts = n.describe.components(separatedBy: ", ")
        var bundle: String?
        if let r = n.stacking.range(of: "bundleIdentifier=") { bundle = String(n.stacking[r.upperBound...].prefix { $0 != "," && $0 != ";" && $0 != " " }) }
        let app = parts.first.flatMap { $0.isEmpty ? nil : $0 } ?? "Notification"
        let title = named["title"] ?? loose.first ?? (parts.count > 1 ? parts[1] : "")
        let body = [named["subtitle"], named["body"] ?? (named.isEmpty && loose.count > 1 ? loose[1] : nil)].compactMap { $0 }.joined(separator: ": ")
        guard !title.isEmpty || !body.isEmpty else { return nil }
        if bundle?.isEmpty != false { bundle = NSWorkspace.shared.runningApplications.first { $0.localizedName == app }?.bundleIdentifier }
        return Note(app: app, bundle: bundle, title: title.isEmpty ? app : title, body: body, element: n.element)
    }

    private static func attr(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
    static func copy(_ e: AXUIElement, depth: Int) -> ScreenNode {
        if depth == 0 { AXUIElementSetMessagingTimeout(e, 0.4) }
        func s(_ k: String) -> String { attr(e, k) as? String ?? "" }
        var n = ScreenNode(subrole: s(kAXSubroleAttribute))
        if n.subrole.hasPrefix("AXNotificationCenter") { n.describe = s(kAXDescriptionAttribute); n.stacking = s("AXStackingIdentifier"); n.element = e }
        else if depth > 3 { n.ident = s(kAXIdentifierAttribute); n.value = s(kAXValueAttribute) }
        guard depth < 12 else { return n }
        n.children = (attr(e, depth == 0 ? kAXWindowsAttribute : kAXChildrenAttribute) as? [AXUIElement] ?? []).prefix(40).map { copy($0, depth: depth + 1) }
        return n
    }
    private static func dockBadges() -> [Badge] {
        guard let d = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return [] }
        let app = AXUIElementCreateApplication(d.processIdentifier); AXUIElementSetMessagingTimeout(app, 0.4)
        return (attr(app, kAXChildrenAttribute) as? [AXUIElement] ?? []).flatMap { attr($0, kAXChildrenAttribute) as? [AXUIElement] ?? [] }.compactMap { i in
            guard let l = attr(i, "AXStatusLabel") as? String, !l.isEmpty, let t = attr(i, kAXTitleAttribute) as? String else { return nil }
            return Badge(name: t, path: (attr(i, kAXURLAttribute) as? URL)?.path, label: l)
        }
    }
}
