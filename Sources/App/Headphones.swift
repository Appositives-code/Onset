import AppKit
import CoreAudio
import SwiftUI

/// How the notch greets headphones.
enum EarStyle: String, Codable, CaseIterable, Identifiable {
    case mini, card, icon
    var id: String { rawValue }
    var title: String { ["mini": "Small 3D model", "card": "Large 3D card", "icon": "Icon and name"][rawValue]! }
}
/// Notices headphones on a cable. Bluetooth ones are announced by `Bluetooth`.
final class Cords {
    static let shared = Cords()
    private var last: String?, asked = false, heard: Set<AudioObjectID> = []
    private static let socket: UInt32 = 0x6864_706E // 'hdpn'

    func start() {
        last = Self.now()?.name
        listen(Audio.system, kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal); watchSockets()
    }
    private func listen(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) {
        var a = Audio.addr(s, scope); guard AudioObjectHasProperty(o, &a) else { return }
        AudioObjectAddPropertyListenerBlock(o, &a, .main) { [weak self] _, _ in self?.soon() }
    }
    /// On Intel Macs the socket is a setting of the built-in speakers, so that is watched as well.
    private func watchSockets() {
        for d in Audio.devices(input: false) where d.transport == kAudioDeviceTransportTypeBuiltIn && !heard.contains(d.id) { heard.insert(d.id); listen(d.id, kAudioDevicePropertyDataSource, kAudioDevicePropertyScopeOutput) }
    }
    /// Several changes arrive together when something is plugged in.
    private func soon() {
        guard !asked else { return }; asked = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.asked = false; self?.look() }
    }
    private func look() {
        watchSockets(); let n = Self.now(); defer { last = n?.name }
        guard n?.name != last, Prefs.shared.showDevices else { return }
        if let n { Activities.shared.present(.ears(name: n.name, n.kind, EarPower(), connected: true), for: 4) }
    }
    static func now() -> (name: String, kind: EarKind)? {
        for d in Audio.devices(input: false) {
            let plug = d.transport == kAudioDeviceTransportTypeBuiltIn && (Audio.number(d.id, kAudioDevicePropertyDataSource, kAudioDevicePropertyScopeOutput) == socket || d.name.lowercased().contains("headphone"))
            guard plug || d.transport == kAudioDeviceTransportTypeUSB, let k = EarKind.wired(name: d.name, jack: plug) else { continue }
            return (plug ? k.title : d.name, k)
        }
        return nil
    }
}

/// The turning models: one full turn, drawn beforehand by `Sources/Ears`, ninety small pictures on one sheet. Nothing is worked out in 3D here. macOS shows one picture after another, and the sheet leaves memory with the greeting.
struct EarSpin: NSViewRepresentable {
    let kind: EarKind
    static let across = 10, down = 9, turn = 3.0
    static func sheet(_ k: EarKind) -> URL? { Bundle.main.url(forResource: "Ears-" + k.rawValue, withExtension: "png") }
    static func read(_ k: EarKind) -> CGImage? { sheet(k).flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }.flatMap { CGImageSourceCreateImageAtIndex($0, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) } }
    /// Which part of the sheet shows picture `i`. The first one is at the top left, and a layer counts from the bottom.
    static func part(_ i: Int) -> CGRect { let w = 1 / CGFloat(across), h = 1 / CGFloat(down); return CGRect(x: CGFloat(i % across) * w, y: 1 - CGFloat(i / across + 1) * h, width: w, height: h) }
    func makeNSView(context: Context) -> Film { let v = Film(frame: .zero); v.show(kind); return v }
    func updateNSView(_ v: Film, context: Context) { v.show(kind) }
    static func dismantleNSView(_ v: Film, coordinator: ()) { v.show(nil) }
    final class Film: NSView {
        private(set) var kind: EarKind?; private let pic = CALayer()
        override init(frame r: NSRect) { super.init(frame: r); layer = CALayer(); wantsLayer = true; pic.contentsGravity = .resizeAspect; pic.minificationFilter = .trilinear; layer?.addSublayer(pic); setAccessibilityElement(false) }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        override func layout() { super.layout(); CATransaction.begin(); CATransaction.setDisableActions(true); pic.frame = bounds; CATransaction.commit() }
        func show(_ k: EarKind?) {
            guard k != kind else { return }; kind = k; pic.removeAllAnimations(); pic.contents = nil; guard let k else { return }
            DispatchQueue.global(qos: .userInitiated).async { let i = EarSpin.read(k); DispatchQueue.main.async { [weak self] in guard let self, self.kind == k, let i else { return }; self.play(i) } }
        }
        private func play(_ i: CGImage) {
            CATransaction.begin(); CATransaction.setDisableActions(true); pic.contents = i; pic.contentsRect = EarSpin.part(8); CATransaction.commit(); guard !Island.calm else { return }
            let n = EarSpin.across * EarSpin.down, a = CAKeyframeAnimation(keyPath: "contentsRect"); a.values = (0..<n).map { NSValue(rect: EarSpin.part($0)) }; a.keyTimes = (0...n).map { NSNumber(value: Double($0) / Double(n)) }; a.calculationMode = .discrete; a.duration = EarSpin.turn; a.repeatCount = .infinity; a.isRemovedOnCompletion = false; a.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30); pic.add(a, forKey: "turn")
            let g = CASpringAnimation(keyPath: "transform.scale"); g.fromValue = 0.3; g.toValue = 1; g.damping = 14; g.stiffness = 170; g.duration = g.settlingDuration; pic.add(g, forKey: "grow")
        }
    }
}

/// A small ring that fills with the battery.
struct EarRing: View {
    let value: Int, size: CGFloat; var words = true
    private var tint: Color { value <= 20 ? Theme.flare : Theme.accent }
    var body: some View {
        ZStack {
            Circle().stroke(Theme.ink.opacity(0.16), lineWidth: size * 0.11)
            Circle().trim(from: 0, to: CGFloat(value) / 100).stroke(tint, style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round)).rotationEffect(.degrees(-90))
            if words { Text("\(value)").font(.system(size: size * 0.36, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.ink) }
        }.frame(width: size, height: size).accessibilityElement(children: .ignore).accessibilityLabel("\(value) percent")
    }
}
/// The large greeting: the model, the name, and how full each side is.
struct EarCard: View {
    let name: String, kind: EarKind, power: EarPower, on: Bool
    var body: some View {
        HStack(spacing: 11) {
            EarSpin(kind: kind).frame(width: 60, height: 60).opacity(on ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Text(on ? "Connected" : "Disconnected").font(.system(size: 11.5)).foregroundStyle(Theme.dim)
            }
            Spacer(minLength: 2)
            if on { HStack(spacing: 8) { if let l = power.left { part("L", l) }; if let r = power.right { part("R", r) }; if let m = power.main, power.left == nil, power.right == nil { part("", m) }; if let b = power.box { part("Case", b) } } }
        }.frame(height: 68).accessibilityElement(children: .combine)
    }
    private func part(_ t: String, _ v: Int) -> some View { VStack(spacing: 3) { EarRing(value: v, size: 30); if !t.isEmpty { Text(t).font(.system(size: 9.5, weight: .medium)).foregroundStyle(Theme.dim).fixedSize() } }.fixedSize() }
}
