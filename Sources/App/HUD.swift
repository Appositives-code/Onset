import AppKit
import CoreAudio
import SwiftUI

final class Volume {
    static let shared = Volume()
    private var device: AudioObjectID = 0
    private var listening: AudioObjectID = 0
    private var last: (Float, Bool) = (-1, false)
    private static func addr(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static let vmvc = AudioObjectPropertySelector(0x766D7663) // 'vmvc', the slider macOS itself uses
    private lazy var onChange: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.changed() }

    func start() {
        var a = Self.addr(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, .main) { [weak self] _, _ in self?.attach() }
        attach()
    }
    private func attach() {
        var a = Self.addr(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        var d: AudioObjectID = 0, n = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &d)
        guard d != listening else { return }
        for sel in [Self.vmvc, kAudioDevicePropertyMute] {
            var p = Self.addr(sel)
            if listening != 0 { AudioObjectRemovePropertyListenerBlock(listening, &p, .main, onChange) }
            if d != 0 { AudioObjectAddPropertyListenerBlock(d, &p, .main, onChange) }
        }
        device = d; listening = d
        last = (level ?? -1, muted)
    }
    var level: Float? {
        var a = Self.addr(Self.vmvc), v: Float = 0, n = UInt32(4)
        guard AudioObjectHasProperty(device, &a), AudioObjectGetPropertyData(device, &a, 0, nil, &n, &v) == noErr else { return nil }
        return v
    }
    var muted: Bool {
        var a = Self.addr(kAudioDevicePropertyMute), v: UInt32 = 0, n = UInt32(4)
        guard AudioObjectHasProperty(device, &a), AudioObjectGetPropertyData(device, &a, 0, nil, &n, &v) == noErr else { return false }
        return v != 0
    }
    func set(_ v: Float) -> Bool {
        var a = Self.addr(Self.vmvc), x = min(1, max(0, v)), can: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &a, &can) == noErr, can.boolValue else { return false }
        return AudioObjectSetPropertyData(device, &a, 0, nil, 4, &x) == noErr
    }
    func setMuted(_ m: Bool) -> Bool {
        var a = Self.addr(kAudioDevicePropertyMute), x: UInt32 = m ? 1 : 0, can: DarwinBoolean = false
        guard AudioObjectHasProperty(device, &a), AudioObjectIsPropertySettable(device, &a, &can) == noErr, can.boolValue else { return false }
        return AudioObjectSetPropertyData(device, &a, 0, nil, 4, &x) == noErr
    }
    private func changed() {
        guard let v = level else { return }
        let m = muted
        if abs(v - last.0) > 0.002 || m != last.1 { last = (v, m); show() }
    }
    func show() {
        guard let v = level else { return }
        Activities.shared.present(.level(.volume, Double(v), muted: muted || v == 0), for: 1.5)
    }
}

/// Catches the volume, brightness and keyboard-light keys so Onset's indicator replaces the system one.
final class KeyTap: ObservableObject {
    static let shared = KeyTap()
    @Published private(set) var active = false
    private var tap: CFMachPort?, source: CFRunLoopSource?

    static var trusted: Bool { AXIsProcessTrusted() }
    /// The checks turn permission prompts off.
    static var quiet = false
    static func ask() { guard !quiet else { return }; _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }

    func refresh() {
        let want = Prefs.shared.replaceHUD && Self.trusted
        if want && tap == nil { install() } else if !want && tap != nil { remove() }
    }
    private func install() {
        let cb: CGEventTapCallBack = { _, type, event, _ in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let t = KeyTap.shared.tap { CGEvent.tapEnable(tap: t, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            return KeyTap.shared.handle(event) ? nil : Unmanaged.passUnretained(event)
        }
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: CGEventMask(1 << 14), callback: cb, userInfo: nil) else { return }
        tap = t; source = CFMachPortCreateRunLoopSource(nil, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true); active = true
    }
    private func remove() {
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false); CFMachPortInvalidate(t) }
        if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        tap = nil; source = nil; active = false
    }
    private func handle(_ e: CGEvent) -> Bool {
        guard let n = NSEvent(cgEvent: e), n.type == .systemDefined, n.subtype.rawValue == 8 else { return false }
        let code = (n.data1 & 0xFFFF0000) >> 16, down = ((n.data1 & 0xFF00) >> 8) == 0xA
        let f = n.modifierFlags
        let fine = f.contains(.shift) && f.contains(.option)
        if f.contains(.option) && !fine { return false } // Option alone opens System Settings
        return Self.act(code, down: down, step: fine ? 1 / 64 : 1 / 16)
    }
    /// Returns true when Onset dealt with the key, so macOS should not.
    static func act(_ code: Int, down: Bool, step: Float) -> Bool {
        switch code {
        case 0, 1: // volume up, down
            guard let v = Volume.shared.level else { return false }
            guard down else { return true }
            if code == 0 && Volume.shared.muted { _ = Volume.shared.setMuted(false) }
            guard Volume.shared.set(v + (code == 0 ? step : -step)) else { return false }
            if code == 0 ? v >= 0.999 : v <= 0.001 { Activities.shared.bump += 1 }
            Volume.shared.show(); return true
        case 7:
            guard down else { return true }
            guard Volume.shared.setMuted(!Volume.shared.muted) else { return false }
            Volume.shared.show(); return true
        case 2, 3: // brightness up, down
            if down, Displays.shared.key(up: code == 2, step: Double(step)) { return true }
            guard let d = builtInDisplay else { return false }
            var v: Float = 0
            guard onset_display_get(d, &v) else { return false }
            guard down else { return true }
            let x = min(1, max(0, v + (code == 2 ? step : -step)))
            guard onset_display_set(d, x) else { return false }
            if x == v { Activities.shared.bump += 1 }
            Activities.shared.present(.level(.brightness, Double(x), muted: false), for: 1.5); return true
        case 21, 22: // keyboard light up, down
            var v: Float = 0
            guard onset_kbd_get(&v) else { return false }
            guard down else { return true }
            let x = min(1, max(0, v + (code == 21 ? step : -step)))
            guard onset_kbd_set(x) else { return false }
            Activities.shared.present(.level(.keyboard, Double(x), muted: false), for: 1.5); return true
        default: return false
        }
    }
    static var builtInDisplay: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
    }
}
