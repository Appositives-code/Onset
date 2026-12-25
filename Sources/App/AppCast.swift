import AppKit
import AVFoundation
import AVKit
import CoreAudio
import SwiftUI

/// Carries sound from the audio thread to an ordinary one. One side only writes and the other only reads, so neither ever waits.
final class SoundPipe {
    static let room = 1 << 17 // about 2.7 seconds at 48 kHz
    private let store = UnsafeMutablePointer<Float>.allocate(capacity: SoundPipe.room * 2), ends = UnsafeMutablePointer<Int64>.allocate(capacity: 2)
    init() { store.initialize(repeating: 0, count: Self.room * 2); ends.initialize(repeating: 0, count: 2) }
    deinit { store.deallocate(); ends.deallocate() }
    /// Frames waiting to be read.
    var waiting: Int { Int(onset_load(ends) - onset_load(ends + 1)) }
    /// Called on the audio thread. What doesn't fit is dropped.
    func put(_ m: UnsafePointer<Float>, frames: Int, channels c: Int) {
        let w = onset_load(ends), free = Self.room - Int(w - onset_load(ends + 1)), n = min(frames, free), r = c > 1 ? 1 : 0
        for i in 0..<max(0, n) { let k = (Int(w) + i) & (Self.room - 1); store[2 * k] = m[i * c]; store[2 * k + 1] = m[i * c + r] }
        onset_store(ends, w + Int64(max(0, n)))
    }
    func take(_ out: UnsafeMutablePointer<Float>, _ n: Int) -> Int {
        let r = onset_load(ends + 1), k = min(n, Int(onset_load(ends) - r)); for i in 0..<max(0, k) { let s = (Int(r) + i) & (Self.room - 1); out[2 * i] = store[2 * s]; out[2 * i + 1] = store[2 * s + 1] }
        onset_store(ends + 1, r + Int64(max(0, k))); return max(0, k)
    }
}

/// Turns live sound into the kind of stream Apple's player can send to a speaker. It is served on this Mac only, under an address nobody could guess.
final class CastStream: NSObject, AVAssetWriterDelegate {
    let pipe = SoundPipe(), rate: Double
    private let q = DispatchQueue(label: "app.cove.cast", qos: .userInitiated), lock = NSLock(), secret = PhoneLink.secret()
    private var writer: AVAssetWriter?, input: AVAssetWriterInput?, format: AVAudioFormat?, timer: DispatchSourceTimer?, porter: Porter?
    private var began = 0.0, frames: Int64 = 0
    // Behind the lock.
    private var first = Data(), parts: [(n: Int, data: Data, length: Double)] = [], next = 0
    /// Told once there is enough to play, or that it failed.
    var ready: ((URL?) -> Void)?
    init(rate: Double) { self.rate = rate }

    func start() -> Bool {
        let w = AVAssetWriter(contentType: .mpeg4Movie); w.outputFileTypeProfile = .mpeg4AppleHLS; w.preferredOutputSegmentInterval = CMTime(value: 1, timescale: 1); w.initialSegmentStartTime = .zero; w.delegate = self
        let i = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]); i.expectsMediaDataInRealTime = true
        guard w.canAdd(i), let f = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 2, interleaved: true) else { return false }
        w.add(i); guard w.startWriting() else { return false }; w.startSession(atSourceTime: .zero); writer = w; input = i; format = f; began = CACurrentMediaTime()
        let p = Porter(limit: 0) { [weak self] a, _ in self?.answer(a) ?? .init(code: 404) }; porter = p
        p.open(inside: true) { [weak self] n in guard let self else { return }; if let n { self.address = URL(string: "http://127.0.0.1:\(n)/\(self.secret)/live.m3u8") } else { self.ready?(nil); self.ready = nil } }
        let t = DispatchSource.makeTimerSource(queue: q); t.schedule(deadline: .now() + 0.05, repeating: 0.05, leeway: .milliseconds(5)); t.setEventHandler { [weak self] in self?.pump() }; t.resume(); timer = t; return true
    }
    private var address: URL?
    func stop() { timer?.cancel(); timer = nil; porter?.close(); porter = nil; ready = nil; q.async { [writer, input] in input?.markAsFinished(); writer?.cancelWriting() } }
    /// Moves on at the pace of the clock. When the app says nothing, silence keeps the stream alive.
    private func pump() {
        guard let i = input, let f = format else { return }
        let due = Int64((CACurrentMediaTime() - began - 0.12) * rate) - frames, piece = 1024; var left = Int(due)
        while left >= piece, i.isReadyForMoreMediaData {
            guard let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(piece)), let m = b.floatChannelData?[0] else { return }; b.frameLength = AVAudioFrameCount(piece)
            let got = pipe.take(m, piece); if got < piece { memset(m + got * 2, 0, (piece - got) * 8) }
            // If sound piles up, for example after the Mac was busy, the oldest is skipped so the delay doesn't grow.
            if pipe.waiting > Int(rate) { let spare = UnsafeMutablePointer<Float>.allocate(capacity: 2 * 4800); while pipe.waiting > Int(rate * 0.3) { _ = pipe.take(spare, 4800) }; spare.deallocate() }
            var s: CMSampleBuffer?, t = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: CMTimeScale(rate)), presentationTimeStamp: CMTime(value: frames, timescale: CMTimeScale(rate)), decodeTimeStamp: .invalid)
            CMSampleBufferCreate(allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil, formatDescription: f.formatDescription, sampleCount: piece, sampleTimingEntryCount: 1, sampleTimingArray: &t, sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &s)
            guard let s, CMSampleBufferSetDataBufferFromAudioBufferList(s, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, bufferList: b.audioBufferList) == noErr else { return }
            if !i.append(s) { fail(); return }; frames += Int64(piece); left -= piece
        }
        if writer?.status == .failed { fail() }
    }
    private func fail() { timer?.cancel(); DispatchQueue.main.async { self.ready?(nil); self.ready = nil; self.broke?() } }
    /// Told when a stream that was playing can't go on.
    var broke: (() -> Void)?
    func assetWriter(_ w: AVAssetWriter, didOutputSegmentData d: Data, segmentType t: AVAssetSegmentType, segmentReport r: AVAssetSegmentReport?) {
        lock.lock(); if t == .initialization { first = d } else { parts.append((next, d, r?.trackReports.first?.duration.seconds ?? 1)); next += 1; if parts.count > 12 { parts.removeFirst() } }; let n = parts.count; lock.unlock()
        if n >= 3 { DispatchQueue.main.async { if let a = self.address, let f = self.ready { self.ready = nil; f(a) } } }
    }
    static func list(_ l: [(n: Int, length: Double)]) -> String {
        "#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:\(max(1, Int((l.map(\.length).max() ?? 1).rounded(.up))))\n#EXT-X-MEDIA-SEQUENCE:\(l.first?.n ?? 0)\n#EXT-X-MAP:URI=\"i.mp4\"\n" + l.map { "#EXTINF:\(String(format: "%.5f", locale: Locale(identifier: "en_US_POSIX"), $0.length)),\n\($0.n).m4s\n" }.joined()
    }
    private func answer(_ a: PhoneAsk) -> Porter.Reply {
        guard a.method == "GET", a.path.count == 2, a.path[0] == secret else { return .init(code: 404) }; lock.lock(); defer { lock.unlock() }
        if a.path[1] == "live.m3u8" { return .init(type: "application/vnd.apple.mpegurl", body: Data(Self.list(parts.suffix(6).map { ($0.n, $0.length) }).utf8)) }
        if a.path[1] == "i.mp4" { return .init(type: "audio/mp4", body: first) }
        guard a.path[1].hasSuffix(".m4s"), let n = Int(a.path[1].dropLast(4)), let p = parts.first(where: { $0.n == n }) else { return .init(code: 404) }; return .init(type: "audio/mp4", body: p.data)
    }
    /// For the checks.
    var heard: Data { lock.lock(); defer { lock.unlock() }; return parts.reduce(first) { $0 + $1.data } }
}

/// Catches what some processes play, so it is heard on the speaker and not on this Mac.
private final class CastTap {
    private var tap: AudioObjectID = 0, device: AudioObjectID = 0, proc: AudioDeviceIOProcID?
    let processes: [AudioObjectID]; private(set) var rate = 48000.0
    init?(_ p: [AudioObjectID]) {
        processes = p; guard #available(macOS 14.2, *), !Hush.on, !p.isEmpty else { return nil }
        let d = CATapDescription(stereoMixdownOfProcesses: p); d.isPrivate = true; d.muteBehavior = .mutedWhenTapped; d.name = "Onset AirPlay"
        guard AudioHardwareCreateProcessTap(d, &tap) == noErr, tap != 0 else { return nil }
        var a = Audio.addr(kAudioTapPropertyFormat), f = AudioStreamBasicDescription(), n = UInt32(MemoryLayout<AudioStreamBasicDescription>.size); if AudioObjectGetPropertyData(tap, &a, 0, nil, &n, &f) == noErr, f.mSampleRate > 0 { rate = f.mSampleRate }
        let how: [String: Any] = [kAudioAggregateDeviceNameKey: "Onset AirPlay", kAudioAggregateDeviceUIDKey: "app.onset.cast." + UUID().uuidString, kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceTapAutoStartKey: true, kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: d.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]]]
        guard AudioHardwareCreateAggregateDevice(how as CFDictionary, &device) == noErr, device != 0 else { AudioHardwareDestroyProcessTap(tap); tap = 0; return nil }
    }
    func start(_ pipe: SoundPipe) -> Bool {
        let r = AudioDeviceCreateIOProcIDWithBlock(&proc, device, nil) { _, input, _, _, _ in
            let l = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)); guard let b = l.first, let m = b.mData else { return }; let c = max(1, Int(b.mNumberChannels))
            pipe.put(m.assumingMemoryBound(to: Float.self), frames: Int(b.mDataByteSize) / 4 / c, channels: c)
        }
        return r == noErr && AudioDeviceStart(device, proc) == noErr
    }
    func stop() {
        guard #available(macOS 14.2, *) else { return }; if let p = proc { AudioDeviceStop(device, p); AudioDeviceDestroyIOProcID(device, p) }
        if device != 0 { AudioHardwareDestroyAggregateDevice(device) }; if tap != 0 { AudioHardwareDestroyProcessTap(tap) }; proc = nil; device = 0; tap = 0
    }
    deinit { stop() }
}

/// Plays one app on an AirPlay speaker while everything else stays on the Mac.
final class AppCast: ObservableObject {
    static let shared = AppCast()
    @Published private(set) var app: Mixer.App?
    @Published private(set) var player: AVPlayer?
    @Published private(set) var problem: String?
    @Published var volume = 1.0 { didSet { player?.volume = Float(volume) } }
    private var tap: CastTap?, stream: CastStream?
    static var supported: Bool { if #available(macOS 14.2, *) { return true }; return false }

    func start(_ a: Mixer.App) {
        stop(); problem = nil; app = a; Mixer.shared.refresh()
        guard let t = CastTap(a.processes) else { stop(); problem = "macOS didn't let Onset catch the sound of \(a.name). Turn on Onset under Screen & System Audio Recording."; return }
        let s = CastStream(rate: t.rate); guard s.start(), t.start(s.pipe) else { t.stop(); s.stop(); stop(); problem = "The sound of \(a.name) couldn't be sent on."; return }
        tap = t; stream = s; s.broke = { [weak self] in self?.lost() }
        s.ready = { [weak self] u in guard let self, self.stream === s else { return }; guard let u else { self.lost(); return }; self.player = Self.play(u, volume: Float(self.volume)) }
    }
    static func play(_ u: URL, volume: Float) -> AVPlayer {
        let i = AVPlayerItem(url: u); i.automaticallyPreservesTimeOffsetFromLive = true; i.configuredTimeOffsetFromLive = CMTime(value: 2, timescale: 1)
        // The speaker gets sound from this Mac. Handing it the address instead would lead nowhere, because only this Mac can open it.
        let p = AVPlayer(playerItem: i); p.allowsExternalPlayback = false; p.volume = volume; if Hush.on { p.isMuted = true }; p.play(); return p
    }
    private func lost() { let n = app?.name ?? "The app"; stop(); problem = "\(n) stopped playing on the speaker. Try again." }
    func stop() { player?.pause(); player?.replaceCurrentItem(with: nil); player = nil; tap?.stop(); tap = nil; stream?.stop(); stream = nil; if app != nil { app = nil; Mixer.shared.refresh() } }
    /// Browsers and players start new processes for sound. The new ones are caught too, and the stream goes on.
    func follow(_ l: [Mixer.App]) {
        guard let a = app, let s = stream, let t = tap else { return }; guard let now = l.first(where: { $0.id == a.id }) else { stop(); return }
        guard now.processes != t.processes else { return }; t.stop(); tap = nil
        guard let n = CastTap(now.processes), n.rate == s.rate, n.start(s.pipe) else { lost(); return }; tap = n; app = now
    }
    /// For pictures only.
    func pose(_ a: Mixer.App?, _ p: AVPlayer?) { app = a; player = p }
}

/// Apple's own button and list of speakers. It only moves the player it was given.
struct RouteButton: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVRoutePickerView { let v = AVRoutePickerView(); v.player = player; v.isRoutePickerButtonBordered = false; v.setRoutePickerButtonColor(.controlAccentColor, for: .normal); v.setRoutePickerButtonColor(.controlAccentColor, for: .active); return v }
    func updateNSView(_ v: AVRoutePickerView, context: Context) { if v.player !== player { v.player = player } }
}
/// The app that is on its way to a speaker.
struct CastRow: View {
    @ObservedObject var c = AppCast.shared
    var tight = false
    var body: some View {
        if let a = c.app {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.urlForApplication(withBundleIdentifier: a.id).map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage()).resizable().frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 1) { Text(a.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1); Text(c.player == nil ? "Getting ready…" : "Choose a speaker").font(.system(size: 11.5)).foregroundStyle(.secondary) }
                    Spacer(minLength: 6); if let p = c.player { RouteButton(player: p).frame(width: 26, height: 26).accessibilityLabel("Choose an AirPlay speaker") } else { ProgressView().controlSize(.small) }
                    Button("Stop") { c.stop() }.controlSize(.small)
                }
                HStack(spacing: 8) { Image(systemName: "speaker.fill"); Slider(value: $c.volume, in: 0...1).controlSize(.small).accessibilityLabel("Speaker volume for \(a.name)"); Image(systemName: "speaker.wave.3.fill") }.font(.system(size: 10.5)).foregroundStyle(.secondary)
                if !tight { Text("Until you choose a speaker, it plays here a few seconds late.").font(.system(size: 11.5)).foregroundStyle(.secondary) }
            }.padding(11).background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}
struct CastOptions: View {
    @ObservedObject var c = AppCast.shared
    @ObservedObject var m = Mixer.shared
    var body: some View {
        if !AppCast.supported { Text("This needs macOS 14.2 or later.").font(.system(size: 12)).foregroundStyle(.secondary) }
        else {
            CastRow(); if let p = c.problem { Text(p).font(.system(size: 12)).foregroundStyle(Theme.ember).fixedSize(horizontal: false, vertical: true) }
            let l = m.apps.filter { $0.playing && $0.id != c.app?.id }
            ForEach(l) { a in HStack(spacing: 10) { Image(nsImage: NSWorkspace.shared.urlForApplication(withBundleIdentifier: a.id).map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage()).resizable().frame(width: 22, height: 22); Text(a.name).font(.system(size: 12.5)); Spacer(); Button("Send to a speaker") { c.start(a) }.controlSize(.small) } }
            if l.isEmpty, c.app == nil { Text("Play something first. The apps that make a sound show up here.").font(.system(size: 12)).foregroundStyle(.secondary) }
            Text("The speaker is a few seconds behind, so this suits music and podcasts more than video. The app goes quiet on the Mac meanwhile.").font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
