import AppKit
import ApplicationServices
import SwiftUI

/// What the resting notch says for a moment: a message that just came in, or headphones that just connected. Nothing runs here while there is nothing to say.
final class Herald: ObservableObject {
    static let shared = Herald()
    @Published private(set) var card: Transient?
    /// The notch the pointer rests on, which keeps its card there.
    private var held: ObjectIdentifier?, turn = 0
    /// Whether a notch can be seen right now. Where it can't, macOS keeps showing its own banners.
    var seen: () -> Bool = { NotchManager.shared.seen }
    /// Whether a notch is there at all, open or not. What arrives while it is open waits until it closes.
    var takes: () -> Bool = { NotchManager.shared.takes }
    private var next: (Transient, Double, Date)?
    /// The notch just closed.
    func closed() { guard let n = next else { return }; next = nil; if Date().timeIntervalSince(n.2) < 60 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.show(n.0, for: n.1) } } }
    static func fits(_ t: Transient) -> Bool { switch t { case .message, .ears, .device: return true; default: return false } }
    func show(_ t: Transient, for s: Double) {
        guard Self.fits(t) else { return }; guard seen() else { if case .message = t, takes() { next = (t, s, Date()) }; return }; turn += 1; let mine = turn
        withAnimation(Theme.spring) { card = t }; wait(mine, s); moved()
    }
    func hold(_ c: AnyObject, _ on: Bool) { let i = ObjectIdentifier(c); if on { held = i } else if held == i { held = nil } }
    func away() { turn += 1; held = nil; guard card != nil else { return }; withAnimation(Theme.spring) { card = nil }; moved() }
    /// A click goes to what it came from.
    func tap() { if case .message(let n) = card { Inbox.shared.open(n) }; away() }
    /// For pictures.
    func pose(_ t: Transient?) { turn += 1; card = t }
    private func wait(_ mine: Int, _ s: Double) { DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in guard let self, self.turn == mine else { return }; if self.held != nil { self.wait(mine, 0.6) } else { self.away() } } }
    /// The notch has another size now, and the pointer may already be on it.
    private func moved() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { NotchManager.shared.controllers.forEach { $0.mouseMoved() } } }
}

/// The card itself, on the notch's own black.
struct HeraldCard: View {
    let t: Transient
    @ObservedObject private var p = Prefs.shared
    static let wide: CGFloat = 344
    static func tall(_ t: Transient) -> CGFloat { if case .message(let n) = t { return Prefs.shared.messagePreviews && n.body.count > 40 ? 60 : 46 }; return 64 }
    var body: some View { said.frame(height: Self.tall(t)) }
    @ViewBuilder private var said: some View {
        switch t {
        case .message(let n):
            HStack(spacing: 12) {
                AppIcon(bundle: n.bundle, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) { Text(p.messagePreviews ? n.title : n.app).font(.system(size: 13.5, weight: .semibold)).lineLimit(1); Spacer(minLength: 0); if p.messagePreviews, n.title != n.app { Text(n.app).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1).layoutPriority(-1) } }
                    Text(p.messagePreviews ? n.body : "New notification").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.74)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                }
            }.accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
        case .ears(let n, let k, let w, let on): EarCard(name: n, kind: k, power: w, on: on)
        case .device(let n, let s, let w, let on):
            HStack(spacing: 14) {
                Image(systemName: s).font(.system(size: 24, weight: .medium)).frame(width: 52, height: 52).background(.white.opacity(0.1), in: Circle()).opacity(on ? 1 : 0.5)
                VStack(alignment: .leading, spacing: 2) { Text(n).font(.system(size: 14, weight: .semibold)).lineLimit(1); Text(on ? "Connected" : "Disconnected").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)) }
                Spacer(minLength: 2); if on, let w { EarRing(value: w, size: 32) }
            }.accessibilityElement(children: .combine)
        default: EmptyView()
        }
    }
}

/// Reads macOS's banners the moment they appear, and moves them off the screen because the notch shows them. It sleeps until macOS says a banner is there.
final class Banners {
    static let shared = Banners()
    /// What macOS shows at the top right.
    struct Look: Equatable { var banners = 0, alerts = 0, center = false }
    static func look(_ n: ScreenNode) -> Look {
        var l = Look()
        func walk(_ x: ScreenNode) {
            switch x.subrole { case "AXNotificationCenterBanner": l.banners += 1; return; case "AXNotificationCenterAlert": l.alerts += 1; return; case "AXNotificationListItems": l.center = true; default: break }
            if x.ident == "widget-editor-button" { l.center = true }; x.children.forEach(walk)
        }
        walk(n); if l.center { l.banners = 0 }; return l
    }
    /// Calls, AirDrop and macOS itself need their buttons, and so does anything whose sender isn't known.
    static func asks(_ b: String?) -> Bool { guard let b else { return true }; let usual = ["com.apple.MobileSMS", "com.apple.mail", "com.apple.iCal", "com.apple.reminders", "com.apple.Notes"]; return b.isEmpty || b.hasPrefix("com.apple.") && !usual.contains(b) }
    /// Only plain banners that the notch shows itself. Alerts wait for an answer, apps you muted here keep their banners, and Notification Center is yours to open.
    static func hides(_ n: ScreenNode, muted: [String], alerts: Bool = false) -> Bool {
        let l = look(n), notes = Inbox.parse(n)
        return l.banners + l.alerts > 0 && (l.alerts == 0 || alerts) && !l.center && notes.count == l.banners + l.alerts && notes.allSatisfy { $0.bundle != "app.cove.Cove" && !muted.contains($0.app) && (l.alerts == 0 || !asks($0.bundle)) }
    }

    private var loop: CFRunLoop?, eye: AXObserver?, of: pid_t = 0, window: AXUIElement?, home = CGPoint.zero, out = false, had = false, since = Date()
    /// Called every few seconds. It only does something the first time, and after macOS restarted its Notification Center.
    func ensure() {
        guard AXIsProcessTrusted(), let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first?.processIdentifier, nc != of || eye == nil else { return }
        if loop == nil {
            let up = DispatchSemaphore(value: 0)
            let t = Thread { [weak self] in self?.loop = CFRunLoopGetCurrent(); let keep = Timer(timeInterval: 86400, repeats: true) { _ in }; RunLoop.current.add(keep, forMode: .default); up.signal(); RunLoop.current.run() }
            t.name = "app.cove.banners"; t.qualityOfService = .userInteractive; t.start(); up.wait()
        }
        run { [weak self] in self?.follow(nc) }
    }
    private func run(_ f: @escaping () -> Void) { guard let l = loop else { return }; CFRunLoopPerformBlock(l, CFRunLoopMode.defaultMode.rawValue, f); CFRunLoopWakeUp(l) }
    private func follow(_ nc: pid_t) {
        if let e = eye { CFRunLoopRemoveSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(e), .defaultMode); eye = nil }
        var o: AXObserver?; let app = AXUIElementCreateApplication(nc); AXUIElementSetMessagingTimeout(app, 0.5)
        guard AXObserverCreate(nc, { _, w, _, me in Unmanaged<Banners>.fromOpaque(me!).takeUnretainedValue().opened(w) }, &o) == .success, let o, AXObserverAddNotification(o, app, kAXWindowCreatedNotification as CFString, Unmanaged.passUnretained(self).toOpaque()) == .success else { return }
        CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(o), .defaultMode); eye = o; of = nc
    }
    private func opened(_ w: AXUIElement) { AXUIElementSetMessagingTimeout(w, 0.4); window = w; since = Date(); out = false; had = false; home = Self.place(w) ?? .zero; if home.x < -10000 { home = .zero }
        // Off the screen before it is drawn. Should it turn out to be something else, it is back a moment later.
        let p = Prefs.shared; if p.showMessages, p.hideBanners, DispatchQueue.main.sync(execute: { Herald.shared.takes() }) { Self.move(w, CGPoint(x: -20000, y: home.y)); out = true }; watch() }
    /// Looks at the window for as long as it is there, which is a few seconds. A second banner joins the first, and Notification Center can open in the same one.
    private func watch() {
        guard let w = window else { return }
        guard Self.place(w) != nil else { window = nil; out = false; _ = Inbox.shared.take([]); return }
        let n = Inbox.copy(w, depth: 1), p = Prefs.shared, l = Self.look(n), notes = l.center ? [] : Inbox.parse(n)
        // The banner is filled in just after its window appears.
        let soon = notes.isEmpty && !l.center && Date().timeIntervalSince(since) < 0.5
        if p.showMessages {
            let hide = p.hideBanners && Self.hides(n, muted: p.mutedApps, alerts: p.hideAlerts) && DispatchQueue.main.sync { Herald.shared.takes() }
            // A banner on its way out stays where it is, or its last moment would show. Only what has to be seen comes back.
            if !notes.isEmpty { had = true }; let going = had && l == Look()
            if hide != out, !soon, !going { Self.move(w, hide ? CGPoint(x: -20000, y: home.y) : home); out = hide }
            let fresh = Inbox.shared.take(notes); if !fresh.isEmpty { DispatchQueue.main.async { fresh.forEach(Inbox.shared.deliver) } }
        } else if out { Self.move(w, home); out = false }
        let t = Timer(timeInterval: soon ? 0.008 : Date().timeIntervalSince(since) > 20 ? 1 : 0.25, repeats: false) { [weak self] _ in guard let self, self.window == w else { return }; self.watch() }; RunLoop.current.add(t, forMode: .default)
    }
    /// Onset is quitting, so what is off the screen comes back.
    func release() { if let w = window, out { Self.move(w, home) }; window = nil }
    private static func place(_ w: AXUIElement) -> CGPoint? { var v: CFTypeRef?, p = CGPoint.zero; guard AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &v) == .success, let v, CFGetTypeID(v) == AXValueGetTypeID(), AXValueGetValue(v as! AXValue, .cgPoint, &p) else { return nil }; return p }
    private static func move(_ w: AXUIElement, _ p: CGPoint) { var p = p; if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, v) } }
}
