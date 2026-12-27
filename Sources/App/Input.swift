import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SwiftUI

// MARK: Sending keys

enum Keyboard {
    /// Marks what Onset types itself, such as a paste.
    static let mark: Int64 = 0x4F4E5354
    static func flags(_ carbon: UInt32) -> CGEventFlags {
        var f: CGEventFlags = []; if carbon & UInt32(cmdKey) != 0 { f.insert(.maskCommand) }; if carbon & UInt32(shiftKey) != 0 { f.insert(.maskShift) }; if carbon & UInt32(optionKey) != 0 { f.insert(.maskAlternate) }; if carbon & UInt32(controlKey) != 0 { f.insert(.maskControl) }; return f
    }
    static func send(_ c: CGKeyCode, _ down: Bool, _ f: CGEventFlags) {
        guard let e = CGEvent(keyboardEventSource: nil, virtualKey: c, keyDown: down) else { return }
        e.flags = f; e.setIntegerValueField(.eventSourceUserData, value: mark); e.post(tap: .cgSessionEventTap)
    }
    static func press(_ c: CGKeyCode, _ f: CGEventFlags) { send(c, true, f); send(c, false, f) }
    static func text(_ e: CGEvent) -> String? { var n = 0, b = [UniChar](repeating: 0, count: 8); e.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &n, unicodeString: &b); return n > 0 ? String(utf16CodeUnits: b, count: n) : nil }
    /// Whether the pointer is in a text field, so file shortcuts leave typing alone.
    static func inText() -> Bool {
        let s = AXUIElementCreateSystemWide(); AXUIElementSetMessagingTimeout(s, 0.15); var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(s, kAXFocusedUIElementAttribute as CFString, &v) == .success, let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return false }
        let r = AX.string(v as! AXUIElement, kAXRoleAttribute); return r == kAXTextFieldRole || r == kAXTextAreaRole || r == kAXComboBoxRole
    }
}

// MARK: Putting back what older versions changed

enum Leftovers {
    /// Version 3.0.6 and older could change the pointer's speed and turn Caps Lock into another key. If one of them ended without tidying up, this does it.
    static func undo(_ d: UserDefaults = .standard) {
        if let before = d.object(forKey: "t.linearBefore") as? Bool {
            d.removeObject(forKey: "t.linearBefore"); onset_mouse_linear(before)
            DispatchQueue.global().async { run("/usr/bin/defaults", ["write", "-g", "com.apple.mouse.linear", "-bool", before ? "true" : "false"]) }
        }
        guard d.stringArray(forKey: "t.on")?.contains("superKey") == true else { return }
        DispatchQueue.global().async {
            let t = String(data: run("/usr/bin/hidutil", ["property", "--get", "UserKeyMapping"]).out, encoding: .utf8) ?? ""
            let now = (try? PropertyListSerialization.propertyList(from: Data(t.utf8), format: nil)) as? [[String: Any]] ?? []
            let ints = now.map { $0.mapValues { ($0 as? Int) ?? Int("\($0)") ?? 0 } }, next = unmapped(ints)
            guard next != ints, let j = try? JSONSerialization.data(withJSONObject: ["UserKeyMapping": next]) else { return }
            run("/usr/bin/hidutil", ["property", "--set", String(decoding: j, as: UTF8.self)])
        }
    }
    /// Notes and text snippets went away after 3.0.6. What someone wrote is theirs, so it is saved as a text file first.
    @discardableResult static func keepWords(_ d: UserDefaults, in dir: URL = SettingsFile.folder) -> Bool {
        func list(_ key: String, _ name: String) -> [[String: Any]] { d.data(forKey: key).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?[name] as? [[String: Any]] ?? [] }
        func text(_ o: [String: Any], _ k: String) -> String { (o[k] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        let notes = list("t.tools", "notes").map { text($0, "text") }.filter { !$0.isEmpty }, bits = list("t.keys", "snippets").filter { !text($0, "text").isEmpty }.map { [text($0, "name"), text($0, "text")].filter { !$0.isEmpty }.joined(separator: "\n") }
        guard !notes.isEmpty || !bits.isEmpty, !d.bool(forKey: "words.kept") else { return false }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); let u = FinderHelp.free("Notes and snippets.txt", in: dir)
        guard (try? (notes + bits).joined(separator: "\n\n").write(to: u, atomically: true, encoding: .utf8)) != nil else { return false }
        d.set(true, forKey: "words.kept"); return true
    }
    /// Without the Caps Lock swap, and with any other swap left in place.
    static func unmapped(_ now: [[String: Int]]) -> [[String: Int]] { now.filter { !($0["HIDKeyboardModifierMappingSrc"] == 0x700000039 && $0["HIDKeyboardModifierMappingDst"] == 0x70000006D) } }
}

// MARK: A short notice

/// A small notice near the bottom of the screen, for things the notch doesn't cover.
final class Banner: ObservableObject {
    static let shared = Banner()
    @Published var text = ""
    @Published var symbol = ""
    @Published var fill = 0.0
    private var panel: NSPanel?, token = 0
    func show(_ t: String, symbol s: String, fill f: Double = 0) {
        text = t; symbol = s; fill = f; token += 1; let mine = token
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 90), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.level = .statusBar; p.ignoresMouseEvents = true; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]; p.isReleasedWhenClosed = false
            p.contentView = NSHostingView(rootView: BannerView(b: self).environment(\.colorScheme, .dark)); panel = p
        }
        if let v = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame { panel?.setFrameOrigin(NSPoint(x: v.midX - 180, y: v.minY + 60)) }
        panel?.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + max(1.4, f + 0.3)) { if self.token == mine { self.hide() } }
    }
    func hide() { token += 1; panel?.orderOut(nil) }
}
private struct BannerView: View {
    @ObservedObject var b: Banner
    @State private var full = false
    var body: some View {
        VStack(spacing: 7) {
            Label(b.text, systemImage: b.symbol).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
            if b.fill > 0 { Capsule().fill(.white.opacity(0.15)).frame(width: 170, height: 4).overlay(alignment: .leading) { Capsule().fill(Theme.accent).frame(width: full ? 170 : 0, height: 4) }.id(b.text) }
        }.padding(.horizontal, 20).padding(.vertical, 13).background(Color(white: 0.07).opacity(0.94), in: RoundedRectangle(cornerRadius: 16, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.12)).allowsHitTesting(false))
            .frame(width: 360, height: 90).onChange(of: b.text + "\(b.fill)", initial: true) { _, _ in full = false; if b.fill > 0 { withAnimation(.linear(duration: b.fill)) { full = true } } }
    }
}
