import AppKit
import LocalAuthentication
import SwiftUI

/// What Onset checks your face for.
enum FaceUse: String, Codable, CaseIterable, Identifiable {
    case permissions, installs, updates, uninstall, clean, settings
    var id: String { rawValue }
    var title: String { ["permissions": "Turning on a permission", "installs": "Installing an app", "updates": "Updating Onset", "uninstall": "Uninstalling an app", "clean": "Cleaning up files", "settings": "Resetting or importing settings"][rawValue]! }
    var note: String { ["permissions": "Before Onset asks macOS for access", "installs": "From a disk image, straight into Applications, with no password", "updates": "Before the new version goes in", "uninstall": "Before anything moves to the Trash", "clean": "Before anything moves to the Trash", "settings": "Before every setting changes at once"][rawValue]! }
    var symbol: String { ["permissions": "hand.raised", "installs": "square.and.arrow.down", "updates": "arrow.down.circle", "uninstall": "xmark.bin", "clean": "sparkles", "settings": "slider.horizontal.3"][rawValue]! }
}
struct FacePrefs: Codable, Equatable {
    var on = true, off: [String] = [], apps: [String] = []
    /// Minutes one look counts for. Zero asks every time.
    var keep = 1
}

/// Asks for your face before something that matters. Touch ID and the Mac's own password window are always there instead.
/// Onset never sees a password: macOS draws that window and only says yes or no.
final class FacePass: ObservableObject {
    static let shared = FacePass()
    @Published private(set) var say = FaceDoor.Say.looking
    @Published private(set) var reason = ""
    @Published private(set) var up = false
    @Published private(set) var blind = false
    /// The buttons come out when they are likely to be wanted: after a moment, or when something is in the way.
    @Published private(set) var stuck = false
    /// The notch it grows out of.
    @Published private(set) var rest = CGSize(width: 193, height: 32)
    private(set) var hangs = true, top: CGFloat = 0, round: CGFloat = 11, lip: CGFloat = 4
    /// Strangers so far. After five, only Touch ID or the password will do.
    private var strangers = 0
    private var panel: NSPanel?, eye = DoorEye(), rule = DoorRule(limit: 0, move: true, most: 2), yes: (() -> Void)?, no: (() -> Void)?, good = -1e9, turn = 0, sheet = false
    private var p: FacePrefs { Tools.shared.face }
    /// Whether this is something to check for, as things stand.
    static func wants(_ u: FaceUse, _ p: FacePrefs, known: Bool) -> Bool { known && p.on && !p.off.contains(u.rawValue) }
    static func fresh(_ since: Double, _ now: Double, keep: Int) -> Bool { keep > 0 && now >= since && now - since < Double(keep) * 60 }

    func ask(_ u: FaceUse, _ why: String, _ then: @escaping () -> Void) {
        FaceDoor.shared.known { k in guard Self.wants(u, self.p, known: k != nil) else { then(); return }; self.check(why, then) }
    }
    /// For changes to Face Unlock itself, which always need the face that is already there.
    func own(_ why: String, _ then: @escaping () -> Void) { FaceDoor.shared.known { k in if k == nil { then() } else { self.check(why, then, always: true) } } }
    func check(_ why: String, _ then: @escaping () -> Void, no n: (() -> Void)? = nil, always: Bool = false) {
        if Hush.on || KeyTap.quiet { return }
        if !always, Self.fresh(good, CACurrentMediaTime(), keep: p.keep) { then(); return }
        end(false); reason = why; yes = then; no = n; say = .looking; blind = false; stuck = false; sheet = false; turn += 1; let mine = turn; show()
        guard let k = FaceDoor.shared.key, onset_can_know_faces(), strangers < 5 else { blind = true; stuck = true; return }
        let d = Tools.shared.energy.door; rule = DoorRule(limit: k.limit, move: true, strict: d.strict == true, most: 2)
        eye.start(k, { [weak self] l in guard let self, self.turn == mine, self.up, !self.sheet, self.say != .opening else { return }; self.act(self.rule.see(l.frame)) }, { [weak self] in if self?.turn == mine { self?.blind = true; self?.help() } })
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { if self.turn == mine, self.up, self.say != .opening { self.help() } }
        // Nobody came. The camera doesn't stay on for it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { if self.turn == mine, self.up, self.say != .opening, !self.sheet { self.end(false) } }
    }
    private func act(_ s: DoorRule.Say) {
        let n: FaceDoor.Say; switch s { case .nobody: n = .nobody; case .looking: n = .looking; case .crowd: n = .crowd; case .closer: n = .closer; case .light: n = .light; case .blink: n = .blink; case .turn(let l): n = .turn(left: l); case .stranger: n = .stranger; if say != .stranger { strangers += 1 }; help(); case .open: pass(); return; case .lock: eye.stop(); say = .stranger; blind = true; help(); return }
        if n != say { withAnimation(.easeOut(duration: 0.2)) { say = n } }
    }
    private func help() { guard !stuck else { return }; withAnimation(Island.calm ? .easeOut(duration: 0.15) : .spring(response: 0.4, dampingFraction: 0.82)) { stuck = true } }
    private func pass() { eye.stop(); strangers = 0; good = CACurrentMediaTime(); Haptic.tap(.levelChange); withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) { say = .opening; blind = false; stuck = false }; let mine = turn; DispatchQueue.main.asyncAfter(deadline: .now() + (Island.calm ? 0.25 : 0.95)) { if self.turn == mine { self.end(true) } } }
    /// Touch ID or the password, in macOS's own window.
    func other() {
        eye.stop(); sheet = true; let mine = turn; LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason.prefix(1).lowercased() + reason.dropFirst()) { ok, _ in DispatchQueue.main.async { guard self.turn == mine else { return }; self.sheet = false; if ok { self.pass() } else { self.blind = true; self.help() } } }
    }
    func cancel() { end(false) }
    /// Another look is needed again, for example after the Mac was locked.
    func forget() { good = -1e9 }
    private func end(_ ok: Bool) {
        guard up else { return }; let y = yes, n = no; yes = nil; no = nil; eye.stop(); turn += 1; withAnimation(Island.calm ? .easeOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.92)) { up = false; stuck = false }
        let w = panel; panel = nil; w?.ignoresMouseEvents = true; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { w?.orderOut(nil); w?.contentView = nil }; if ok { y?() } else { n?() }
    }
    private func show() {
        guard let s = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }; let z = CGSize(width: 420, height: 360)
        if let m = NotchManager.shared.controllers.first(where: { $0.screen == s })?.model { rest = m.notch; hangs = m.hangs; top = m.top; round = m.round; lip = m.lip } else { rest = CGSize(width: 180, height: 26); hangs = true; top = 0; round = 9; lip = 3 }
        let w = NotchPanel(contentRect: NSRect(x: s.frame.midX - z.width / 2, y: s.frame.maxY - z.height, width: z.width, height: z.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.level = .statusBar; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        w.contentView = NotchHost(rootView: FaceAsk()); w.makeKeyAndOrderFront(nil); panel = w; DispatchQueue.main.async { withAnimation(Island.calm ? .easeOut(duration: 0.15) : .spring(response: 0.44, dampingFraction: 0.76)) { self.up = true } }
    }
    /// For pictures only.
    func pose(_ s: FaceDoor.Say, _ why: String, blind b: Bool = false, stuck k: Bool = false, up v: Bool = true) { say = s; reason = why; blind = b; stuck = k; up = v }
}

/// The notch grows into a square, looks for you, and goes back in.
struct FaceAsk: View {
    @ObservedObject var f = FacePass.shared
    @State private var hover = false
    private var words: String {
        switch f.say {
        case .opening: return "It's you"
        case .stranger: return "Not a face Onset knows"
        case .crowd: return "Only one person, please"
        case .closer: return "Come a little closer"
        case .light: return "Your face needs more light"
        case .blink: return "Now blink"
        case .turn(let l): return "Turn your head a little to your \(l ? "left" : "right")"
        case .nobody: return "Look at the camera"
        default: return f.blind ? "The camera can't be used" : "Looking for you"
        }
    }
    private var size: CGSize { let r = f.rest; return !f.up ? r : CGSize(width: max(more ? 306 : 236, r.width + 24), height: (more ? 252 : 204) + (f.hangs ? r.height * 0.4 : 0)) }
    private var more: Bool { (f.stuck || hover) && f.say != .opening }
    var body: some View {
        let z = size, s = IslandShape(round: f.up ? 46 : f.round, flare: f.up ? 10 : f.lip, hangs: f.hangs), cut = Cutout(size: z, shape: s)
        ZStack(alignment: .top) {
            cut.fill(.black).shadow(color: .black.opacity(f.up ? 0.35 : 0), radius: 24, y: 10)
            VStack(spacing: 0) {
                FaceMark(say: f.say, size: 88).padding(.top, 34 + (f.hangs ? f.rest.height * 0.4 : 0))
                Text(words).font(.system(size: 15, weight: .semibold)).contentTransition(.opacity).id(words).transition(.opacity).padding(.top, 16)
                Text(f.reason).font(.system(size: 12)).opacity(0.62).lineLimit(1).truncationMode(.middle).padding(.top, 2).frame(width: 200)
                if more { HStack(spacing: 9) { word("Cancel") { f.cancel() }.keyboardShortcut(.cancelAction); word(FaceDoor.touchReady ? "Touch ID or password" : "Use password") { f.other() } }.padding(.top, 15).transition(.opacity.combined(with: .offset(y: -6))) }
            }.scaleEffect(f.up ? 1 : 0.35, anchor: .top).opacity(f.up ? 1 : 0).blur(radius: f.up || Island.calm ? 0 : 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).mask { cut }
        }.contentShape(cut).onHover { h in withAnimation(.spring(response: 0.4, dampingFraction: 0.84)) { hover = h } }
            .foregroundStyle(.white).environment(\.colorScheme, .dark).padding(.top, f.top).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    private func word(_ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Text(t).font(.system(size: 12.5, weight: .semibold)).padding(.horizontal, 14).frame(height: 32).background(.white.opacity(0.15), in: Capsule()).contentShape(Capsule()) }.buttonStyle(Press()) }
}

/// Apps that open only for you. A locked one is hidden the moment it comes forward, until Onset has seen you.
final class FaceApps {
    static let shared = FaceApps()
    private var watch: [(NotificationCenter, NSObjectProtocol)] = [], open: [String: Double] = [:], asking: String?
    /// These would lock you out of the way to turn it off.
    static let never: Set<String> = ["app.cove.Cove", "com.apple.finder", "com.apple.loginwindow", "com.apple.systempreferences", "com.apple.dock", "com.apple.Terminal", "com.apple.ActivityMonitor"]
    static func locked(_ id: String, _ p: FacePrefs, open: Bool) -> Bool { p.on && p.apps.contains(id) && !never.contains(id) && !open }
    func refresh() {
        let want = !KeyTap.quiet && Tools.shared.face.on && !Tools.shared.face.apps.isEmpty
        if !want { watch.forEach { $0.0.removeObserver($0.1) }; watch = []; open = [:]; return }; guard watch.isEmpty else { return }
        let c = NSWorkspace.shared.notificationCenter, d = DistributedNotificationCenter.default()
        func on(_ c: NotificationCenter, _ n: Notification.Name, _ f: @escaping (NSRunningApplication?) -> Void) { watch.append((c, c.addObserver(forName: n, object: nil, queue: .main) { f($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication) })) }
        on(c, NSWorkspace.didActivateApplicationNotification) { [weak self] a in if let a { self?.came(a) } }
        on(c, NSWorkspace.didTerminateApplicationNotification) { [weak self] a in if let i = a?.bundleIdentifier { self?.open[i] = nil } }
        on(c, NSWorkspace.willSleepNotification) { [weak self] _ in self?.close() }; on(d, .init("com.apple.screenIsLocked")) { [weak self] _ in self?.close() }
        if let a = NSWorkspace.shared.frontmostApplication { came(a) }
    }
    private func close() { open = [:]; FacePass.shared.forget() }
    private func came(_ a: NSRunningApplication) {
        guard let id = a.bundleIdentifier, Self.locked(id, Tools.shared.face, open: open[id] != nil), asking != id else { return }
        FaceDoor.shared.known { k in
            // Without a face to compare there would be no way in.
            guard k != nil else { return }; self.asking = id; a.hide()
            FacePass.shared.check("Open \(a.localizedName ?? "this app")", { self.asking = nil; self.open[id] = CACurrentMediaTime(); a.unhide(); if let u = a.bundleURL { NSWorkspace.shared.openApplication(at: u, configuration: .init()) } }, no: { self.asking = nil; a.hide() }, always: false)
        }
    }
}

// MARK: Settings

struct FacePage: View {
    @ObservedObject var t = Tools.shared
    @ObservedObject var d = FaceDoor.shared
    @StateObject private var study = FaceStudy()
    @State private var sheet: FaceAdd.What?
    @State private var tried = false
    var body: some View {
        Scroll {
            Head(t: "Face Unlock", d: "Your face instead of a password, wherever Onset is in charge")
            VStack(spacing: 14) {
                FaceMark(say: d.key == nil ? .looking : .opening, size: 78, ink: .primary)
                Text(!onset_can_know_faces() ? "Not on this version of macOS" : d.key == nil ? "Add your face" : "Onset knows your face").font(.system(size: 19, weight: .bold))
                Text(d.key == nil ? "Takes about 20 seconds. Onset keeps numbers that describe your face in this Mac's keychain, and never a picture." : "Kept as numbers in this Mac's keychain. No picture was kept, and nothing leaves this Mac.").font(.system(size: 12.5)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 400)
                HStack(spacing: 9) {
                    if d.key == nil { Button("Add your face…") { sheet = .new }.buttonStyle(.borderedProminent).disabled(!onset_can_know_faces()) }
                    else { Button("Try it") { sheet = .trying }; Button("Add another look…") { own("Change your face") { sheet = .more } }.help("For glasses, a beard, or other light"); Button("Add again…") { own("Change your face") { sheet = .new } }; Button("Delete") { own("Delete your face") { d.forget() } } }
                }.controlSize(d.key == nil ? .large : .regular)
            }.padding(.vertical, 26).frame(maxWidth: .infinity).card(20)
                .sheet(isPresented: Binding(get: { sheet != nil }, set: { if !$0 { sheet = nil } })) { FaceAdd(s: study, what: sheet ?? .new) { sheet = nil } }
            if d.key != nil {
                Panel {
                    Toggle(isOn: Binding(get: { t.face.on }, set: { v in if v { t.face.on = true } else { own("Turn off Face Unlock") { t.face.on = false } } })) { label("Ask for your face", "Touch ID and your password work too, in macOS's own window") }
                    if t.face.on {
                        Divider(); ForEach(FaceUse.allCases) { u in Toggle(isOn: Binding(get: { !t.face.off.contains(u.rawValue) }, set: { v in if v { t.face.off.removeAll { $0 == u.rawValue } } else { own("Stop asking for: \(u.title.lowercased())") { t.face.off.append(u.rawValue) } } })) { HStack(spacing: 11) { Image(systemName: u.symbol).foregroundStyle(.secondary).frame(width: 20); label(u.title, u.note) } } }
                        Divider(); HStack { Text("One look counts for"); Spacer(); Picker("One look counts for", selection: $t.face.keep) { Text("One time").tag(0); ForEach([1, 5, 15], id: \.self) { Text("\($0) min").tag($0) } }.labelsHidden().fixedSize() }.font(.system(size: 13))
                    }
                }.toggleStyle(Trailing())
                if t.face.on { Panel {
                    HStack { label("Locked apps", "Hidden until Onset has seen you. They lock again when they quit or the Mac locks"); Spacer(); Button("Add an app…", action: choose).controlSize(.small) }
                    ForEach(t.face.apps, id: \.self) { id in let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id); HStack(spacing: 10) { if let u { Image(nsImage: NSWorkspace.shared.icon(forFile: u.path)).resizable().frame(width: 24, height: 24) }; Text(u.map { FileManager.default.displayName(atPath: $0.path) } ?? id).font(.system(size: 13)); Spacer(); Button("Unlock for good") { own("Stop locking this app") { t.face.apps.removeAll { $0 == id } } }.controlSize(.small) } }
                } }
                Panel { FeatSwitch(f: .diskImages) }
            }
            Panel { FeatSwitch(f: .faceDoor); if t.has(.faceDoor) { Divider(); DoorOptions(alone: false) } }.toggleStyle(Trailing())
            Text("macOS lets no app answer its own password window, flip a switch in System Settings or open its Lock Screen. Those still ask you directly. One camera can be fooled by a good video or mask, so this keeps out people passing by, not someone determined.").font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.onAppear { d.known { _ in } }.onDisappear { study.stop() }
    }
    private func own(_ why: String, _ f: @escaping () -> Void) { FacePass.shared.own(why, f) }
    private func choose() {
        let o = NSOpenPanel(); o.directoryURL = URL(fileURLWithPath: "/Applications"); o.allowedContentTypes = [.application]; o.prompt = "Lock"; guard o.runModal() == .OK, let u = o.url, let id = Bundle(url: u)?.bundleIdentifier else { return }
        if FaceApps.never.contains(id) { Banner.shared.show("That one has to stay open", symbol: "lock.open"); return }; if !t.face.apps.contains(id) { t.face.apps.append(id) }
    }
}
