import AppKit
import CoreAudio
import SwiftUI

/// Small readers for Core Audio objects.
enum Audio {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static func addr(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ e: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress { AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: e) }
    static func number(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? { var a = addr(s, scope), v: UInt32 = 0, n = UInt32(4); return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr ? v : nil }
    static func text(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> String? {
        var a = addr(s), v: Unmanaged<CFString>?, n = UInt32(MemoryLayout<Unmanaged<CFString>?>.size); return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr ? v?.takeRetainedValue() as String? : nil
    }
    static func ids(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var a = addr(s, scope), n: UInt32 = 0; guard AudioObjectGetPropertyDataSize(o, &a, 0, nil, &n) == noErr, n >= 4 else { return [] }
        var l = [AudioObjectID](repeating: 0, count: Int(n) / 4); return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &l) == noErr ? Array(l.prefix(Int(n) / 4)) : []
    }
    struct Device: Identifiable, Equatable { let id: AudioObjectID, uid: String, name: String, transport: UInt32
        var symbol: String { Outputs.symbol(transport, name) }
        var portable: Bool { [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE, kAudioDeviceTransportTypeUSB].contains(transport) || name.lowercased().contains("headphone") } }
    static func devices(input: Bool) -> [Device] {
        ids(system, kAudioHardwarePropertyDevices).compactMap { d in
            guard !ids(d, kAudioDevicePropertyStreams, input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput).isEmpty, number(d, kAudioDevicePropertyIsHidden) ?? 0 == 0, let u = text(d, kAudioDevicePropertyDeviceUID), let n = text(d, kAudioObjectPropertyName), !u.hasPrefix("app.onset.") else { return nil }
            return Device(id: d, uid: u, name: n, transport: number(d, kAudioDevicePropertyTransportType) ?? 0)
        }
    }
    static func rate(_ d: AudioObjectID) -> Double { var a = addr(kAudioDevicePropertyNominalSampleRate), v = 0.0, n = UInt32(8); return AudioObjectGetPropertyData(d, &a, 0, nil, &n, &v) == noErr && v > 0 ? v : 48000 }
    static func current(input: Bool) -> AudioObjectID { number(system, input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice) ?? 0 }
    static func use(_ d: AudioObjectID, input: Bool) { var a = addr(input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice), v = d; AudioObjectSetPropertyData(system, &a, 0, nil, 4, &v) }
    static func set(_ d: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ v: UInt32) -> Bool { var a = addr(s, scope), x = v, can: DarwinBoolean = false; return AudioObjectHasProperty(d, &a) && AudioObjectIsPropertySettable(d, &a, &can) == noErr && can.boolValue && AudioObjectSetPropertyData(d, &a, 0, nil, 4, &x) == noErr }
}

/// Changes one app's volume by catching its sound, scaling it and playing it on.
final class Channel {
    /// Shared with the audio thread. Single 32-bit values are written whole, so no lock is needed there.
    private final class Level { var want: Float = 1, now: Float = 1, peak: Float = 0; let tone = Equalizer() }
    private let level = Level()
    private var tap: AudioObjectID = 0, device: AudioObjectID = 0, proc: AudioDeviceIOProcID?
    let processes: [AudioObjectID], output: String
    var gain: Float { get { level.want } set { level.want = newValue } }
    var peak: Float { let p = level.peak; level.peak = 0; return p }
    func shape(_ t: [Double]?) { level.tone.set(t ?? Equalizer.flat, rate: Audio.rate(device)) }
    init?(processes: [AudioObjectID], output: String, gain: Float) {
        self.processes = processes; self.output = output
        guard #available(macOS 14.2, *), !output.isEmpty, !Hush.on else { return nil }
        level.want = gain; level.now = gain
        let d = CATapDescription(stereoMixdownOfProcesses: processes); d.isPrivate = true; d.muteBehavior = .mutedWhenTapped; d.name = "Onset mixer"
        guard AudioHardwareCreateProcessTap(d, &tap) == noErr, tap != 0 else { return nil }
        let how: [String: Any] = [kAudioAggregateDeviceNameKey: "Onset mixer", kAudioAggregateDeviceUIDKey: "app.onset.mixer." + UUID().uuidString, kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceIsStackedKey: false, kAudioAggregateDeviceTapAutoStartKey: true,
                                  kAudioAggregateDeviceMainSubDeviceKey: output, kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: output]], kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: d.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]]]
        guard AudioHardwareCreateAggregateDevice(how as CFDictionary, &device) == noErr, device != 0 else { AudioHardwareDestroyProcessTap(tap); return nil }
        let l = level
        let made = AudioDeviceCreateIOProcIDWithBlock(&proc, device, nil) { _, input, _, out, _ in Channel.render(UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)), UnsafeMutableAudioBufferListPointer(out), l) }
        guard made == noErr, AudioDeviceStart(device, proc) == noErr else { stop(); return nil }
    }
    private static func render(_ i: UnsafeMutableAudioBufferListPointer, _ o: UnsafeMutableAudioBufferListPointer, _ l: Level) {
        for b in o { if let m = b.mData { memset(m, 0, Int(b.mDataByteSize)) } }
        // The tap is the last stream in; the device's own inputs, if any, come first.
        guard let s = i.last, let sm = s.mData?.assumingMemoryBound(to: Float.self) else { return }
        let sc = max(1, Int(s.mNumberChannels)), frames = Int(s.mDataByteSize) / 4 / sc; var g = l.now, peak: Float = 0; let step = (l.want - g) / Float(max(1, frames)); var ch = 0
        for b in o {
            guard let m = b.mData?.assumingMemoryBound(to: Float.self) else { continue }; let c = max(1, Int(b.mNumberChannels)), n = min(frames, Int(b.mDataByteSize) / 4 / c)
            for k in 0..<c where ch + k < 2 { g = l.now; let from = min(ch + k, sc - 1); for f in 0..<n { g += step; let v = soft(l.tone.run(sm[f * sc + from], ch + k) * g); m[f * c + k] = v; peak = max(peak, abs(v)) } }
            ch += c; if ch >= 2 { break }
        }
        l.now = l.want; l.peak = max(l.peak, peak)
    }
    /// Rounds off peaks above full volume instead of letting them crackle.
    static func soft(_ x: Float) -> Float { let a = abs(x); guard a > 0.9 else { return x }; let r = 0.9 + 0.1 * tanhf((a - 0.9) / 0.1); return x < 0 ? -r : r }
    func stop() {
        guard #available(macOS 14.2, *) else { return }
        if let p = proc { AudioDeviceStop(device, p); AudioDeviceDestroyIOProcID(device, p) }; if device != 0 { AudioHardwareDestroyAggregateDevice(device) }; if tap != 0 { AudioHardwareDestroyProcessTap(tap) }; proc = nil; device = 0; tap = 0
    }
    deinit { stop() }
}

final class Mixer: ObservableObject {
    static let shared = Mixer()
    struct App: Identifiable, Equatable { let id: String, name: String, playing: Bool, processes: [AudioObjectID] }
    @Published private(set) var apps: [App] = []
    @Published private(set) var failed: String?
    private var channels: [String: Channel] = [:], timer: Timer?, running = false
    static var supported: Bool { if #available(macOS 14.2, *) { return true }; return false }
    func start() { guard !running else { return }; running = true; refresh(); timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }; timer?.tolerance = 0.5 }
    func stop() { running = false; timer?.invalidate(); timer = nil; channels.values.forEach { $0.stop() }; channels = [:]; apps = [] }
    /// Helper processes belong to the app whose identifier they extend.
    static func owner(_ bundle: String, _ regular: [String: String]) -> String? {
        if regular[bundle] != nil { return bundle }
        return regular.keys.filter { bundle.hasPrefix($0 + ".") }.max { $0.count < $1.count }
    }
    func refresh() {
        guard running, #available(macOS 14.2, *) else { return }
        let regular = Dictionary(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy != .prohibited }.compactMap { a in a.bundleIdentifier.map { ($0, a.localizedName ?? $0) } }) { a, _ in a }
        var found: [String: ([AudioObjectID], Bool)] = [:]
        for o in Audio.ids(Audio.system, kAudioHardwarePropertyProcessObjectList) {
            guard let b = Audio.text(o, kAudioProcessPropertyBundleID), !b.isEmpty, b != Bundle.main.bundleIdentifier else { continue }
            var pid: pid_t = 0; if let n = Audio.number(o, kAudioProcessPropertyPID) { pid = pid_t(bitPattern: n) }
            let k = Self.owner(b, regular) ?? (pid > 0 ? NSRunningApplication(processIdentifier: pid)?.bundleIdentifier : nil); guard let k, regular[k] != nil else { continue }
            let on = Audio.number(o, kAudioProcessPropertyIsRunningOutput) == 1; var f = found[k] ?? ([], false); f.0.append(o); f.1 = f.1 || on; found[k] = f
        }
        let p = Tools.shared.sound
        let l = found.map { App(id: $0.key, name: regular[$0.key] ?? $0.key, playing: $0.value.1, processes: $0.value.0.sorted()) }.filter { !(p.apps[$0.id]?.hidden ?? false) }
            .sorted { a, b in let x = p.apps[a.id]?.pinned ?? false, y = p.apps[b.id]?.pinned ?? false; return x != y ? x : a.name.localizedStandardCompare(b.name) == .orderedAscending }
        if l != apps { apps = l }; AppCast.shared.follow(l)
        let main = Audio.text(Audio.current(input: false), kAudioDevicePropertyDeviceUID) ?? "", there = Set(Audio.devices(input: false).map(\.uid)); var bad: String?
        for a in l {
            let m = p.apps[a.id] ?? .init(), out = there.contains(m.output) ? m.output : main
            if m.plain || !a.playing || !Tools.shared.has(.mixer) || AppCast.shared.app?.id == a.id { if let c = channels.removeValue(forKey: a.id) { c.stop() }; continue }
            if let c = channels[a.id], c.processes == a.processes, c.output == out { c.gain = Float(m.volume); c.shape(m.tone); continue }
            channels.removeValue(forKey: a.id)?.stop()
            if let c = Channel(processes: a.processes, output: out, gain: Float(m.volume)) { c.shape(m.tone); channels[a.id] = c } else { bad = "macOS didn't allow Onset to change app sound. Turn on Onset under Screen & System Audio Recording." }
        }
        for k in channels.keys where found[k] == nil { channels.removeValue(forKey: k)?.stop() }
        if failed != bad { failed = bad }
    }
    func set(_ id: String, _ f: (inout SoundPrefs.Mix) -> Void) { var m = Tools.shared.sound.apps[id] ?? .init(); f(&m); if m.plain && !m.pinned && !m.hidden { Tools.shared.sound.apps[id] = nil } else { Tools.shared.sound.apps[id] = m }; if let c = channels[id], !m.plain { c.gain = Float(m.volume); c.shape(m.tone) } }
}
extension Mixer {
    /// Nothing to show a slider for.
    var quiet: Bool { !Mixer.supported || !apps.contains { $0.playing || !Tools.shared.sound.hideQuiet || Tools.shared.sound.apps[$0.id] != nil } }
}
struct MixerList: View {
    @ObservedObject var m = Mixer.shared
    /// For the island: the name above its slider.
    var tight = false
    @ObservedObject var t = Tools.shared
    @State private var outs: [Audio.Device] = []
    @State private var toned: String?
    @ObservedObject private var cast = AppCast.shared
    var body: some View {
        let l = m.apps.filter { $0.id != cast.app?.id }.filter { $0.playing || !t.sound.hideQuiet || t.sound.apps[$0.id] != nil }
        VStack(spacing: 9) {
            if cast.app != nil { CastRow(tight: tight) }
            if !Mixer.supported { Text("The mixer needs macOS 14.2 or later.").font(.system(size: 12)).foregroundStyle(.secondary) }
            else if l.isEmpty, cast.app == nil { Text("Nothing is playing. Apps appear here when they make a sound.").font(.system(size: 12)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
            if let f = m.failed { Text(f).font(.system(size: 12)).foregroundStyle(Theme.ember) }
            ForEach(l) { a in
                let mix = t.sound.apps[a.id] ?? .init()
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.urlForApplication(withBundleIdentifier: a.id).map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage()).resizable().frame(width: 24, height: 24)
                    if !tight { Text(a.name).font(.system(size: 12.5)).lineLimit(1).frame(width: 100, alignment: .leading) }
                    VStack(alignment: .leading, spacing: 1) { if tight { Text(a.name).font(.system(size: 11.5, weight: .medium)).lineLimit(1) }; Slider(value: Binding(get: { mix.volume }, set: { v in m.set(a.id) { $0.volume = abs(v - 1) < 0.04 ? 1 : v } }), in: 0...2).controlSize(.small).accessibilityLabel("\(a.name) volume").nudged { d in m.set(a.id) { $0.volume = min(2, max(0, mix.volume + d * 2)) } } }
                    Text("\(Int((mix.volume * 100).rounded()))%").font(.system(size: 11.5)).monospacedDigit().foregroundStyle(mix.volume > 1 ? Theme.ember : .secondary).frame(width: 40, alignment: .trailing)
                    Button { withAnimation(.easeOut(duration: 0.16)) { toned = toned == a.id ? nil : a.id } } label: { Image(systemName: "slider.vertical.3").foregroundStyle(mix.toned ? Theme.accent : .secondary) }.buttonStyle(.plain).help("Tone").accessibilityLabel("Tone for \(a.name)")
                    Menu {
                        Button { m.set(a.id) { $0.output = "" } } label: { Label("Same as the Mac", systemImage: mix.output.isEmpty ? "checkmark" : "macbook") }
                        ForEach(outs) { o in Button { m.set(a.id) { $0.output = o.uid } } label: { Label(o.name, systemImage: mix.output == o.uid ? "checkmark" : o.symbol) } }
                        if t.has(.airplay), a.playing { Button { cast.start(a) } label: { Label("AirPlay speaker…", systemImage: "airplayaudio") } }
                        Divider(); Button(mix.pinned ? "Unpin" : "Pin to top") { m.set(a.id) { $0.pinned.toggle() } }; Button("Hide") { m.set(a.id) { $0.hidden = true } }; Button("Reset") { m.set(a.id) { $0.volume = 1; $0.output = ""; $0.tone = nil } }
                    } label: { Image(systemName: mix.output.isEmpty ? "ellipsis.circle" : "airplayaudio") }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Options for \(a.name)")
                }
                if toned == a.id { ToneEditor(tone: Binding(get: { mix.tone ?? Equalizer.flat }, set: { v in m.set(a.id) { $0.tone = v.allSatisfy { $0 == 0 } ? nil : v } })) }
            }
            let gone = t.sound.apps.filter { $0.value.hidden }.map(\.key)
            if !gone.isEmpty { HStack { Text("\(gone.count) hidden").font(.system(size: 11.5)).foregroundStyle(.secondary); Spacer(); Button("Show again") { for k in gone { m.set(k) { $0.hidden = false } } }.controlSize(.small) } }
        }.onAppear { outs = Audio.devices(input: false) }
    }
}

// MARK: Devices and microphones

/// Reacts when speakers, headphones and microphones come and go.
final class SoundDesk {
    static let shared = SoundDesk()
    private var listening = false, before: [Audio.Device] = [], mics: Set<String> = [], main: AudioObjectID = 0
    private lazy var block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.changed() }
    func refresh() {
        let t = Tools.shared, want = t.has(.audioOrder) || t.has(.quietUnplug) || t.has(.micKey) || t.has(.mixer) || t.has(.airplay)
        if want != listening { listening = want; for s in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice] { var a = Audio.addr(s); if want { AudioObjectAddPropertyListenerBlock(Audio.system, &a, .main, block) } else { AudioObjectRemovePropertyListenerBlock(Audio.system, &a, .main, block) } } }
        if want { before = Audio.devices(input: false); mics = Set(Audio.devices(input: true).map(\.uid)); main = Audio.current(input: false); order() }
        t.has(.mixer) || t.has(.airplay) ? Mixer.shared.start() : Mixer.shared.stop(); if t.has(.mixer) { Mixer.shared.refresh() }; MusicBlock.set(t.has(.musicBlock))
    }
    private func changed() {
        let now = Audio.devices(input: false), t = Tools.shared
        if t.has(.quietUnplug), let old = before.first(where: { $0.id == main }), old.portable, !now.contains(where: { $0.uid == old.uid }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { if let v = Volume.shared.level, v > Float(t.sound.unplugLevel) { _ = Volume.shared.set(Float(t.sound.unplugLevel)) } }
        }
        let heard = Set(Audio.devices(input: true).map(\.uid)), arrived = heard != mics || Set(now.map(\.uid)) != Set(before.map(\.uid)); before = now; mics = heard; main = Audio.current(input: false); if arrived { order() }
        if t.has(.micKey), MicMute.shared.on { MicMute.shared.apply(true) }; if t.has(.mixer) { Mixer.shared.refresh() }
    }
    /// The first name on the list that is connected.
    static func best(_ order: [String], _ there: [String]) -> String? { order.first { there.contains($0) } }
    private func order() {
        guard Tools.shared.has(.audioOrder) else { return }
        for input in [false, true] { let l = Audio.devices(input: input), o = input ? Tools.shared.sound.inputs : Tools.shared.sound.outputs; if let u = Self.best(o, l.map(\.uid)), let d = l.first(where: { $0.uid == u }), d.id != Audio.current(input: input) { Audio.use(d.id, input: input) } }
    }
    func nextOutput() {
        let c = Tools.shared.sound.cycle, l = Audio.devices(input: false).filter { c.isEmpty || c.contains($0.uid) }; guard !l.isEmpty else { return }
        let i = l.firstIndex { $0.id == Audio.current(input: false) } ?? -1, d = l[(i + 1) % l.count]; Audio.use(d.id, input: false); Banner.shared.show(d.name, symbol: d.symbol)
    }
}
/// Mutes every microphone, not only the one in use, and says so when one can't be muted.
final class MicMute: ObservableObject {
    static let shared = MicMute()
    @Published private(set) var on = false
    private var levels: [String: Float] = [:]
    func toggle() { on.toggle(); let bad = apply(on); Switches.shared.refresh(); Activities.shared.present(.mic(muted: on), for: 1.8); if on, !bad.isEmpty { Banner.shared.show("\(bad[0]) can't be muted from here", symbol: "exclamationmark.triangle") } }
    @discardableResult func apply(_ mute: Bool) -> [String] {
        var bad: [String] = []; let gain = AudioObjectPropertySelector(0x766D7663)
        for d in Audio.devices(input: true) {
            let ok = Audio.set(d.id, kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput, mute ? 1 : 0)
            var a = Audio.addr(gain, kAudioDevicePropertyScopeInput), v: Float = 0, n = UInt32(4); let has = AudioObjectHasProperty(d.id, &a) && AudioObjectGetPropertyData(d.id, &a, 0, nil, &n, &v) == noErr
            var done = false
            if has { if mute { if v > 0 { levels[d.uid] = v }; if !ok { var z: Float = 0; done = AudioObjectSetPropertyData(d.id, &a, 0, nil, 4, &z) == noErr } } else if v == 0 { var r = levels[d.uid] ?? 0.7; done = AudioObjectSetPropertyData(d.id, &a, 0, nil, 4, &r) == noErr } }
            if mute, !ok, !done { bad.append(d.name) }
        }
        return bad
    }
    func release() { if on { on = false; apply(false) } }
}
