import AppKit
import SwiftUI

/// A second, tiny copy of Onset that only waits. If Onset goes away without saying so, it puts things back: displays on, brightness up, or the real lock.
/// It holds the other end of a pipe, and a pipe closes by itself however an app ends.
final class Sentry {
    private let child = Process(), pipe = Pipe()
    /// `jobs` are words such as "screen:5", "light:5:0.6" and "lock".
    init?(_ jobs: [String]) {
        guard let me = Bundle.main.executableURL else { return nil }
        child.executableURL = me; child.arguments = ["--sentry"] + jobs; child.standardInput = pipe; child.standardOutput = FileHandle.nullDevice; child.standardError = FileHandle.nullDevice
        _ = fcntl(pipe.fileHandleForWriting.fileDescriptor, F_SETFD, FD_CLOEXEC); signal(SIGPIPE, SIG_IGN)
        guard (try? child.run()) != nil else { return nil }; try? pipe.fileHandleForReading.close()
    }
    var alive: Bool { child.isRunning }
    /// All is well, so it leaves without doing anything.
    func dismiss() { try? pipe.fileHandleForWriting.write(contentsOf: Data("done".utf8)); try? pipe.fileHandleForWriting.close() }

    enum Job: Equatable { case screen(UInt32), light(UInt32, Float), lock }
    static func read(_ s: String) -> Job? {
        let p = s.split(separator: ":").map(String.init)
        switch p.first { case "screen": return p.count == 2 ? UInt32(p[1]).map { .screen($0) } : nil
        case "light": return p.count == 3 ? UInt32(p[1]).flatMap { d in Float(p[2]).map { .light(d, min(1, max(0, $0))) } } : nil
        case "lock": return p.count == 1 ? .lock : nil; default: return nil }
    }
    static func wait(_ jobs: [String]) -> Never {
        for s in [SIGINT, SIGTERM, SIGHUP] { signal(s, SIG_IGN) }
        let said = (try? FileHandle.standardInput.readToEnd()) ?? nil; if said == Data("done".utf8) { exit(0) }
        // Displays come last, and the ones that are unplugged after all others, because macOS can keep it waiting for those.
        func turn(_ j: Job) -> Int { if case .screen(let d) = j { return CGDisplayIsOnline(d) != 0 ? 1 : 2 }; return 0 }
        alarm(40); for j in jobs.compactMap(read).sorted(by: { turn($0) < turn($1) }) { switch j { case .screen(let d): _ = onset_display_apart(d, false); case .light(let d, let v): _ = onset_display_set(d, v); case .lock: onset_lock_screen() } }
        exit(0)
    }
    /// `Onset --display on 5`. macOS makes whoever changes the displays wait until the change is through, and it waits forever for one that is unplugged. So a helper does it, and it has a time limit.
    static func change(_ on: Bool, _ d: UInt32) -> Never { alarm(CGDisplayIsOnline(d) != 0 ? 20 : 4); exit(onset_display_apart(d, !on) ? 0 : 1) }
}

/// The rules for switching one display off, kept apart so they can be checked.
enum ScreenRule {
    struct Seen: Equatable { let id: UInt32, lit: Bool }
    /// Only when another one stays on to look at.
    static func may(_ d: UInt32, _ all: [Seen]) -> Bool { all.contains { $0.id == d && $0.lit } && all.contains { $0.id != d && $0.lit } }
    /// Nothing left to look at, so everything has to come back.
    static func stranded(_ all: [Seen]) -> Bool { !all.contains { $0.lit } }
}

/// Switches single displays off while the others stay on.
final class ScreenSwitch: ObservableObject {
    static let shared = ScreenSwitch()
    struct Off: Identifiable, Equatable { let id: CGDirectDisplayID, name: String, apart: Bool; var light: Float? }
    /// Seconds until a display comes back unless you keep it off.
    static let doubt = 15
    @Published private(set) var off: [Off] = []
    @Published private(set) var asking: Off?
    @Published private(set) var left = 0
    private var black: [CGDirectDisplayID: NSPanel] = [:], sentry: Sentry?, watch: [Any] = [], clock: Timer?, card: NSPanel?

    static func seen(_ off: [Off]) -> [ScreenRule.Seen] {
        var n: UInt32 = 0, l = [CGDirectDisplayID](repeating: 0, count: 16); CGGetActiveDisplayList(16, &l, &n)
        return l.prefix(Int(n)).map { d in .init(id: d, lit: CGDisplayIsAsleep(d) == 0 && !off.contains { $0.id == d }) }
    }
    /// macOS remembers a disconnected display even after it is unplugged, or after Onset has quit. So Onset writes down which ones it still has to bring back.
    private var owed: Set<String> { get { Set(UserDefaults.standard.stringArray(forKey: "screens.owed") ?? []) } set { newValue.isEmpty ? UserDefaults.standard.removeObject(forKey: "screens.owed") : UserDefaults.standard.set(newValue.sorted(), forKey: "screens.owed") } }
    private static func mark(_ d: CGDirectDisplayID) -> String? { CGDisplayCreateUUIDFromDisplayID(d).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } }
    /// One change after another, each in a helper of its own. See `Sentry.change`.
    private let wires = DispatchQueue(label: "app.cove.screens", qos: .userInitiated); private var look: Timer?
    private func apart(_ d: CGDirectDisplayID, _ gone: Bool, _ then: @escaping (Bool) -> Void) {
        wires.async {
            let p = Process(); p.executableURL = Bundle.main.executableURL; p.arguments = ["--display", gone ? "off" : "on", "\(d)"]; p.standardInput = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            let ran = (try? p.run()) != nil; if ran { p.waitUntilExit() }; let ok = ran && p.terminationReason == .exit && p.terminationStatus == 0; DispatchQueue.main.async { then(ok) }
        }
    }
    /// Brings back whatever is still owed: what an earlier run left off, and what was unplugged meanwhile.
    func repay() {
        guard !owed.isEmpty else { look?.invalidate(); look = nil; return }; var n: UInt32 = 0, l = [CGDirectDisplayID](repeating: 0, count: 16); CGGetOnlineDisplayList(16, &l, &n)
        for d in l.prefix(Int(n)) where !off.contains(where: { $0.id == d }) {
            guard let u = Self.mark(d), owed.contains(u) else { continue }; if CGDisplayIsActive(d) != 0 { owed.remove(u) } else { apart(d, false) { [weak self] _ in if CGDisplayIsActive(d) != 0 { self?.owed.remove(u) } } }
        }
        // macOS says nothing when a display comes back that was off, so Onset looks now and then, but only while it owes one.
        if owed.isEmpty { look?.invalidate(); look = nil } else if look == nil { look = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.repay() }; look?.tolerance = 1 }
    }
    func may(_ d: CGDirectDisplayID) -> Bool { ScreenRule.may(d, Self.seen(off)) }
    func turnOff(_ d: CGDirectDisplayID, name: String) {
        guard !Hush.on || ScreenCheck.pretend(d), may(d), !off.contains(where: { $0.id == d }) else { return }
        settle(); var v: Float = 0; let light = onset_display_get(d, &v) ? v : nil, apart = Tools.shared.energy.apart
        // The guard comes first, so there is no moment without one.
        let next = Off(id: d, name: name, apart: apart, light: light); guard post(off + [next]) else { Banner.shared.show("That display was left on", symbol: "display.trianglebadge.exclamationmark"); return }
        off.append(next)
        if apart {
            let u = Self.mark(d); if let u { owed.insert(u) }
            self.apart(d, true) { ok in
                guard !ok else { return }; if let u { self.owed.remove(u) }; guard let i = self.off.firstIndex(where: { $0.id == d }) else { return }
                self.off[i] = Off(id: d, name: name, apart: false, light: light); if self.asking?.id == d { self.asking = self.off[i] }; self.dim(self.off[i])
            }
        } else { dim(next) }
        listen(); asking = next; left = Self.doubt; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.showCard() }
        clock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in guard let self else { return }; self.left -= 1; if self.left <= 0, let a = self.asking { self.turnOn(a.id) } }
    }
    private func dim(_ o: Off) { cover(o.id); if o.light != nil { _ = onset_display_set(o.id, 0) } }
    /// The display under the pointer.
    func turnOffHere() {
        guard let s = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }), let d = s.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID else { return }
        if may(d) { turnOff(d, name: s.localizedName) } else { Banner.shared.show("This is the only display that is on", symbol: "display") }
    }
    func keep() { settle() }
    private func settle() { clock?.invalidate(); clock = nil; asking = nil; card?.orderOut(nil); card = nil }
    func turnOn(_ d: CGDirectDisplayID) {
        guard let o = off.first(where: { $0.id == d }) else { return }; if asking?.id == d { settle() }
        off.removeAll { $0.id == d }; black.removeValue(forKey: d)?.orderOut(nil)
        // The guard leaves only once the display is back. If Onset quits before that, the guard finishes the job.
        let end = { if let v = o.light { _ = onset_display_set(d, max(0.05, v)) }; _ = self.post(self.off); if self.off.isEmpty { self.unlisten() }; if o.apart { self.repay() } }
        if o.apart { self.apart(d, false) { _ in end() } } else { end() }
    }
    func all() { off.map(\.id).forEach(turnOn) }

    /// Replaces the guard with one that knows the new list. The old one leaves only once the new one is there.
    private func post(_ l: [Off]) -> Bool {
        let old = sentry, jobs = l.flatMap { o in [o.apart ? "screen:\(o.id)" : nil, o.light.map { "light:\(o.id):\(max(0.05, $0))" }].compactMap { $0 } }
        // A display that is only covered needs no guard, because the cover goes when Onset does.
        if jobs.isEmpty { sentry = nil; old?.dismiss(); return true }; guard let s = Sentry(jobs) else { return false }
        sentry = s; old?.dismiss(); return true
    }
    private func screen(_ d: CGDirectDisplayID) -> NSScreen? { NSScreen.screens.first { $0.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID == d } }
    /// A black sheet over the whole display. A click on it brings the display back.
    private func cover(_ d: CGDirectDisplayID) {
        guard let s = screen(d) else { return }
        let p = black[d] ?? { let p = NSPanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); p.backgroundColor = .black; p.hasShadow = false; p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow))); p.isReleasedWhenClosed = false; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]; p.contentView = NSHostingView(rootView: Color.black.contentShape(Rectangle()).onTapGesture { ScreenSwitch.shared.turnOn(d) }.accessibilityLabel("This display is off. Click to turn it on")); return p }()
        black[d] = p; p.setFrame(s.frame, display: true); p.orderFrontRegardless()
    }
    private func listen() {
        guard watch.isEmpty else { return }; let w = NSWorkspace.shared.notificationCenter
        watch = [NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.changed() },
                 w.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.all() }]
    }
    private func unlisten() { watch.forEach { NotificationCenter.default.removeObserver($0); NSWorkspace.shared.notificationCenter.removeObserver($0) }; watch = [] }
    private func changed() {
        repay(); if ScreenRule.stranded(Self.seen(off)) { all(); return }
        for o in off where !o.apart { if screen(o.id) == nil { black.removeValue(forKey: o.id)?.orderOut(nil); off.removeAll { $0.id == o.id }; _ = post(off) } else { cover(o.id) } }
        if asking != nil { showCard() }
    }
    private func showCard() {
        guard asking != nil, let s = NSScreen.screens.first(where: { x in (x.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID).map { d in !off.contains { $0.id == d } } ?? false }) else { return }
        let z = NSSize(width: 356, height: 124), p = card ?? { let p = NotchPanel(contentRect: NSRect(origin: .zero, size: z), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.isReleasedWhenClosed = false; p.hidesOnDeactivate = false; p.level = .statusBar; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]; p.contentView = NotchHost(rootView: KeepOffCard()); return p }()
        card = p; p.setFrame(NSRect(x: s.frame.midX - z.width / 2, y: s.frame.midY - z.height / 2, width: z.width, height: z.height), display: true); p.orderFrontRegardless(); Halo.give(p, corner: 24)
    }
    /// For pictures only.
    func pose(_ l: [Off], _ n: Int) { off = l; asking = n > 0 ? l.last : nil; left = n }
}

/// Asks once, on a display that is still on. No answer brings the other one back, so nobody is left in the dark.
struct KeepOffCard: View {
    @ObservedObject var s = ScreenSwitch.shared
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        HStack(spacing: 15) {
            Ring(value: Double(s.left) / Double(ScreenSwitch.doubt), tint: Theme.ember, line: 4) { Text("\(max(0, s.left))").font(.system(size: 16, weight: .semibold)).monospacedDigit() }.frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(s.asking?.name ?? "That display") is off").font(.system(size: 14.5, weight: .semibold)).lineLimit(1)
                Text("It comes back by itself unless you keep it off.").font(.system(size: 12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) { Button("Keep it off") { s.keep() }.buttonStyle(Pill()); Button("Turn it back on") { if let a = s.asking { s.turnOn(a.id) } }.buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.accent).padding(.horizontal, 6) }.padding(.top, 5)
            }
            Spacer(minLength: 0)
        }.padding(.horizontal, 18).frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(.white)
            .background { ZStack { Glass(clear: false, corner: 24); Color.black.opacity(0.5) }.clipShape(shape) }.overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 1).allowsHitTesting(false)).environment(\.colorScheme, .dark)
    }
}
/// The row under each display in the display controls.
struct ScreenOffRow: View {
    let id: CGDirectDisplayID, name: String
    @ObservedObject var s = ScreenSwitch.shared
    var body: some View { if s.may(id) { HStack { Spacer(); Button("Turn this display off") { s.turnOff(id, name: name) }.controlSize(.small) } } }
}
struct ScreensOff: View {
    @ObservedObject var s = ScreenSwitch.shared
    @ObservedObject var t = Tools.shared
    var body: some View {
        ForEach(s.off) { o in HStack(spacing: 10) { Image(systemName: "display").foregroundStyle(.secondary).frame(width: 18); label(o.name, o.apart ? "Disconnected. Its windows moved to another display" : "Black and dimmed. Click it to turn it on"); Spacer(); Button("Turn on") { s.turnOn(o.id) }.controlSize(.small) } }
        Toggle(isOn: $t.energy.apart) { label("Disconnect displays you turn off", "Their windows move to another display. It uses a part of macOS that Apple hasn't published. Without it, a display only goes black") }
    }
}
