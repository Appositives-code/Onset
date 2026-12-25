import IOBluetooth
import SwiftUI

/// Switches noise cancelling on headphones that let the Mac do it.
/// macOS has no public way, so this uses a Bluetooth property Apple doesn't document. It is off until chosen, checks that the property is there first, and does nothing when it isn't.
final class EarModes: ObservableObject {
    static let shared = EarModes()
    enum Mode: UInt8, CaseIterable, Identifiable {
        case off = 1, quiet, aware, adaptive
        var id: UInt8 { rawValue }
        var title: String { switch self { case .off: return "Off"; case .quiet: return "Noise cancelling"; case .aware: return "Transparency"; case .adaptive: return "Adaptive" } }
        var symbol: String { switch self { case .off: return "ear"; case .quiet: return "person.and.background.dotted"; case .aware: return "waveform.and.person.filled"; case .adaptive: return "sparkles" } }
    }
    @Published private(set) var name: String?
    @Published private(set) var mode: Mode?
    @Published private(set) var choices: [Mode] = []
    private static let get = NSSelectorFromString("listeningMode"), put = NSSelectorFromString("setListeningMode:"), quiet = NSSelectorFromString("isANCSupported"), aware = NSSelectorFromString("isTransparencySupported")
    /// Whether this version of macOS still has what is needed.
    static var possible: Bool { [get, put, quiet, aware].allSatisfy { IOBluetoothDevice.instancesRespond(to: $0) } }
    private var device: IOBluetoothDevice?
    private static func ask(_ d: IOBluetoothDevice, _ s: Selector) -> UInt8 { typealias F = @convention(c) (AnyObject, Selector) -> UInt8; return unsafeBitCast(d.method(for: s), to: F.self)(d, s) }
    func refresh() {
        guard Tools.shared.has(.earModes), Self.possible, !Hush.on, Permit.bluetooth.state == .on else { return clear() }
        guard let d = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).first(where: { $0.isConnected() && Self.ask($0, Self.quiet) != 0 }) else { return clear() }
        let m = Mode(rawValue: Self.ask(d, Self.get)); device = d; name = d.name; mode = m
        choices = [.off, .quiet] + (Self.ask(d, Self.aware) != 0 ? [.aware] : []) + (m == .adaptive || choices.contains(.adaptive) ? [.adaptive] : [])
    }
    private func clear() { device = nil; if name != nil { name = nil; mode = nil; choices = [] } }
    func use(_ m: Mode) {
        guard let d = device, d.isConnected() else { return refresh() }
        typealias F = @convention(c) (AnyObject, Selector, UInt8) -> Void; unsafeBitCast(d.method(for: Self.put), to: F.self)(d, Self.put, m.rawValue)
        withAnimation(Theme.spring) { mode = m }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in self?.refresh(); if let s = self, s.name != nil, s.mode != m { Banner.shared.show("Your headphones didn't switch", symbol: "headphones") } }
    }
    func next() { refresh(); guard let i = choices.firstIndex(where: { $0 == mode }) ?? (choices.isEmpty ? nil : 0) else { Banner.shared.show("No headphones with noise control", symbol: "headphones"); return }; let m = choices[(i + 1) % choices.count]; use(m); Banner.shared.show(m.title, symbol: m.symbol) }
    /// For pictures only.
    func preview(_ n: String?, _ m: Mode?) { name = n; mode = m; choices = n == nil ? [] : [.off, .quiet, .aware] }
}
struct EarModeRow: View {
    @ObservedObject var e = EarModes.shared
    var body: some View {
        if e.name != nil {
            HStack(spacing: 6) { ForEach(e.choices) { m in let on = e.mode == m
                Button { e.use(m) } label: { HStack(spacing: 5) { Image(systemName: m.symbol).font(.system(size: 11.5)); Text(m.title).font(.system(size: 11.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7) }.foregroundStyle(on ? Theme.paper : Theme.ink).padding(.horizontal, 7).frame(maxWidth: .infinity).frame(height: 28).tile(on, corner: 14) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            } }.accessibilityElement(children: .contain).accessibilityLabel("Listening mode for \(e.name ?? "")")
        }
    }
}
