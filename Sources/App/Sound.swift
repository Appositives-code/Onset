import AppKit
import CoreAudio
import SwiftUI

/// The places sound can play, for the picker beside the music controls.
final class Outputs: ObservableObject {
    static let shared = Outputs()
    struct Device: Identifiable, Equatable { let id: AudioObjectID, name: String, symbol: String }
    @Published var list: [Device] = []
    @Published var current: AudioObjectID = 0
    private static func addr(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress { AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain) }
    private static func number(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> UInt32 { var a = addr(s), v: UInt32 = 0, n = UInt32(4); return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr ? v : 0 }
    private static let q = DispatchQueue(label: "onset.outputs", qos: .userInitiated)
    /// Asking every device takes a moment, so it never happens on the main thread.
    func refresh(_ then: (() -> Void)? = nil) {
        Self.q.async { let (c, l) = Self.read(); DispatchQueue.main.async { if self.current != c { self.current = c }; if self.list != l { self.list = l }; then?() } }
    }
    private static func read() -> (AudioObjectID, [Device]) {
        let sys = AudioObjectID(kAudioObjectSystemObject); var a = addr(kAudioHardwarePropertyDevices), n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(sys, &a, 0, nil, &n) == noErr else { return (0, []) }
        var ids = [AudioObjectID](repeating: 0, count: Int(n) / 4); guard AudioObjectGetPropertyData(sys, &a, 0, nil, &n, &ids) == noErr else { return (0, []) }
        return (number(sys, kAudioHardwarePropertyDefaultOutputDevice), ids.compactMap { d in
            var s = addr(kAudioDevicePropertyStreams, kAudioDevicePropertyScopeOutput), z: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(d, &s, 0, nil, &z) == noErr, z > 0, number(d, kAudioDevicePropertyIsHidden) == 0 else { return nil }
            var q = addr(kAudioObjectPropertyName), name: Unmanaged<CFString>?, w = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(d, &q, 0, nil, &w, &name) == noErr, let t = name?.takeRetainedValue() as String?, !t.hasPrefix("Onset levels") else { return nil }
            return Device(id: d, name: t, symbol: symbol(number(d, kAudioDevicePropertyTransportType), t))
        })
    }
    static func symbol(_ transport: UInt32, _ name: String) -> String {
        switch transport {
        case kAudioDeviceTransportTypeAirPlay: return "airplayaudio"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return Bluetooth.symbol(name, 4)
        case kAudioDeviceTransportTypeBuiltIn: return name.lowercased().contains("headphone") ? "headphones" : "laptopcomputer"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return "display"
        default: return "hifispeaker"
        }
    }
    func use(_ d: Device) {
        var a = Self.addr(kAudioHardwarePropertyDefaultOutputDevice), v = d.id
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, 4, &v); refresh()
    }
}
struct OutputMenu: View {
    @ObservedObject var o = Outputs.shared
    var body: some View {
        Menu {
            ForEach(o.list) { d in Button { o.use(d) } label: { Label(d.name, systemImage: d.id == o.current ? "checkmark" : d.symbol) } }
            Divider(); Button("Sound Settings…") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!) }
        } label: { Image(systemName: o.list.first { $0.id == o.current }?.symbol ?? "airplayaudio").font(.system(size: 13)) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().frame(width: 28, height: 28).help("Where sound plays").accessibilityLabel("Sound output").onAppear { o.refresh() }
    }
}

/// Splits sound into five bands with simple filters, cheap enough to run on the audio thread.
struct Bands {
    private var low = [Float](repeating: 0, count: 4)
    private var peak: Float = 0.05
    private let k: [Float]
    private(set) var levels = [Float](repeating: 0, count: 5)
    init(rate: Double = 48000) { k = [120.0, 400, 1400, 4500].map { Float(1 - exp(-2 * Double.pi * $0 / rate)) } }
    mutating func feed(_ p: UnsafePointer<Float>, _ n: Int, stride s: Int) {
        guard n > 0 else { return }
        var e = (Float(0), Float(0), Float(0), Float(0), Float(0)), i = 0
        while i < n {
            let x = p[i * s]; low[0] += k[0] * (x - low[0]); low[1] += k[1] * (x - low[1]); low[2] += k[2] * (x - low[2]); low[3] += k[3] * (x - low[3])
            let a = low[0], b = low[1] - low[0], c = low[2] - low[1], d = low[3] - low[2], f = x - low[3]
            e.0 += a * a; e.1 += b * b; e.2 += c * c; e.3 += d * d; e.4 += f * f; i += 1
        }
        let m = Float(n), r = [e.0, e.1 * 1.4, e.2 * 2, e.3 * 4, e.4 * 6].map { ($0 / m).squareRoot() }
        peak = max(0.02, max(peak * 0.995, r.max() ?? 0))
        for j in 0..<5 { let t = min(1, r[j] / peak); levels[j] += (t - levels[j]) * (t > levels[j] ? 0.6 : 0.2) }
    }
}
/// Listens to what the Mac is playing, only while the live waveform is on screen. The sound is measured and dropped at once.
final class SoundTap {
    static let shared = SoundTap()
    private var tap: AudioObjectID = 0, device: AudioObjectID = 0, proc: AudioDeviceIOProcID?, users = 0
    private let lock = NSLock(); private var bands = Bands()
    var levels: [Float] { lock.lock(); defer { lock.unlock() }; return bands.levels }
    private(set) var running = false
    static var supported: Bool { if #available(macOS 14.2, *) { return true }; return false }
    func want(_ on: Bool) { users = max(0, users + (on ? 1 : -1)); if users > 0, !running { start() } else if users == 0, running { stop() } }
    private func start() {
        guard #available(macOS 14.2, *) else { return }
        let d = CATapDescription(stereoGlobalTapButExcludeProcesses: []); d.isPrivate = true; d.muteBehavior = .unmuted; d.name = "Onset levels"
        guard AudioHardwareCreateProcessTap(d, &tap) == noErr, tap != 0 else { return }
        let how: [String: Any] = [kAudioAggregateDeviceNameKey: "Onset levels", kAudioAggregateDeviceUIDKey: "app.onset.levels." + UUID().uuidString, kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceTapAutoStartKey: true,
                                  kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: d.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]]]
        guard AudioHardwareCreateAggregateDevice(how as CFDictionary, &device) == noErr, device != 0 else { AudioHardwareDestroyProcessTap(tap); tap = 0; return }
        running = true
        let r = AudioDeviceCreateIOProcIDWithBlock(&proc, device, nil) { [weak self] _, input, _, _, _ in
            guard let self else { return }
            let l = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)); guard let b = l.first, let m = b.mData else { return }
            let c = max(1, Int(b.mNumberChannels)), n = Int(b.mDataByteSize) / 4 / c
            if self.lock.try() { self.bands.feed(m.assumingMemoryBound(to: Float.self), n, stride: c); self.lock.unlock() }
        }
        if r != noErr || AudioDeviceStart(device, proc) != noErr { stop() }
    }
    private func stop() {
        guard #available(macOS 14.2, *) else { return }
        if let p = proc { AudioDeviceStop(device, p); AudioDeviceDestroyIOProcID(device, p) }
        if device != 0 { AudioHardwareDestroyAggregateDevice(device) }; if tap != 0 { AudioHardwareDestroyProcessTap(tap) }
        proc = nil; device = 0; tap = 0; running = false; lock.lock(); bands = Bands(); lock.unlock()
    }
}
