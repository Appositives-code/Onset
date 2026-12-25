import AppKit
import SwiftUI

/// Someone near enough for AirDrop.
struct AirPerson: Identifiable, Equatable {
    let id: String, name: String, device: String
    var initials: String { let l = name.split(separator: " ").filter { $0.first?.isLetter == true }; return String([l.first, l.count > 1 ? l.last : nil].compactMap { $0?.first }).uppercased() }
    /// A person has a name and a device. A device by itself gets a picture of what it is.
    var symbol: String? {
        let n = name.lowercased(); for (k, s) in [("iphone", "iphone"), ("ipad", "ipad"), ("macbook", "laptopcomputer"), ("imac", "desktopcomputer"), ("mac", "macbook"), ("vision", "visionpro")] where n.contains(k) { return s }
        return initials.isEmpty ? "person.fill" : nil
    }
    /// Short enough for one line under the circle.
    var short: String { symbol == nil ? name.split(separator: " ").first.map(String.init) ?? name : name }
}

/// The drawer at one side of the screen. Files dragged there bring it out, and each person nearby is a place to let go.
final class AirDesk: ObservableObject {
    static let shared = AirDesk()
    enum Spot: Hashable { case person(String), phone, more, hold }
    enum Trip: Equatable { case asking, moving(Double), done, failed }
    @Published private(set) var out = false
    @Published private(set) var people: [AirPerson] = []
    @Published private(set) var over: Spot?
    /// What was let go on the drawer itself, waiting for someone to be chosen.
    @Published private(set) var held: [URL] = []
    @Published private(set) var trips: [String: Trip] = [:]
    /// How many files are over the drawer right now.
    @Published private(set) var carried = 0
    private var panel: NSPanel?, gone: DispatchWorkItem?, last: (NSPoint, TimeInterval)?, watch: [Any] = []

    var left: Bool { Tools.shared.phone.left }
    var phone: Bool { Tools.shared.has(.phone) && !PhoneLink.shared.devices.isEmpty }
    static let most = 4
    var shown: [AirPerson] { Array(people.prefix(Self.most)) }

    // MARK: Coming out and going away

    /// Close enough to the side, or on the way there fast enough that it is plainly where the hand is going.
    static func near(_ at: NSPoint, _ f: NSRect, left: Bool, reach: Double, speed: CGFloat = 0) -> Bool {
        let d = left ? at.x - f.minX : f.maxX - at.x, v = left ? -speed : speed
        return d < CGFloat(reach) || (v > 900 && d < CGFloat(reach) + min(380, v * 0.16))
    }
    func dragged(_ at: NSPoint) {
        guard Tools.shared.phone.edge, let s = NSScreen.screens.first(where: { $0.frame.contains(at) }) else { return }
        let now = CACurrentMediaTime(), v = last.map { p, t in now - t > 0.004 ? (at.x - p.x) / CGFloat(now - t) : 0 } ?? 0; if last.map({ now - $0.1 > 0.004 }) ?? true { last = (at, now) }
        let f = s.frame, away = left ? at.x - f.minX : f.maxX - at.x
        if !out { if away < f.width * 0.45 { ready(f) }; if Self.near(at, f, left: left, reach: Tools.shared.phone.reach, speed: v) { show(f) } }
        else if held.isEmpty, away > AirLayout.width + 150, v * (left ? 1 : -1) >= 0 { hide() }
    }
    /// The mouse was let go somewhere. The drop has already arrived by then, if there was one.
    func released() { last = nil; if out { if held.isEmpty && trips.isEmpty { hide() } } else { rest() } }
    /// Built and looking around before it is needed, so it comes out at once with people already in it.
    private func ready(_ f: NSRect) {
        gone?.cancel(); gone = nil; let r = NSRect(x: left ? f.minX : f.maxX - AirLayout.room.width, y: f.midY - AirLayout.room.height / 2, width: AirLayout.room.width, height: AirLayout.room.height)
        if let p = panel { if p.frame != r { p.setFrame(r, display: false) }; return }
        let w = NotchPanel(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.level = .statusBar; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]; w.becomesKeyOnlyIfNeeded = true
        w.ignoresMouseEvents = true; w.contentView = AirHost(rootView: AirDrawer()); w.orderFrontRegardless(); w.contentView?.layoutSubtreeIfNeeded(); panel = w; look()
    }
    private func look() {
        guard Prefs.shared.look.airList, onset_air_ready() else { return }
        onset_air_look { [weak self] l in
            let n = l.compactMap { d in d["id"].map { AirPerson(id: $0, name: d["name"] ?? "", device: d["device"] ?? "") } }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            // Whoever is being sent to stays, even when their device goes quiet for a moment.
            guard let self else { return }; let kept = self.people.filter { p in self.trips[p.id] != nil && !n.contains(p) }; withAnimation(AirLayout.spring) { self.people = n + kept }
        }
    }
    func show(_ f: NSRect? = nil) {
        guard let f = f ?? NSScreen.main?.frame else { return }; ready(f); guard !out else { return }
        panel?.ignoresMouseEvents = false; panel?.orderFrontRegardless(); Haptic.tap(.levelChange); withAnimation(AirLayout.spring) { out = true }
        watch = [NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in if self?.busy == false { self?.hide() } } as Any,
                 NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in if e.keyCode == 53, self?.out == true { self?.hide(); return nil }; return e } as Any]
    }
    private var busy: Bool { trips.values.contains { if case .moving = $0 { return true }; return $0 == .asking } }
    func hide() { guard out else { rest(); return }; panel?.ignoresMouseEvents = true; withAnimation(AirLayout.spring) { out = false; over = nil; carried = 0 }; watch.forEach(NSEvent.removeMonitor); watch = []; rest() }
    /// Nothing stays behind once it has been out of use for a moment.
    private func rest() {
        gone?.cancel(); guard panel != nil else { return }
        let w = DispatchWorkItem { [weak self] in guard let self, !self.out else { return }; if self.busy { self.rest(); return }; onset_air_look(nil); self.panel?.orderOut(nil); self.panel?.contentView = nil; self.panel = nil; self.held = []; self.trips = [:]; self.people = [] }
        gone = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: w)
    }

    // MARK: Dropping

    func hover(_ s: Spot?, _ n: Int) { if s != over { if s != nil, s != .hold { Haptic.tap() }; withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) { over = s } }; if n != carried { carried = n } }
    func drop(_ u: [URL], on s: Spot) {
        guard !u.isEmpty else { return }; hover(nil, 0); Haptic.tap(.levelChange)
        if s == .hold { withAnimation(AirLayout.spring) { held = u } } else { choose(s, u) }
    }
    func choose(_ s: Spot, _ files: [URL]? = nil) {
        let u = files ?? held; guard !u.isEmpty else { return }
        switch s {
        case .person(let id): send(u, to: id)
        case .phone: PhoneLink.shared.offer(u); if !PhoneLink.shared.visited { NotchManager.shared.open(.phone) }; hide()
        case .more: apple(u); hide()
        case .hold: break
        }
    }
    /// AirDrop's own window, which is always there.
    private func apple(_ u: [URL]) { NSApp.activate(ignoringOtherApps: true); NSSharingService(named: .sendViaAirDrop)?.perform(withItems: u) }
    private func send(_ u: [URL], to id: String) {
        guard trips[id] == nil || trips[id] == .failed else { return }
        withAnimation(AirLayout.spring) { trips[id] = .asking }
        let ok = onset_air_send(id, u) { [weak self] s, share in
            guard let self else { return }; let t: Trip = s == 0 ? .asking : s == 1 ? .moving(share) : s == 2 ? .done : .failed
            withAnimation(.easeOut(duration: 0.25)) { self.trips[id] = t }
            if t == .done { Haptic.tap(.levelChange); DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { withAnimation(AirLayout.spring) { self.trips[id] = nil }; if !self.busy { self.hide() } } }
            // The files stay, to try again or to use AirDrop's own window.
            if t == .failed { withAnimation(AirLayout.spring) { self.held = u } }
        }
        if !ok { trips[id] = nil; apple(u); hide() }
    }
    /// Sample people for pictures and checks. Nothing is looked for or sent.
    func pose(_ l: [AirPerson], held h: [URL] = [], trips t: [String: Trip] = [:], over o: Spot? = nil, out v: Bool = true) { people = l; held = h; trips = t; over = o; carried = o == nil ? 0 : 1; out = v }
}

/// Where everything is, so the drawing and the dropping always agree.
enum AirLayout {
    static let width: CGFloat = 124, room = CGSize(width: 190, height: 600), row: CGFloat = 88, head: CGFloat = 46, foot: CGFloat = 40, empty: CGFloat = 150, flare: CGFloat = 16
    static var spring: Animation { Island.calm ? .easeOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.88) }
    static func height(_ people: Int, phone: Bool) -> CGFloat { flare * 2 + head + (people == 0 ? empty : CGFloat(people) * row) + (phone ? foot : 0) + foot + 10 }
    /// What is at a height, counted down from the top of the drawer.
    static func spot(_ y: CGFloat, _ people: [AirPerson], phone: Bool) -> AirDesk.Spot {
        var z = y - flare - head; if z < 0 { return .hold }
        if people.isEmpty { if z < empty { return .hold }; z -= empty } else { let i = Int(z / row); if i < people.count { return .person(people[i].id) }; z -= CGFloat(people.count) * row }
        if phone { if z < foot { return .phone }; z -= foot }
        return z < foot + 10 ? .more : .hold
    }
}

/// Takes the files straight from the drag, so nothing has to be waited for when they are let go.
private final class AirHost: NSHostingView<AirDrawer> {
    required init(rootView: AirDrawer) { super.init(rootView: rootView); sizingOptions = []; registerForDraggedTypes([.fileURL]) }
    @MainActor @preconcurrency required dynamic init?(coder: NSCoder) { nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var safeAreaInsets: NSEdgeInsets { NSEdgeInsets() }
    private func files(_ i: NSDraggingInfo) -> [URL] { i.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? [] }
    private func spot(_ i: NSDraggingInfo) -> AirDesk.Spot? {
        let d = AirDesk.shared, p = convert(i.draggingLocation, from: nil), y = isFlipped ? p.y : bounds.height - p.y, h = AirLayout.height(d.shown.count, phone: d.phone), top = (bounds.height - h) / 2, x = d.left ? p.x : bounds.width - p.x
        return d.out && x < AirLayout.width + 14 && y > top && y < top + h ? AirLayout.spot(y - top, d.shown, phone: d.phone) : nil
    }
    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation { draggingUpdated(s) }
    override func draggingUpdated(_ s: NSDraggingInfo) -> NSDragOperation { let t = spot(s); AirDesk.shared.hover(t, t == nil ? 0 : s.numberOfValidItemsForDrop); return t == nil ? [] : .copy }
    override func draggingExited(_ s: NSDraggingInfo?) { AirDesk.shared.hover(nil, 0) }
    override func prepareForDragOperation(_ s: NSDraggingInfo) -> Bool { spot(s) != nil }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool { guard let t = spot(s) else { return false }; AirDesk.shared.drop(files(s), on: t); return true }
}

/// The notch's shape turned on its side: it grows out of the edge of the screen.
struct SideShape: Shape {
    var round: CGFloat = 30, flare = AirLayout.flare, left = false
    func path(in r: CGRect) -> Path {
        let f = min(flare, r.height / 4), b = min(round, r.width - 2, r.height / 2 - f), k: CGFloat = 0.5523; var p = Path(); p.move(to: CGPoint(x: r.maxX, y: r.minY))
        func bend(_ to: CGPoint, _ c: CGPoint) { let a = p.currentPoint ?? to; p.addCurve(to: to, control1: CGPoint(x: a.x + (c.x - a.x) * k, y: a.y + (c.y - a.y) * k), control2: CGPoint(x: to.x + (c.x - to.x) * k, y: to.y + (c.y - to.y) * k)) }
        bend(CGPoint(x: r.maxX - f, y: r.minY + f), CGPoint(x: r.maxX, y: r.minY + f)); p.addLine(to: CGPoint(x: r.minX + b, y: r.minY + f)); bend(CGPoint(x: r.minX, y: r.minY + f + b), CGPoint(x: r.minX, y: r.minY + f))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - f - b)); bend(CGPoint(x: r.minX + b, y: r.maxY - f), CGPoint(x: r.minX, y: r.maxY - f)); p.addLine(to: CGPoint(x: r.maxX - f, y: r.maxY - f)); bend(CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY - f)); p.closeSubpath()
        return left ? p.applying(CGAffineTransform(translationX: r.minX + r.maxX, y: 0).scaledBy(x: -1, y: 1)) : p
    }
}

struct AirDrawer: View {
    @ObservedObject var d = AirDesk.shared
    var body: some View {
        let l = d.shown, h = AirLayout.height(l.count, phone: d.phone), w = AirLayout.width, side: CGFloat = d.left ? -1 : 1
        ZStack(alignment: d.left ? .leading : .trailing) {
            Color.clear
            VStack(spacing: 0) {
                head.frame(height: AirLayout.head)
                if l.isEmpty { Nobody(on: d.out).frame(height: AirLayout.empty).transition(.opacity) }
                else { ForEach(l) { p in Face(p: p, over: d.over == .person(p.id), trip: d.trips[p.id], armed: !d.held.isEmpty).frame(height: AirLayout.row).transition(.scale(scale: 0.6).combined(with: .opacity)) } }
                if d.phone { line("Onset phone", "iphone", .phone) }
                line(l.isEmpty ? "Open AirDrop" : "More", "ellipsis", .more).padding(.bottom, 10)
            }.padding(.vertical, AirLayout.flare).frame(width: w, height: h)
                .background { SideShape(left: d.left).fill(.black).shadow(color: .black.opacity(d.out ? 0.35 : 0), radius: 16, x: -4 * side) }
                .offset(x: d.out ? 0 : side * (w + 30))
        }.frame(width: AirLayout.room.width, height: AirLayout.room.height).foregroundStyle(.white).environment(\.colorScheme, .dark)
    }
    private var head: some View {
        let n = max(d.carried, d.held.count)
        return VStack(spacing: 1) {
            Text(d.held.isEmpty ? "AirDrop" : "Send to").font(.system(size: 13, weight: .semibold))
            Text(n == 0 ? "Drop on someone" : n == 1 ? d.held.first?.lastPathComponent ?? "1 item" : "\(n) items").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55)).lineLimit(1).truncationMode(.middle).contentTransition(.opacity)
        }.padding(.horizontal, 14).padding(.top, 6)
    }
    private func line(_ t: String, _ s: String, _ to: AirDesk.Spot) -> some View {
        let on = d.over == to
        return Button { d.choose(to) } label: { HStack(spacing: 5) { Image(systemName: s).font(.system(size: 11)); Text(t).font(.system(size: 11.5, weight: .medium)) }.foregroundStyle(.white.opacity(on ? 1 : 0.7)).frame(width: 104, height: 28).background(.white.opacity(on ? 0.24 : 0.1), in: Capsule()).scaleEffect(on ? 1.05 : 1).contentShape(Capsule()) }
            .buttonStyle(.plain).frame(height: AirLayout.foot).help(to == .more ? "Opens AirDrop's own window" : "Pass it to your phone's browser")
    }
}
/// One person: a circle to let go on, and a ring that fills while the files are on their way.
private struct Face: View {
    let p: AirPerson, over: Bool, trip: AirDesk.Trip?, armed: Bool
    @State private var hover = false
    var body: some View {
        let on = over || hover && armed
        Button { AirDesk.shared.choose(.person(p.id)) } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.16)], startPoint: .top, endPoint: .bottom))
                    switch trip {
                    case .done: Image(systemName: "checkmark").font(.system(size: 20, weight: .semibold)).transition(.scale(scale: 0.4).combined(with: .opacity))
                    case .failed: Image(systemName: "arrow.clockwise").font(.system(size: 17, weight: .semibold)).transition(.opacity)
                    default: if let s = p.symbol { Image(systemName: s).font(.system(size: 21)) } else { Text(p.initials).font(.system(size: 19, weight: .medium, design: .rounded)) }
                    }
                    ring
                }.frame(width: 52, height: 52).scaleEffect(on ? 1.12 : 1)
                Text(words).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(trip == nil && !on ? 0.8 : 1)).lineLimit(1).truncationMode(.middle).padding(.horizontal, 8).offset(y: on ? 4 : 0)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { h in withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) { hover = h } }.accessibilityLabel("Send to \(p.name)")
    }
    private var words: String { switch trip { case .asking: return "Waiting…"; case .moving: return "Sending…"; case .done: return "Sent"; case .failed: return "Try again"; case nil: return p.short } }
    @ViewBuilder private var ring: some View {
        switch trip {
        case .asking: Pulse().padding(-4)
        case .moving(let v): Circle().stroke(.white.opacity(0.18), lineWidth: 3).padding(-4); Circle().trim(from: 0, to: max(0.02, v)).stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)).padding(-4)
        case .done: Circle().stroke(Theme.accent, lineWidth: 3).padding(-4)
        case .failed: EmptyView()
        case nil: Circle().stroke(.white, lineWidth: 2.5).padding(-4).opacity(over || hover && armed ? 1 : 0)
        }
    }
}
/// While they decide. The graphics chip turns it by itself.
private struct Pulse: View {
    @State private var go = false
    var body: some View { Circle().trim(from: 0, to: 0.28).stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(go ? 360 : 0)).onAppear { if !Island.calm { withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { go = true } } } }
}
/// Nobody yet: rings going out, and what would help.
private struct Nobody: View {
    let on: Bool
    var body: some View {
        VStack(spacing: 12) {
            ZStack { if on, !Island.calm { ForEach(0..<2, id: \.self) { Ripple(late: Double($0) * 0.9) } }; Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 19)) }.frame(width: 62, height: 62)
            Text("Looking for people nearby").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center).padding(.horizontal, 12)
        }.frame(maxWidth: .infinity)
    }
    private struct Ripple: View {
        let late: Double; @State private var go = false
        var body: some View { Circle().stroke(.white.opacity(go ? 0 : 0.45), lineWidth: 1.5).scaleEffect(go ? 1 : 0.4).onAppear { withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false).delay(late)) { go = true } } }
    }
}
