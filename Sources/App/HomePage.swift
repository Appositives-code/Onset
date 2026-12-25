import AppKit
import SwiftUI

/// The first page: the island on Onset's horizon, how the Mac is doing, and the switches used most.
struct HomePage: View {
    @ObservedObject var nav: Nav
    @ObservedObject var s = Stats.shared
    @ObservedObject var b = Battery.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var t = Tools.shared
    @ObservedObject var power = Power.shared
    @ObservedObject private var book = PermitBook.shared
    @ObservedObject private var net = Online.shared
    static let mac: String = {
        var n = 0; sysctlbyname("hw.model", nil, &n, nil, 0); var c = [CChar](repeating: 0, count: max(1, n)); sysctlbyname("hw.model", &c, &n, nil, 0); let m = String(cString: c)
        let kind = [("MacBookPro", "MacBook Pro"), ("MacBookAir", "MacBook Air"), ("MacBook", "MacBook"), ("Macmini", "Mac mini"), ("MacPro", "Mac Pro"), ("iMac", "iMac")].first { m.hasPrefix($0.0) }?.1
        return (kind ?? "This Mac") + " on macOS " + { let v = ProcessInfo.processInfo.operatingSystemVersion; return "\(v.majorVersion).\(v.minorVersion)" }()
    }()
    var body: some View {
        Scroll {
            IslandStage(tall: 206) { VStack(alignment: .leading, spacing: 2) { Text(Sky.greeting(Double(Calendar.current.component(.hour, from: Date())))).font(.system(size: 26, weight: .bold)); Text(Self.mac).font(.system(size: 13, weight: .medium)).opacity(0.85) } }
            ForEach(news, id: \.0) { title, note, button, go in
                HStack(spacing: 13) { label(title, note); Spacer(); Button(button, action: go) }.padding(14).card()
            }
            HStack(spacing: 0) {
                read(.activity, "Processor", "\(Int((s.cpu * 100).rounded()))%", "\(s.cores.count) threads", s.cpu)
                read(.temperature, "Temperature", s.cpuTemp.map { p.temp($0, digits: 0) } ?? "–", s.fans.first.map { "Fans \(Int($0.rpm)) rpm" } ?? "Processor", s.cpuTemp.map { ($0 - 25) / 80 }, (s.cpuTemp ?? 0) >= 75 ? Theme.heat(s.cpuTemp ?? 0) : nil)
                read(.activity, "Memory", ByteCountFormatter.string(fromByteCount: s.memUsed, countStyle: .memory), "of \(ByteCountFormatter.string(fromByteCount: s.memTotal, countStyle: .memory))", Double(s.memUsed) / Double(max(1, s.memTotal)))
                if b.present { read(.activity, "Battery", "\(b.percent)%", b.charging ? "Charging" : b.plugged ? "Plugged in" : "On battery", Double(b.percent) / 100, b.percent <= 20 && !b.charging ? Theme.flare : nil) }
                else { read(.activity, "Storage", s.diskTotal > 0 ? bytes(s.diskFree) : "–", "free", s.diskTotal > 0 ? 1 - Double(s.diskFree) / Double(s.diskTotal) : nil) }
            }.padding(.horizontal, 4).card()
            HStack(alignment: .top, spacing: 0) {
                flip("Keep awake", "cup.and.saucer.fill", Binding(get: { power.awake }, set: { power.setAwake($0) })); flip("Clipboard", "doc.on.clipboard.fill", $p.clipboardOn)
                flip("Lyrics", "quote.bubble.fill", feat(.lyrics)); flip("Weather", "cloud.sun.fill", feat(.weather)); flip("Mixer", "slider.vertical.3", feat(.mixer))
                flip("AirDrop", "dot.radiowaves.left.and.right", $t.air.edge); flip("Screenshots", "camera.viewfinder", feat(.screenshot)); flip("Commands", "command", feat(.commandBar))
            }.padding(.top, 10)
        }.onAppear { book.watch(true) }.onDisappear { book.watch(false) }
    }
    private func feat(_ f: Feat) -> Binding<Bool> { Binding(get: { t.has(f) }, set: { t.set(f, $0) }) }
    /// A reading: the number first, and a thin line for how much of it is used.
    private func read(_ to: Page, _ n: String, _ v: String, _ note: String, _ k: Double?, _ c: Color? = nil) -> some View {
        Button { nav.page = to } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(n).font(.system(size: 12)).foregroundStyle(.secondary)
                Text(v).font(.system(size: 25, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(c ?? .primary)
                Text(note).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                Meter(value: min(1, max(0, k ?? 0)), tint: c ?? Theme.accentDeep, height: 3).frame(height: 3).padding(.top, 7).opacity(k == nil ? 0 : 1)
            }.padding(.horizontal, 12).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel(n).accessibilityValue("\(v), \(note)").accessibilityAddTraits(.isButton)
    }
    /// A round switch, as in Control Center.
    private func flip(_ n: String, _ s: String, _ on: Binding<Bool>) -> some View {
        let v = on.wrappedValue
        return Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { on.wrappedValue.toggle() } } label: {
            VStack(spacing: 7) {
                Image(systemName: s).font(.system(size: 17, weight: .medium)).foregroundStyle(v ? Color.white : .primary.opacity(0.8)).frame(width: 46, height: 46).background(v ? AnyShapeStyle(Hue.home.fill) : AnyShapeStyle(Color.primary.opacity(0.1)), in: Circle())
                Text(n).font(.system(size: 11.5)).foregroundStyle(v ? .primary : .secondary).lineLimit(1)
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(Press()).accessibilityLabel(n).accessibilityAddTraits(v ? .isSelected : []).accessibilityValue(v ? "On" : "Off")
    }
    /// Only what is worth doing something about.
    private var news: [(String, String, String, () -> Void)] {
        var l: [(String, String, String, () -> Void)] = []
        let missing = Permit.allCases.filter { $0.wanted && $0 != .login && !book.on($0) }
        if let f = net.found { l.append(("Onset \(f.version) is ready", "Your settings are kept", "Update", { nav.tab = .about; nav.page = .settings })) }
        if !missing.isEmpty { l.append((missing.count == 1 ? "One permission is missing" : "\(missing.count) permissions are missing", missing.map(\.title).joined(separator: ", "), "Review", { nav.page = .permissions })) }
        if s.diskTotal > 0, Double(s.diskFree) / Double(s.diskTotal) < 0.08 { l.append(("Storage is nearly full", "\(bytes(s.diskFree)) left", "Clean up", { nav.page = .cleaner })) }
        return l
    }
}

/// The real island, live, above Onset's horizon. Opens where it stands.
struct IslandStage<C: View>: View {
    @ObservedObject var p = Prefs.shared
    @StateObject private var m: NotchModel = { let s = Island.place(NSScreen.main); return NotchModel(notch: s.size, real: false, hangs: s.hangs) }()
    var tall: CGFloat = 150
    @ViewBuilder let words: C
    var body: some View {
        let h = m.open ? max(tall, m.height(Island.page(m.tab)) + 34) : tall
        ZStack(alignment: .top) {
            Sky()
            VStack { Spacer(); HStack(alignment: .bottom) { words; Spacer(); if !m.open { Text("Click the notch").font(.system(size: 11.5, weight: .medium)).opacity(0.75) } } }.padding(18).foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 6, y: 1).opacity(m.open ? 0 : 1)
            NotchView(model: m, close: { withAnimation(Theme.spring) { m.open = false } }).padding(.top, m.hangs ? 0 : 8)
        }.frame(height: h).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1).allowsHitTesting(false) }.contentShape(Rectangle())
            .onTapGesture { withAnimation(Theme.spring) { m.open.toggle() } }.animation(Theme.spring, value: m.tab)
    }
}
