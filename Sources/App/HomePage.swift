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
                HStack(spacing: 13) { Glyph(symbol: "sparkle", size: 30); label(title, note); Spacer(); Button(button, action: go) }.padding(14).card()
            }
            HStack(spacing: 14) {
                gauge(.activity) { Dial(value: s.cpu, text: "\(Int((s.cpu * 100).rounded()))%", name: "Processor", note: "\(s.cores.count) threads", tint: Hue.mac.ink) }
                gauge(.temperature) { Dial(value: s.cpuTemp.map { ($0 - 25) / 80 }, text: s.cpuTemp.map { p.temp($0, digits: 0) } ?? "–", name: "Temperature", note: s.fans.first.map { "Fans \(Int($0.rpm)) rpm" } ?? "Processor", tint: (s.cpuTemp ?? 0) >= 75 ? Theme.heat(s.cpuTemp ?? 0) : Hue.mac.ink) }
                gauge(.activity) { Dial(value: Double(s.memUsed) / Double(max(1, s.memTotal)), text: "\(Int((Double(s.memUsed) / Double(max(1, s.memTotal)) * 100).rounded()))%", name: "Memory", note: ByteCountFormatter.string(fromByteCount: s.memUsed, countStyle: .memory), tint: Hue.mac.ink) }
                if b.present { gauge(.activity) { Dial(value: Double(b.percent) / 100, text: "\(b.percent)%", name: "Battery", note: b.charging ? "Charging" : b.plugged ? "Plugged in" : "On battery", tint: b.percent <= 20 && !b.charging ? Theme.flare : Hue.mac.ink) } }
                else { gauge(.activity) { Dial(value: s.diskTotal > 0 ? 1 - Double(s.diskFree) / Double(s.diskTotal) : nil, text: s.diskTotal > 0 ? "\(Int(((1 - Double(s.diskFree) / Double(s.diskTotal)) * 100).rounded()))%" : "–", name: "Storage", note: "\(bytes(s.diskFree)) free", tint: Hue.mac.ink) } }
            }
            HStack { Group2("Quick switches"); Spacer(); Button("All features") { nav.page = .features }.buttonStyle(.link).font(.system(size: 12.5)) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                flip("Keep awake", "cup.and.saucer.fill", .mac, Binding(get: { power.awake }, set: { power.setAwake($0) }))
                flip("Clipboard", "doc.on.clipboard.fill", .tools, $p.clipboardOn)
                flip("Lyrics", "quote.bubble.fill", .island, feat(.lyrics)); flip("Weather", "cloud.sun.fill", .island, feat(.weather))
                flip("Mixer", "slider.vertical.3", .island, feat(.mixer)); flip("AirDrop", "dot.radiowaves.left.and.right", .island, $t.air.edge)
                flip("Screenshots", "camera.viewfinder", .tools, feat(.screenshot)); flip("Command bar", "command", .tools, feat(.commandBar))
            }
        }.onAppear { book.watch(true) }.onDisappear { book.watch(false) }
    }
    private func feat(_ f: Feat) -> Binding<Bool> { Binding(get: { t.has(f) }, set: { t.set(f, $0) }) }
    private func gauge<C: View>(_ to: Page, @ViewBuilder _ c: () -> C) -> some View { let v = c(); return Button { nav.page = to } label: { v.padding(.vertical, 16).padding(.horizontal, 6).card() }.buttonStyle(Press()) }
    private func flip(_ n: String, _ s: String, _ h: Hue, _ on: Binding<Bool>) -> some View {
        Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { on.wrappedValue.toggle() } } label: {
            HStack(spacing: 10) {
                Glyph(symbol: s, size: 30, on: on.wrappedValue)
                VStack(alignment: .leading, spacing: 0) { Text(n).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.85); Text(on.wrappedValue ? "On" : "Off").font(.system(size: 11)).foregroundStyle(.secondary) }; Spacer(minLength: 0)
            }.padding(10).card(14).environment(\.hue, h)
        }.buttonStyle(Press()).accessibilityAddTraits(on.wrappedValue ? .isSelected : []).accessibilityValue(on.wrappedValue ? "On" : "Off")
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
            VStack { Spacer(); HStack(alignment: .bottom) { words; Spacer(); if !m.open { Text("Click the island").font(.system(size: 11.5, weight: .medium)).opacity(0.75) } } }.padding(18).foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 6, y: 1).opacity(m.open ? 0 : 1)
            NotchView(model: m, close: { withAnimation(Theme.spring) { m.open = false } }).padding(.top, m.hangs ? 0 : 8)
        }.frame(height: h).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1).allowsHitTesting(false) }.contentShape(Rectangle())
            .onTapGesture { withAnimation(Theme.spring) { m.open.toggle() } }.animation(Theme.spring, value: m.tab)
    }
}
