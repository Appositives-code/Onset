import Carbon.HIToolbox
import SwiftUI

final class Stopwatch: ObservableObject {
    static let shared = Stopwatch()
    @Published private(set) var since: Date?
    @Published private(set) var kept = 0.0
    /// The newest lap comes first.
    @Published private(set) var laps: [Double] = []
    var active: Bool { since != nil || kept > 0 }
    var running: Bool { since != nil }
    func time(_ now: Date = Date()) -> Double { kept + (since.map { max(0, now.timeIntervalSince($0)) } ?? 0) }
    func toggle(_ now: Date = Date()) { if since != nil { kept = time(now); since = nil } else { since = now } }
    func lap(_ now: Date = Date()) { guard running else { return }; laps.insert(time(now) - laps.reduce(0, +), at: 0) }
    func reset() { since = nil; kept = 0; laps = [] }
    static func clock(_ s: Double, tenths: Bool = false) -> String {
        let t = Int((max(0, s) * 10).rounded(.down)), i = t / 10, end = tenths ? ".\(t % 10)" : ""
        return (i >= 3600 ? String(format: "%d:%02d:%02d", i / 3600, i / 60 % 60, i % 60) : String(format: "%d:%02d", i / 60, i % 60)) + end
    }
}

/// Says which keyboard language is in use when it changes.
final class InputWatch: NSObject {
    static let shared = InputWatch()
    private var on = false, last = ""
    func refresh() {
        let want = Prefs.shared.showInput; guard want != on else { return }; on = want
        let c = DistributedNotificationCenter.default(), n = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
        if want { last = Self.name(); c.addObserver(self, selector: #selector(changed), name: n, object: nil, suspensionBehavior: .deliverImmediately) } else { c.removeObserver(self, name: n, object: nil) }
    }
    @objc private func changed() { DispatchQueue.main.async { let n = Self.name(); guard n != self.last, !n.isEmpty else { return }; self.last = n; Activities.shared.present(.notice("keyboard", n, "Typing", warn: false), for: 1.6) } }
    static func name() -> String {
        guard let s = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(), let p = TISGetInputSourceProperty(s, kTISPropertyLocalizedName) else { return "" }
        return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
    }
}
