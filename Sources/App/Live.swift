import AppKit
import SwiftUI

/// Something that goes on for a while. The notch shows the first one, and a second gets its own drop beside it.
enum Live: String, CaseIterable {
    case asking, convert, timer, stopwatch, phone, download, music, agent, awake
    /// The page that belongs to it.
    var tab: NotchModel.Tab? { switch self { case .convert: return .convert; case .timer, .stopwatch: return .timer; case .phone: return .phone; case .music: return .now; case .agent, .asking: return .agents; case .awake: return .power; case .download: return nil } }
    /// What is going on now, the most pressing first. A locked Mac only ever shows music.
    static var now: [Live] {
        let p = Prefs.shared, locked = Activities.shared.locked, m = Media.shared, music = p.showMedia && m.track != nil && m.playing && (!locked || p.lockScreen)
        guard !locked else { return music ? [.music] : [] }
        var l: [Live] = []; let bots = Agents.shared.bots
        if bots.contains(where: \.needs) { l.append(.asking) }
        if Jobs.shared.active != nil { l.append(.convert) }; if Countdown.shared.active { l.append(.timer) }; if Stopwatch.shared.active { l.append(.stopwatch) }
        if PhoneLink.shared.coming != nil { l.append(.phone) }; if !Downloads.shared.list.isEmpty { l.append(.download) }
        if music { l.append(.music) }; if l.first != .asking, bots.contains(where: \.working) { l.append(.agent) }; if Awake.shared.until != nil { l.append(.awake) }
        return l
    }
}

/// A ring that fills, with something small in the middle.
struct Ring<C: View>: View {
    let value: Double, tint: Color; var line: CGFloat = 2.5
    @ViewBuilder var middle: C
    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.25), lineWidth: line)
            Circle().trim(from: 0, to: max(0.03, min(1, value))).stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round)).rotationEffect(.degrees(-90))
            middle
        }
    }
}

/// The second activity, small enough for a drop beside the notch.
struct LiveDrop: View {
    let live: Live, size: CGFloat
    @ObservedObject var timer = Countdown.shared
    @ObservedObject var jobs = Jobs.shared
    @ObservedObject var down = Downloads.shared
    @ObservedObject var phone = PhoneLink.shared
    @ObservedObject var media = Media.shared
    var body: some View {
        let z = size - 9
        Group {
            switch live {
            case .music: Artwork(size: z + 2).clipShape(Circle())
            case .timer: TimelineView(.periodic(from: .now, by: 1)) { _ in Ring(value: 1 - timer.progress, tint: Theme.ember) { Text(Self.short(timer.left)).font(.system(size: size * 0.32, weight: .bold)).monospacedDigit().foregroundStyle(Theme.ember) } }.frame(width: z, height: z)
            case .stopwatch: Image(systemName: "stopwatch").font(.system(size: size * 0.46, weight: .medium)).foregroundStyle(Theme.ember)
            case .convert: Ring(value: jobs.active?.progress ?? 0, tint: Theme.accent) { icon("arrow.triangle.2.circlepath") }.frame(width: z, height: z)
            case .download: Ring(value: down.list.first?.share ?? 0.1, tint: Theme.accent) { icon("arrow.down") }.frame(width: z, height: z)
            case .phone: Ring(value: phone.coming?.share ?? 0, tint: Theme.accent) { icon("iphone") }.frame(width: z, height: z)
            case .asking: Image(systemName: "hand.raised.fill").font(.system(size: size * 0.42, weight: .medium)).foregroundStyle(Theme.ember)
            case .awake: Image(systemName: "cup.and.saucer.fill").font(.system(size: size * 0.36, weight: .medium)).foregroundStyle(Theme.accent)
            case .agent: Image(systemName: "brain").font(.system(size: size * 0.42, weight: .medium)).foregroundStyle(Theme.accent)
            }
        }.frame(width: size, height: size).accessibilityElement(children: .ignore).accessibilityLabel(words).accessibilityAddTraits(.isButton)
    }
    private func icon(_ s: String) -> some View { Image(systemName: s).font(.system(size: size * 0.29, weight: .bold)).foregroundStyle(Theme.accent) }
    private var words: String { switch live { case .music: return "Playing \(media.track?.title ?? "")"; case .timer: return "Timer running"; case .stopwatch: return "Stopwatch running"; case .convert: return "Converting"; case .download: return "Downloading"; case .phone: return "Receiving from your phone"; case .agent: return "An AI agent is working"; case .asking: return "An AI agent needs you"; case .awake: return "Keeping this Mac awake" } }
    /// Minutes until the last one, then seconds.
    static func short(_ s: Double) -> String { s > 60 ? "\(Int((s / 60).rounded(.up)))" : "\(Int(s.rounded(.up)))" }
}

/// A circle tied to the notch by a neck that thins out and lets go, the way a drop of water does.
struct Droplet: Shape {
    /// Space between the notch and the circle. Below zero the circle is still inside.
    var gap: CGFloat, size: CGFloat
    /// Room to the left of the notch's edge, where the neck starts.
    static let lead: CGFloat = 16, away: CGFloat = 6, breaks: CGFloat = 5
    var animatableData: CGFloat { get { gap } set { gap = newValue } }
    func path(in r: CGRect) -> Path {
        let half = size / 2, edge = r.minX + Self.lead, c = CGPoint(x: edge + gap + half, y: r.midY)
        let ball = Path(ellipseIn: CGRect(x: c.x - half, y: c.y - half, width: size, height: size)), hold = min(1, max(0, 1 - gap / Self.breaks))
        guard hold > 0.02, gap > -size else { return ball }
        let root = half * (0.45 + 0.5 * hold), waist = half * 0.9 * hold, a = Double.pi * (0.16 + 0.2 * Double(hold)), x = c.x - half * CGFloat(cos(a)), y = half * CGFloat(sin(a)), mid = (edge + x) / 2
        var neck = Path()
        neck.move(to: CGPoint(x: edge - 4, y: c.y - root)); neck.addLine(to: CGPoint(x: edge, y: c.y - root)); neck.addQuadCurve(to: CGPoint(x: x, y: c.y - y), control: CGPoint(x: mid, y: c.y - waist))
        neck.addLine(to: CGPoint(x: x, y: c.y + y)); neck.addQuadCurve(to: CGPoint(x: edge, y: c.y + root), control: CGPoint(x: mid, y: c.y + waist)); neck.addLine(to: CGPoint(x: edge - 4, y: c.y + root)); neck.closeSubpath()
        return ball.union(neck)
    }
}
/// Pushes the drop out of the notch and pulls it back in.
struct Budding: ViewModifier, Animatable {
    var gap: CGFloat; let size: CGFloat, skin: Skin
    var animatableData: CGFloat { get { gap } set { gap = newValue } }
    func body(content: Content) -> some View {
        let out = min(1, max(0, (gap + size) / size)), drop = Droplet(gap: gap, size: size)
        return content.frame(width: size, height: size).scaleEffect(0.5 + 0.5 * out).opacity(Double(out * out)).offset(x: gap)
            .background(alignment: .leading) {
                SkinFill(skin: skin).frame(width: size + Droplet.lead + 20, height: size).clipShape(drop).overlay { if let r = skin.rim { drop.stroke(r, lineWidth: 1) } }.offset(x: -Droplet.lead).opacity(Double(min(1, out * 2)))
            }
    }
}

/// Where the front app's menus end and the menu bar's icons begin, so the notch can keep out of their way.
final class MenuRoom: ObservableObject {
    static let shared = MenuRoom()
    /// Free space beside the notch, on the tighter side. Nil when it isn't being measured.
    @Published private(set) var free: CGFloat?
    private var watch: Any?, timer: Timer?
    private let q = DispatchQueue(label: "app.cove.menus", qos: .utility)
    func refresh() {
        let want = Prefs.shared.makeRoom
        guard want != (watch != nil) else { return }
        if want {
            watch = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in self?.look(after: 0.25) }
            timer = Timer.scheduledTimer(withTimeInterval: 12, repeats: true) { [weak self] _ in self?.look(after: 0) }; timer?.tolerance = 3; look(after: 0.1)
        } else { if let w = watch { NSWorkspace.shared.notificationCenter.removeObserver(w) }; watch = nil; timer?.invalidate(); timer = nil; free = nil }
    }
    private func look(after s: Double) {
        guard let c = NotchManager.shared.controllers.first, let app = NSWorkspace.shared.frontmostApplication else { return }
        let f = c.screen.frame, half = c.model.notch.width / 2, pid = app.processIdentifier
        q.asyncAfter(deadline: .now() + s) { [weak self] in
            let r = Self.room((Self.menus(pid) + Self.icons()).filter { $0.upperBound > f.minX && $0.lowerBound < f.maxX }, mid: f.midX, half: half)
            DispatchQueue.main.async { if let self, self.watch != nil, self.free != r { withAnimation(Theme.spring) { self.free = r } } }
        }
    }
    /// The smaller gap of the two sides, because the notch grows evenly.
    static func room(_ taken: [ClosedRange<CGFloat>], mid: CGFloat, half: CGFloat) -> CGFloat {
        let left = taken.filter { $0.lowerBound < mid }.map { mid - half - $0.upperBound }.min() ?? 9999, right = taken.filter { $0.lowerBound >= mid }.map { $0.lowerBound - mid - half }.min() ?? 9999
        return max(0, min(left, right))
    }
    /// Needs Accessibility access. Without it only the icons are known.
    private static func menus(_ pid: pid_t) -> [ClosedRange<CGFloat>] {
        guard AXIsProcessTrusted() else { return [] }
        let a = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(a, 0.4)
        var bar: CFTypeRef?, kids: CFTypeRef?
        guard AXUIElementCopyAttributeValue(a, kAXMenuBarAttribute as CFString, &bar) == .success, let b = bar, CFGetTypeID(b) == AXUIElementGetTypeID(), AXUIElementCopyAttributeValue(b as! AXUIElement, kAXChildrenAttribute as CFString, &kids) == .success else { return [] }
        return (kids as? [AXUIElement] ?? []).compactMap { k in
            var p: CFTypeRef?, s: CFTypeRef?, at = CGPoint.zero, z = CGSize.zero
            guard AXUIElementCopyAttributeValue(k, kAXPositionAttribute as CFString, &p) == .success, AXUIElementCopyAttributeValue(k, kAXSizeAttribute as CFString, &s) == .success, let p, let s,
                  AXValueGetValue(p as! AXValue, .cgPoint, &at), AXValueGetValue(s as! AXValue, .cgSize, &z), z.width > 0 else { return nil }
            return at.x...(at.x + z.width)
        }
    }
    private static func icons() -> [ClosedRange<CGFloat>] {
        (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).compactMap { w in
            guard w[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.statusWindow)), let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b), r.width > 0, r.minY < 4, r.height < 60 else { return nil }
            return r.minX...r.maxX
        }
    }
}
