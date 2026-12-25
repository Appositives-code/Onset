import AppKit
import IOKit.ps
import IOKit.pwr_mgt
import MetalKit
import SwiftUI

/// Keeps the Mac awake for a while, until a time, or while something is true.
final class Awake: ObservableObject {
    static let shared = Awake()
    @Published private(set) var until: Date?
    @Published private(set) var byRule = false
    /// When the rules stopped being met.
    private var unmet: Date?
    private var timer: Timer?, jiggled = Date(), lid = false, running = false
    static var onPower: Bool { guard let i = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return false }; return IOPSGetProvidingPowerSourceType(i)?.takeUnretainedValue() as String? == kIOPSACPowerValue }
    static var external: Bool { var n: UInt32 = 0, ids = [CGDirectDisplayID](repeating: 0, count: 16); CGGetOnlineDisplayList(16, &ids, &n); return ids.prefix(Int(n)).contains { CGDisplayIsBuiltin($0) == 0 } }
    func refresh() {
        let rules = Tools.shared.has(.awakeRules), on = rules || until != nil; guard on || running else { return }
        if on, !running { running = true; timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.tick() }; timer?.tolerance = 4 }
        if !on { running = false; timer?.invalidate(); timer = nil; if byRule { byRule = false; Power.shared.setAwake(false) }; setLid(false); return }
        if !rules { if byRule { byRule = false; Power.shared.setAwake(false) }; setLid(false) }
        tick()
    }
    /// Zero minutes means until it is turned off.
    func start(minutes: Int) { until = minutes > 0 ? Date().addingTimeInterval(Double(minutes) * 60) : nil; Power.shared.setAwake(true); refresh() }
    func preview(_ d: Date?) { until = d }
    static func left(_ d: Date, _ now: Date = Date()) -> String { let m = max(1, Int((d.timeIntervalSince(now) / 60).rounded(.up))); return m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) min" }
    func start(untilHour h: Int, minute m: Int) { until = Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: h, minute: m), matchingPolicy: .nextTime); Power.shared.setAwake(true); refresh() }
    func stop() { until = nil; byRule = false; Power.shared.setAwake(false); setLid(false) }
    /// Keep awake was turned off, here or on another page, so its timer goes too.
    func ended() { if until != nil { until = nil; DispatchQueue.main.async { self.refresh() } }; if byRule { byRule = false } }
    private func tick() {
        let e = Tools.shared.energy, p = Power.shared
        if let u = until, u <= Date() { until = nil; p.setAwake(false); Banner.shared.show("Your Mac can sleep again", symbol: "moon.zzz") }
        guard Tools.shared.has(.awakeRules) else { if until == nil { refresh() }; return }
        if e.rules.active {
            let met = e.rules.met(power: Self.onPower, display: Self.external, running: Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))) && !(e.pauseLocked && Activities.shared.locked)
            if met { unmet = nil }; if met, !p.awake { byRule = true; p.setAwake(true) } else if !met, byRule { let since = unmet ?? Date(); unmet = since; if Date().timeIntervalSince(since) >= Double(e.rules.grace) { unmet = nil; byRule = false; if until == nil { p.setAwake(false) } } }
        } else if byRule { byRule = false; p.setAwake(false) }
        // An empty battery in a closed bag is worse than a sleeping Mac.
        setLid(e.lid && p.awake && p.installed && (Self.onPower || !Battery.shared.present || Battery.shared.percent > 15))
        if e.jiggle, p.awake, Date().timeIntervalSince(jiggled) > Double(max(1, e.jiggleMinutes)) * 60 {
            jiggled = Date(); if CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) > 50, let m = CGEvent(source: nil)?.location { for d in [1.0, 0] { CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: m.x + d, y: m.y), mouseButton: .left)?.post(tap: .cghidEventTap) } }
        }
    }
    private func setLid(_ on: Bool) {
        let d = UserDefaults.standard; guard on != lid || (!on && d.bool(forKey: "t.lid")) else { return }; lid = on; d.set(on, forKey: "t.lid")
        DispatchQueue.global().async { _ = Power.ask(on ? "lid 1" : "lid 0") }
    }
    /// Called as the app quits. Waits, so the Mac never stays unable to sleep.
    func end() { if lid { lid = false; UserDefaults.standard.set(false, forKey: "t.lid"); _ = Power.ask("lid 0") } }
}

// MARK: Displays

/// Brightness and sound of every display. Monitors that don't answer are dimmed with a dark layer instead.
final class Displays: ObservableObject {
    static let shared = Displays()
    struct Item: Identifiable, Equatable { let id: CGDirectDisplayID, key: String, name: String; var how: How, brightness: Double, volume: Double?; enum How: Equatable { case apple, cable(top: Int, volumeTop: Int), dim } }
    @Published private(set) var list: [Item] = []
    private let q = DispatchQueue(label: "app.cove.displays"); private var layers: [CGDirectDisplayID: NSPanel] = [:], watch: Any?, sent: [String: DispatchWorkItem] = [:]
    func start() { if watch == nil { watch = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.scan() } }; scan() }
    func stop() { if let w = watch { NotificationCenter.default.removeObserver(w) }; watch = nil; layers.values.forEach { $0.orderOut(nil) }; layers = [:]; list = [] }
    func scan() {
        let s = NSScreen.screens.compactMap { x in (x.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID).map { ($0, x.localizedName) } }, names = Tools.shared.energy.names, old = list
        q.async {
            let l = s.map { d, n -> Item in
                let key = "\(CGDisplayVendorNumber(d))-\(CGDisplayModelNumber(d))-\(CGDisplaySerialNumber(d))", name = names[key] ?? n; var v: Float = 0, a: UInt16 = 0, t: UInt16 = 0
                if onset_display_get(d, &v) { return Item(id: d, key: key, name: name, how: .apple, brightness: Double(v), volume: nil) }
                if onset_monitor_get(d, 0x10, &a, &t), t > 0 { let b = Double(a) / Double(t), top = Int(t); var vol: Double?, vt = 0; if onset_monitor_get(d, 0x62, &a, &t), t > 0 { vol = Double(a) / Double(t); vt = Int(t) }; return Item(id: d, key: key, name: name, how: .cable(top: top, volumeTop: vt), brightness: b, volume: vol) }
                return Item(id: d, key: key, name: name, how: .dim, brightness: old.first { $0.id == d }?.brightness ?? 1, volume: nil)
            }
            DispatchQueue.main.async { guard self.watch != nil else { return }; self.list = l; for (d, p) in self.layers where !l.contains(where: { $0.id == d }) { p.orderOut(nil); self.layers[d] = nil } }
        }
    }
    func set(_ id: CGDirectDisplayID, brightness b: Double) {
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }; let v = min(1, max(0, b)); list[i].brightness = v
        switch list[i].how {
        case .apple: _ = onset_display_set(id, Float(v))
        case .cable(let top, _):
            // The lowest tenth goes darker than the monitor can by itself.
            let below = Tools.shared.energy.dimBelow, k = below ? max(0, (v - 0.1) / 0.9) : v; send("b\(id)") { _ = onset_monitor_set(id, 0x10, UInt16((k * Double(top)).rounded())) }; dim(id, below && v < 0.1 ? (0.1 - v) / 0.1 * 0.7 : 0)
        case .dim: dim(id, (1 - v) * 0.85)
        }
    }
    func set(_ id: CGDirectDisplayID, volume b: Double) {
        guard let i = list.firstIndex(where: { $0.id == id }), case .cable(_, let top) = list[i].how, top > 0 else { return }; let v = min(1, max(0, b)); list[i].volume = v
        send("v\(id)") { _ = onset_monitor_set(id, 0x62, UInt16((v * Double(top)).rounded())); _ = onset_monitor_set(id, 0x8D, v == 0 ? 1 : 2) }
    }
    /// Monitors answer slowly, so only the latest value is sent.
    private func send(_ k: String, _ f: @escaping () -> Void) { sent[k]?.cancel(); let w = DispatchWorkItem(block: f); sent[k] = w; q.asyncAfter(deadline: .now() + 0.06, execute: w) }
    private func dim(_ id: CGDirectDisplayID, _ a: Double) {
        guard a > 0.01, let s = NSScreen.screens.first(where: { $0.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID == id }) else { layers.removeValue(forKey: id)?.orderOut(nil); return }
        let p = layers[id] ?? { let p = NSPanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); p.isOpaque = false; p.ignoresMouseEvents = true; p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow))); p.isReleasedWhenClosed = false; p.hasShadow = false; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]; p.sharingType = .none; return p }()
        layers[id] = p; p.backgroundColor = NSColor.black.withAlphaComponent(min(0.9, a)); p.setFrame(s.frame, display: true); p.orderFrontRegardless()
    }
    /// Brightness keys, for the display the pointer is on. False lets the usual handling go ahead.
    func key(up: Bool, step: Double) -> Bool {
        guard Tools.shared.has(.displays), let s = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }), let id = s.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID, let i = list.first(where: { $0.id == id }), i.how != .apple else { return false }
        let v = min(1, max(0, i.brightness + (up ? step : -step))); set(id, brightness: v); Activities.shared.present(.level(.brightness, v, muted: false), for: 1.5); return true
    }
}
struct DisplayList: View {
    @ObservedObject var d = Displays.shared
    @ObservedObject var t = Tools.shared
    var body: some View {
        VStack(spacing: 12) {
            if d.list.isEmpty { HStack { ProgressView().controlSize(.small); Text("Looking for displays").foregroundStyle(.secondary) }.font(.system(size: 12.5)) }
            ForEach(d.list) { x in
                VStack(alignment: .leading, spacing: 5) {
                    HStack { TextField(x.name, text: Binding(get: { t.energy.names[x.key] ?? x.name }, set: { t.energy.names[x.key] = $0.isEmpty ? nil : $0 })).textFieldStyle(.plain).font(.system(size: 13, weight: .medium)); Spacer(); Text(x.how == .dim ? "Dimmed by Onset" : x.how == .apple ? "Built-in control" : "Monitor control").font(.system(size: 11)).foregroundStyle(.secondary) }
                    HStack { Image(systemName: "sun.min"); Slider(value: Binding(get: { x.brightness }, set: { d.set(x.id, brightness: $0) }), in: 0...1).accessibilityLabel("Brightness"); Image(systemName: "sun.max"); Text("\(Int((x.brightness * 100).rounded()))%").monospacedDigit().frame(width: 40, alignment: .trailing) }.font(.system(size: 11.5)).foregroundStyle(.secondary)
                    if let v = x.volume { HStack { Image(systemName: "speaker"); Slider(value: Binding(get: { v }, set: { d.set(x.id, volume: $0) }), in: 0...1).accessibilityLabel("Volume"); Image(systemName: "speaker.wave.3"); Text("\(Int((v * 100).rounded()))%").monospacedDigit().frame(width: 40, alignment: .trailing) }.font(.system(size: 11.5)).foregroundStyle(.secondary) }
                    ScreenOffRow(id: x.id, name: x.name)
                }
            }
            ScreensOff()
        }
    }
}

/// Uses the headroom an XDR display keeps for HDR pictures to brighten everything.
final class ExtraBright {
    static let shared = ExtraBright()
    private var panels: [NSPanel] = [], watch: Any?
    static var supported: Bool { NSScreen.screens.contains { $0.maximumPotentialExtendedDynamicRangeColorComponentValue > 1.5 } }
    func start() { if watch == nil { watch = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.build() } }; build() }
    func stop() { if let w = watch { NotificationCenter.default.removeObserver(w) }; watch = nil; panels.forEach { $0.orderOut(nil) }; panels = [] }
    private func build() {
        panels.forEach { $0.orderOut(nil) }; panels = []; guard let gpu = MTLCreateSystemDefaultDevice() else { return }
        for s in NSScreen.screens where s.maximumPotentialExtendedDynamicRangeColorComponentValue > 1.5 {
            let p = NSPanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.ignoresMouseEvents = true; p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow))); p.isReleasedWhenClosed = false; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]; p.sharingType = .none
            let v = BoostView(frame: NSRect(origin: .zero, size: s.frame.size), device: gpu); v.boost = min(Double(s.maximumPotentialExtendedDynamicRangeColorComponentValue), max(1, Tools.shared.energy.boost)); p.contentView = v; p.setFrame(s.frame, display: true); p.orderFrontRegardless(); panels.append(p)
        }
    }
}
/// A layer that multiplies what is below it by more than one.
private final class BoostView: MTKView, MTKViewDelegate {
    var boost = 1.0 { didSet { clearColor = MTLClearColor(red: boost, green: boost, blue: boost, alpha: 1); needsDisplay = true } }
    private var queue: MTLCommandQueue?
    override init(frame: CGRect, device: MTLDevice?) {
        super.init(frame: frame, device: device); queue = device?.makeCommandQueue(); colorPixelFormat = .rgba16Float; colorspace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB); delegate = self; preferredFramesPerSecond = 5; wantsLayer = true
        if let l = layer as? CAMetalLayer { l.wantsExtendedDynamicRangeContent = true; l.isOpaque = false; l.compositingFilter = "multiplyBlendMode" }
    }
    required init(coder: NSCoder) { fatalError("not used") }
    func mtkView(_ v: MTKView, drawableSizeWillChange s: CGSize) {}
    func draw(in v: MTKView) { guard let r = currentRenderPassDescriptor, let b = queue?.makeCommandBuffer(), let e = b.makeRenderCommandEncoder(descriptor: r), let d = currentDrawable else { return }; e.endEncoding(); b.present(d); b.commit() }
}

/// Turns Bluetooth off for the night and back on only if Onset turned it off.
final class BluetoothSleep {
    static let shared = BluetoothSleep()
    private var watch: [Any] = []
    func start() {
        guard watch.isEmpty else { return }; let c = NSWorkspace.shared.notificationCenter
        watch = [c.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in if onset_bluetooth_get() { UserDefaults.standard.set(true, forKey: "t.bluetoothOff"); onset_bluetooth_set(false) } }, c.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in Self.back() }]
        Self.back()
    }
    func stop() { watch.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }; watch = []; Self.back() }
    private static func back() { let d = UserDefaults.standard; if d.bool(forKey: "t.bluetoothOff") { d.removeObject(forKey: "t.bluetoothOff"); if Tools.shared.energy.restoreBluetooth { onset_bluetooth_set(true) } } }
}
