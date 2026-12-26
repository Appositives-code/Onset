import AppKit
import SwiftUI

/// The first page: the time behind the mountain, how the Mac is doing, and the switches used most.
struct HomePage: View {
    @ObservedObject var nav: Nav
    @ObservedObject var s = Stats.shared
    @ObservedObject var b = Battery.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var t = Tools.shared
    @ObservedObject var power = Power.shared
    @ObservedObject private var book = PermitBook.shared
    @ObservedObject private var net = Online.shared
    /// Which tiles are shown: the ones used most, what is on, or one group.
    enum Shelf: Hashable { case best, on, group(Feat.Group) }
    @State private var shelf = Shelf.best
    static let floor = Color(white: 0.125)
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = w * Vista.tall, start = min(h * 0.695, g.size.height * 0.65), side = max(28, (w - 1080) / 2)
            ScrollView(showsIndicators: false) {
                ZStack(alignment: .top) {
                    PeakClock(w: w, floor: Self.floor)
                    VStack(alignment: .leading, spacing: 16) {
                        Color.clear.frame(height: start - 16).allowsHitTesting(false)
                        bar.frame(maxWidth: .infinity)
                        chips(side).padding(.top, 10)
                        ForEach(news, id: \.0) { title, note, button, go in HStack(spacing: 13) { label(title, note); Spacer(); Button(button, action: go) }.padding(16).card().padding(.horizontal, side) }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 220), spacing: 14)], spacing: 14) { tiles }.padding(.horizontal, side)
                    }.padding(.bottom, 30)
                }
            }.background(Self.floor)
        }.foregroundStyle(.white).environment(\.colorScheme, .dark).onAppear { book.watch(true) }.onDisappear { book.watch(false) }
    }
    /// One capsule of glass: how the Mac is doing, between two things to press.
    private var bar: some View {
        HStack(spacing: 24) {
            pill("Keep Awake", "cup.and.saucer.fill", power.awake) { power.setAwake(!power.awake) }.accessibilityAddTraits(power.awake ? .isSelected : [])
            read(.activity, "Processor", "\(Int((s.cpu * 100).rounded()))%", s.cpu)
            read(.temperature, "Heat", s.cpuTemp.map { p.temp($0, digits: 0) } ?? "–", s.cpuTemp.map { ($0 - 25) / 80 } ?? 0)
            read(.activity, "Memory", "\(Int((Double(s.memUsed) / Double(max(1, s.memTotal)) * 100).rounded()))%", Double(s.memUsed) / Double(max(1, s.memTotal)))
            if b.present { read(.activity, "Battery", "\(b.percent)%", Double(b.percent) / 100) } else { let k = s.diskTotal > 0 ? 1 - Double(s.diskFree) / Double(s.diskTotal) : 0; read(.activity, "Storage", "\(Int((k * 100).rounded()))%", k) }
            pill("Assistant", "sparkles", true) { if t.mind.ready { Assistant.shared.show() } else { nav.page = .assistant } }
        }.padding(9).background { GlassSheet(corner: 31, pool: 0.3) }
    }
    private func pill(_ n: String, _ s: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { HStack(spacing: 8) { Image(systemName: s).font(.system(size: 13, weight: .semibold)); Text(n) }.font(.system(size: 13.5, weight: .semibold)).lineLimit(1).fixedSize().foregroundStyle(on ? .black : .white).padding(.horizontal, 18).frame(height: 44).background(.white.opacity(on ? 0.97 : 0.17), in: Capsule()).contentShape(Capsule()) }.buttonStyle(Press())
    }
    /// A small name over a white bar.
    private func read(_ to: Page, _ n: String, _ v: String, _ k: Double) -> some View {
        Button { nav.page = to } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 5) { Text(n); Text(v).monospacedDigit().opacity(0.6) }.font(.system(size: 11.5, weight: .semibold)).lineLimit(1).fixedSize()
                GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(.white.opacity(0.24)); Rectangle().fill(.white).frame(width: g.size.width * min(1, max(0, k))) }.clipShape(Capsule()) }.frame(height: 8)
            }.frame(width: 98).contentShape(Rectangle())
        }.buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel(n).accessibilityValue(v).accessibilityAddTraits(.isButton)
    }
    private func chips(_ side: CGFloat) -> some View {
        let missing = Permit.allCases.filter { $0.wanted && $0 != .login && !book.on($0) }.count
        return ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 10) {
            PageChip(title: "Favorites", symbol: "heart.fill", badge: "8", on: shelf == .best) { pick(.best) }
            PageChip(title: "Switched on", symbol: nil, badge: "\(t.on.count)", on: shelf == .on) { pick(.on) }
            if missing > 0 { PageChip(title: "Permissions", symbol: "hand.raised.fill", badge: "\(missing)", on: false) { nav.page = .permissions } }
            ForEach(Feat.Group.allCases) { x in PageChip(title: x.rawValue, symbol: nil, badge: "\(Feat.allCases.filter { $0.group == x }.count)", on: shelf == .group(x)) { pick(.group(x)) } }
        }.padding(.horizontal, side) }
    }
    private func pick(_ x: Shelf) { withAnimation(Island.calm ? nil : .easeOut(duration: 0.18)) { shelf = x } }
    @ViewBuilder private var tiles: some View {
        switch shelf {
        case .best:
            flip("Clipboard", "doc.on.clipboard.fill", $p.clipboardOn); flip("AirDrop", "dot.radiowaves.left.and.right", $t.air.edge)
            flip("Lyrics", "quote.bubble.fill", feat(.lyrics)); flip("Weather", "cloud.sun.fill", feat(.weather)); flip("Mixer", "slider.vertical.3", feat(.mixer))
            flip("Screenshots", "camera.viewfinder", feat(.screenshot)); flip("Commands", "command", feat(.commandBar)); flip("Snow", "snowflake", Binding(get: { t.fall.kind == .snow }, set: { t.fall.kind = $0 ? .snow : .none }))
        case .on: ForEach(Feat.allCases.filter { t.has($0) }) { f in flip(f.title, f.symbol, feat(f)) }
        case .group(let x): ForEach(Feat.allCases.filter { $0.group == x }) { f in flip(f.title, f.symbol, feat(f)) }
        }
    }
    private func feat(_ f: Feat) -> Binding<Bool> { Binding(get: { t.has(f) }, set: { t.set(f, $0) }) }
    private func flip(_ n: String, _ s: String, _ on: Binding<Bool>) -> some View { GlassTile(symbol: s, title: n, note: on.wrappedValue ? "On" : "Off", on: on.wrappedValue) { on.wrappedValue.toggle() } }
    /// Only what is worth doing something about.
    private var news: [(String, String, String, () -> Void)] {
        var l: [(String, String, String, () -> Void)] = []
        if let f = net.found { l.append(("Onset \(f.version) is ready", "Your settings are kept", "Update", { nav.tab = .about; nav.page = .settings })) }
        if s.diskTotal > 0, Double(s.diskFree) / Double(s.diskTotal) < 0.08 { l.append(("Storage is nearly full", "\(bytes(s.diskFree)) left", "Clean up", { nav.page = .cleaner })) }
        return l
    }
}

/// The real island, live, above the mountain. Opens where it stands.
struct IslandStage<C: View>: View {
    @ObservedObject var p = Prefs.shared
    @StateObject private var m: NotchModel = { let s = Island.place(NSScreen.main); return NotchModel(notch: s.size, real: false, hangs: s.hangs) }()
    var tall: CGFloat = 150
    @ViewBuilder let words: C
    var body: some View {
        let h = m.open ? max(tall, m.height(Island.page(m.tab)) + 34) : tall
        ZStack(alignment: .top) {
            PeakPhoto()
            VStack { Spacer(); HStack(alignment: .bottom) { words; Spacer(); if !m.open { Text("Click the notch").font(.system(size: 11.5, weight: .medium)).opacity(0.75) } } }.padding(18).foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 6, y: 1).opacity(m.open ? 0 : 1)
            NotchView(model: m, close: { withAnimation(Theme.spring) { m.open = false } }).padding(.top, m.hangs ? 0 : 8)
        }.frame(height: h).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous)).overlay { Rim(corner: 28) }.contentShape(Rectangle())
            .onTapGesture { withAnimation(Theme.spring) { m.open.toggle() } }.animation(Theme.spring, value: m.tab)
    }
}
