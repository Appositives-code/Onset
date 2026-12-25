import AppKit
import CoreAudio

/// Copies made for testing have their own bundle identifier. They never play a sound, start music or change a volume on the Mac they run on.
enum Hush { static let on = Bundle.main.bundleIdentifier != "app.cove.Cove" || CommandLine.arguments.contains { $0.hasSuffix("-check") || $0 == "--self-test" || $0 == "--snapshots" } }

/// Every sound Onset makes goes through here, at the Mac's own alert volume.
enum Chime {
    static func play(_ name: String) { if !Hush.on { NSSound(named: name)?.play() } }
    static func shutter() { if !Hush.on { NSSound(contentsOfFile: "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif", byReference: true)?.play() } }
    static func refuse() { if !Hush.on { NSSound.beep() } }
}
/// Stands in front of Core Audio's own function, so nothing in Onset can change a sound setting while it is hushed.
@discardableResult func AudioObjectSetPropertyData(_ o: AudioObjectID, _ a: UnsafePointer<AudioObjectPropertyAddress>, _ qn: UInt32, _ q: UnsafeRawPointer?, _ n: UInt32, _ v: UnsafeRawPointer) -> OSStatus {
    Hush.on ? kAudioHardwareIllegalOperationError : CoreAudio.AudioObjectSetPropertyData(o, a, qn, q, n, v)
}
