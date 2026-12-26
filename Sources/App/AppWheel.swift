import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Where each app sits on the wheel. It holds no drawing, so every rule can be tested.
struct AppRing: Equatable {
    static let most = 30, cell: CGFloat = 66, half: CGFloat = 42
    /// How many apps each circle holds, from the inside out, and how far from the middle they sit.
    let counts: [Int], radii: [CGFloat]
    init(_ n: Int) {
        let n = min(max(0, n), Self.most), first = n <= 12 ? n : max(6, min(12, Int((Double(n) * 0.4).rounded())))
        counts = n == 0 ? [] : n == first ? [n] : [first, n - first]
        var r: [CGFloat] = []
        for c in counts { r.append(max((r.last.map { $0 + Self.half * 2 - 8 }) ?? 104, CGFloat(c) * Self.cell / (2 * .pi))) }
        radii = r
    }
    var hole: CGFloat { (radii.first ?? 104) - Self.half }
    var edge: CGFloat { (radii.last ?? 104) + Self.half + 6 }
    /// The window leaves room for the shadow.
    var size: CGFloat { edge * 2 + 48 }
    var total: Int { counts.reduce(0, +) }
    /// Which circle an app is on, and its angle clockwise from the top.
    func place(_ i: Int) -> (ring: Int, angle: Double) {
        var k = i, r = 0; while r < counts.count - 1, k >= counts[r] { k -= counts[r]; r += 1 }
        return (r, Double(k) / Double(max(1, counts.isEmpty ? 1 : counts[r])) * 2 * .pi)
    }
    /// Measured from the middle with y pointing up.
    func point(_ i: Int) -> CGPoint { let p = place(i); return CGPoint(x: sin(p.angle) * radii[p.ring], y: cos(p.angle) * radii[p.ring]) }
    /// The app under a point. The middle is empty, and a little past the edge still counts.
    func hit(_ p: CGPoint) -> Int? {
        let d = hypot(p.x, p.y); guard total > 0, d > hole, d < edge + 24 else { return nil }
        let r = radii.count > 1 && d > (radii[0] + radii[1]) / 2 ? 1 : 0, step = 2 * Double.pi / Double(counts[r])
        var a = atan2(Double(p.x), Double(p.y)); if a < 0 { a += 2 * .pi }
        return counts.prefix(r).reduce(0, +) + Int((a + step / 2) / step) % counts[r]
    }
}

extension Launcher {
    /// The apps on the wheel. Until some are chosen it borrows the first ones in the Dock.
    var ringApps: [AppEntry] { let b = byID; return Array((Prefs.shared.launch.ring ?? Self.starter).compactMap { b[$0] }.prefix(AppRing.most)) }
    static let starter: [String] = {
        let l = CFPreferencesCopyAppValue("persistent-apps" as CFString, "com.apple.dock" as CFString) as? [[String: Any]] ?? []
        let d = l.compactMap { ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return d.isEmpty ? ["com.apple.Safari", "com.apple.mail", "com.apple.MobileSMS", "com.apple.Notes", "com.apple.iCal", "com.apple.Music", "com.apple.systempreferences"] : Array(d.prefix(8))
    }()
    func editRing(_ f: (inout [String]) -> Void) { var r = ringApps.map(\.id); f(&r); Prefs.shared.launch.ring = Array(r.prefix(AppRing.most)) }
}

/// The launcher as a wheel around the pointer, holding only the apps you choose.
struct AppWheelView: View {
    @ObservedObject var l = Launcher.shared
    @ObservedObject var prefs = Prefs.shared
    @State private var shown = false
    private let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    var body: some View {
        let apps = l.ringApps, g = AppRing(apps.count), on = l.cursor.flatMap { apps.indices.contains($0) ? $0 : nil }
        ZStack {
            // Any other material you chose for the launcher stays. Glass rounds its own corners a little differently from a circle, so those are made larger and cut to shape.
            Group { if prefs.launch.skin.finish.glass { WheelGlass(size: g.edge * 2, hub: g.hole - 8) } else { SkinFill(skin: prefs.launch.skin).frame(width: g.edge * 2 + 60, height: g.edge * 2 + 60).frame(width: g.edge * 2, height: g.edge * 2).clipShape(Circle()).overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 1)) } }
                .background { Circle().fill(.black.opacity(0.4)).blur(radius: 14).offset(y: 5).mask { Rectangle().overlay { Circle().padding(1).blendMode(.destinationOut) }.compositingGroup().padding(-40) } }
            ForEach(Array(apps.enumerated()), id: \.element.id) { i, a in
                let p = g.point(i), me = on == i
                Image(nsImage: l.icon(a)).resizable().interpolation(.high).frame(width: 50, height: 50)
                    .background { WheelBead(on: me).frame(width: 72, height: 72) }
                    .scaleEffect(me && !still ? 1.16 : 1).opacity(on == nil || me ? 1 : 0.72).offset(x: p.x, y: -p.y)
                    .accessibilityElement().accessibilityLabel(l.title(a.id)).accessibilityAddTraits(.isButton).accessibilityAction { l.open(a) }
            }
            Text(on.map { l.title(apps[$0].id) } ?? "").font(.system(size: 14, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.center).foregroundStyle(.white).shadow(color: .black.opacity(0.4), radius: 2, y: 1).frame(width: g.hole * 2 - 16)
        }
        .frame(width: g.size, height: g.size).contentShape(Circle())
        .contextMenu { Button("Choose Apps…") { l.hide(); MainWindow.shared.show(.launcher) }; if let i = on { Button("Remove \(l.title(apps[i].id))") { l.editRing { $0.removeAll { $0 == apps[i].id } }; l.hide() } } }
        .scaleEffect(shown || still ? 1 : 0.8).opacity(shown || still ? 1 : 0).environment(\.colorScheme, .dark)
        .animation(still ? nil : .spring(response: 0.22, dampingFraction: 0.8), value: l.cursor)
        .onAppear { withAnimation(still ? nil : .spring(response: 0.26, dampingFraction: 0.78)) { shown = true } }
    }
}

/// Chooses the wheel's apps: the chosen ones in order on top, every app below.
struct RingPicker: View {
    @ObservedObject var p = Prefs.shared
    @ObservedObject var l = Launcher.shared
    @State private var find = ""; @State private var moving: String?
    var body: some View {
        let chosen = l.ringApps, ids = Set(chosen.map(\.id)), full = chosen.count >= AppRing.most
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text("Apps on the wheel").font(.headline); Spacer(); Text("\(chosen.count) of \(AppRing.most)").font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary) }
            if chosen.isEmpty { Text("Nothing chosen yet. Click apps below to add them.").font(.system(size: 12.5)).foregroundStyle(.secondary) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(chosen) { a in
                    Image(nsImage: l.icon(a)).resizable().frame(width: 40, height: 40).padding(6).opacity(moving == a.id ? 0.4 : 1)
                        .overlay(alignment: .topTrailing) { Button { l.editRing { $0.removeAll { $0 == a.id } } } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(.white, .gray) }.buttonStyle(.plain).accessibilityLabel("Remove \(l.title(a.id))") }
                        .help(l.title(a.id)).onDrag { moving = a.id; return NSItemProvider(object: a.id as NSString) }
                        .onDrop(of: [.text], delegate: RingDrop(to: a.id, moving: $moving))
                }
            }
            Text("Drag to change the order. It starts at the top and goes clockwise.").font(.system(size: 11.5)).foregroundStyle(.secondary)
            Divider()
            TextField("Search apps", text: $find).textFieldStyle(.roundedBorder)
            ScrollView { LazyVStack(spacing: 0) { ForEach(AppEntry.search(find, l.apps, names: p.launch.names)) { a in
                let has = ids.contains(a.id)
                Button { l.editRing { r in if has { r.removeAll { $0 == a.id } } else { r.append(a.id) } } } label: {
                    HStack(spacing: 9) { Image(nsImage: l.icon(a)).resizable().frame(width: 22, height: 22); Text(l.title(a.id)).font(.system(size: 12.5)); Spacer(); Image(systemName: has ? "checkmark.circle.fill" : "circle").foregroundStyle(has ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.tertiary)) }.padding(.vertical, 4).padding(.trailing, 14).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(full && !has).accessibilityValue(has ? "On the wheel" : "Not on the wheel")
            } } }.frame(height: 230)
        }
    }
}
private struct RingDrop: DropDelegate {
    let to: String; @Binding var moving: String?
    func dropEntered(info: DropInfo) { guard let m = moving, m != to else { return }; withAnimation(.easeOut(duration: 0.15)) { Launcher.shared.editRing { r in if let a = r.firstIndex(of: m), let b = r.firstIndex(of: to) { r.insert(r.remove(at: a), at: b) } } } }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool { moving = nil; return true }
}
