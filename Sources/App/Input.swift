import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SwiftUI

/// When an event happened, in seconds. Its stamp counts nanoseconds on Intel, but Apple silicon has a slower clock and may count that instead. So it is read in whichever unit lands nearest to now.
enum EventClock {
    static let tick: Double = { var b = mach_timebase_info_data_t(); mach_timebase_info(&b); return b.denom == 0 ? 1 : Double(b.numer) / Double(b.denom) }()
    static func seconds(_ stamp: UInt64, now: UInt64 = mach_absolute_time(), tick: Double = tick) -> Double {
        let raw = Double(stamp), at = Double(now) * tick; return (abs(raw * tick - at) < abs(raw - at) ? raw * tick : raw) / 1e9
    }
}

/// Listens to the mouse and keyboard for the tools that need it, on its own thread so a busy moment in the app never makes input stutter.
final class Input {
    static let shared = Input()
    /// Marks events Onset made itself, so they pass straight through.
    static let mark: Int64 = 0x4F4E5354
    struct Rules { var on: Set<Feat> = [], mouse = MousePrefs(), keys = KeyPrefs(), windows = WindowPrefs(), ringButton = 0, locked = false }
    private let lock = NSLock()
    private var shared = Rules(), front = "", typing = false
    private var thread: Thread?, loop: CFRunLoop?, tap: CFMachPort?, mask: CGEventMask = 0, observers: [Any] = []
    /// Anything that needs the listener.
    private static let users: Set<Feat> = [.dragWindows, .switcher, .dockClick, .greenButton, .reverseScroll, .smoothScroll, .linearScroll, .fastScroll, .sideScroll, .zoomScroll, .sideButtons, .buttonKeys, .middleClick, .clickFilter, .keyFilter, .superKey, .snippets, .quitGuard, .finderCut, .finderRename, .musicBlock]
    private(set) var running = false
    /// Cleaning mode swallows every key.
    var locked: Bool { get { lock.lock(); defer { lock.unlock() }; return shared.locked } set { lock.lock(); shared.locked = newValue; lock.unlock(); refresh() } }

    func refresh() {
        let t = Tools.shared; Touches.want = min(5, max(3, t.mouse.tapFingers)); lock.lock(); let l = shared.locked
        shared = Rules(on: t.on, mouse: t.mouse, keys: t.keys, windows: t.windows, ringButton: t.has(.radial) ? t.tools.ringButton : 0, locked: l); lock.unlock()
        let on = t.on, scroll: Set<Feat> = [.reverseScroll, .smoothScroll, .linearScroll, .fastScroll, .sideScroll, .zoomScroll]
        func bit(_ e: CGEventType) -> CGEventMask { 1 << CGEventMask(e.rawValue) }
        var m: CGEventMask = 0
        if !on.isDisjoint(with: scroll) { m |= bit(.scrollWheel) }
        if !on.isDisjoint(with: [.dragWindows, .dockClick, .greenButton, .middleClick, .clickFilter, .snippets]) { m |= bit(.leftMouseDown) | bit(.leftMouseUp) }
        if !on.isDisjoint(with: [.dragWindows, .middleClick]) { m |= bit(.leftMouseDragged) }
        if on.contains(.dragWindows) { m |= bit(.rightMouseDown) | bit(.rightMouseUp) | bit(.rightMouseDragged) }
        if !on.isDisjoint(with: [.sideButtons, .buttonKeys]) || t.has(.radial) && t.tools.ringButton > 0 { m |= bit(.otherMouseDown) | bit(.otherMouseUp) | bit(.otherMouseDragged) }
        if !on.isDisjoint(with: [.switcher, .keyFilter, .superKey, .snippets, .quitGuard, .finderCut, .finderRename]) || l { m |= bit(.keyDown) | bit(.keyUp) | bit(.flagsChanged) }
        if on.contains(.musicBlock) || l { m |= 1 << 14 }
        guard m != mask || (m != 0 && !running) else { return }
        stop(); mask = m; if m != 0, AXIsProcessTrusted() { start() }
    }
    private func start() {
        if observers.isEmpty {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in self?.setFront((n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier) })
            setFront(NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        }
        let cb: CGEventTapCallBack = { _, type, e, _ in
            let i = Input.shared
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { if let t = i.tap { CGEvent.tapEnable(tap: t, enable: true) }; return Unmanaged.passUnretained(e) }
            if e.getIntegerValueField(.eventSourceUserData) == Input.mark { return Unmanaged.passUnretained(e) }
            return i.handle(type, e) ? Unmanaged.passUnretained(e) : nil
        }
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: cb, userInfo: nil) else { return }
        tap = t; running = true
        let ready = DispatchSemaphore(value: 0), src = CFMachPortCreateRunLoopSource(nil, t, 0)
        let th = Thread { [weak self] in
            let l = CFRunLoopGetCurrent(); self?.loop = l; CFRunLoopAddSource(l, src, .commonModes); CGEvent.tapEnable(tap: t, enable: true); ready.signal(); CFRunLoopRun()
        }
        th.name = "app.cove.input"; th.qualityOfService = .userInteractive; thread = th; th.start(); ready.wait()
    }
    func stop() {
        guard running else { return }; running = false; mask = 0
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false); CFMachPortInvalidate(t) }
        if let l = loop { CFRunLoopStop(l) }; tap = nil; loop = nil; thread = nil
        glideTimer = nil; glide.stop(); holdQuit = nil
    }
    private func setFront(_ b: String?) { lock.lock(); front = b ?? ""; lock.unlock(); clearTyped = true }
    private func rules() -> (Rules, String) { lock.lock(); defer { lock.unlock() }; return (shared, front) }

    // MARK: Everything below runs on the listening thread

    private func handle(_ type: CGEventType, _ e: CGEvent) -> Bool {
        let (r, app) = rules()
        switch type {
        case .scrollWheel: return scroll(e, r, app)
        case .leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp, .rightMouseDragged: return click(type, e, r, app)
        case .otherMouseDown, .otherMouseUp, .otherMouseDragged: return other(type, e, r, app)
        case .keyDown, .keyUp, .flagsChanged: return key(type, e, r, app)
        default:
            if type.rawValue == 14 { if r.locked { return false }; if let n = NSEvent(cgEvent: e), n.subtype.rawValue == 8, (n.data1 & 0xFFFF0000) >> 16 == 16, (n.data1 & 0xFF00) >> 8 == 0xA { MusicBlock.pressed() } }
            return true
        }
    }

    // Scrolling
    private var glide = Glide(), glideTimer: Timer?, glideFlags: CGEventFlags = [], zoomed = 0.0
    private func scroll(_ e: CGEvent, _ r: Rules, _ app: String) -> Bool {
        // Trackpads and touch mice already scroll continuously, so they are left alone.
        guard e.getIntegerValueField(.scrollWheelEventIsContinuous) == 0, !r.mouse.skip.contains(app) else { return true }
        var y = Double(e.getIntegerValueField(.scrollWheelEventDeltaAxis1)), x = Double(e.getIntegerValueField(.scrollWheelEventDeltaAxis2)); let was = (x, y), f = e.flags, on = r.on
        if on.contains(.reverseScroll) { if r.mouse.reverseY { y = -y }; if r.mouse.reverseX { x = -x } }
        if on.contains(.zoomScroll), f.contains(r.mouse.zoomKey.flag), y != 0 {
            let dir = y > 0 ? 1.0 : -1; if zoomed * dir < 0 { zoomed = 0 }; zoomed += dir
            if r.mouse.pinch { DispatchQueue.main.async { Pinch.turn(y) }; return false }
            Keyboard.press(CGKeyCode(dir > 0 ? kVK_ANSI_Equal : kVK_ANSI_Minus), .maskCommand); return false
        }
        if on.contains(.linearScroll), !on.contains(.smoothScroll) { let n = Double(r.mouse.lines); y = y == 0 ? 0 : y > 0 ? n : -n; x = x == 0 ? 0 : x > 0 ? n : -n }
        if on.contains(.fastScroll), f.contains(r.mouse.fastKey.flag) { x *= r.mouse.fastTimes; y *= r.mouse.fastTimes }
        // macOS already turns Shift into sideways scrolling, so only the other keys need help.
        if on.contains(.sideScroll), f.contains(r.mouse.sideKey.flag), x == 0 { x = y; y = 0 }
        if on.contains(.smoothScroll) {
            let steady = on.contains(.linearScroll); func d(_ v: Double) -> Double { v == 0 ? 0 : steady ? (v > 0 ? 1 : -1) * r.mouse.smoothStep : v * r.mouse.smoothStep }
            glide.response = r.mouse.smoothTime; glideFlags = f; glide.push(x: d(x), y: d(y)); if glideTimer == nil { runGlide() }
            return false
        }
        guard x != was.0 || y != was.1 else { return true }
        for (v, a, b, c) in [(y, CGEventField.scrollWheelEventDeltaAxis1, CGEventField.scrollWheelEventFixedPtDeltaAxis1, CGEventField.scrollWheelEventPointDeltaAxis1), (x, .scrollWheelEventDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2, .scrollWheelEventPointDeltaAxis2)] {
            e.setIntegerValueField(a, value: Int64(v.rounded())); e.setDoubleValueField(b, value: v); e.setIntegerValueField(c, value: Int64((v * 10).rounded()))
        }
        return true
    }
    private func runGlide() {
        var last = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] t in
            guard let self, self.running else { t.invalidate(); return }
            let now = CACurrentMediaTime(), s = self.glide.step(min(0.05, now - last)); last = now
            if s.x != 0 || s.y != 0, let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(clamping: s.y), wheel2: Int32(clamping: s.x), wheel3: 0) {
                e.setIntegerValueField(.eventSourceUserData, value: Input.mark); e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1); e.flags = self.glideFlags; e.post(tap: .cgSessionEventTap)
            }
            if !self.glide.moving { t.invalidate(); self.glideTimer = nil }
        }
        t.tolerance = 0; glideTimer = t; RunLoop.current.add(t, forMode: .common)
    }

    // Clicks
    private var clicks = Debounce(), dragging = false, middle = false, eaten = false
    private func click(_ type: CGEventType, _ e: CGEvent, _ r: Rules, _ app: String) -> Bool {
        let p = e.location, down = type == .leftMouseDown || type == .rightMouseDown, up = type == .leftMouseUp || type == .rightMouseUp, leftKind = type == .leftMouseDown || type == .leftMouseUp || type == .leftMouseDragged
        clearTyped = true
        if dragging { if up { dragging = false; DispatchQueue.main.async { DragWindow.shared.end() } } else if !down { DispatchQueue.main.async { DragWindow.shared.move(to: p) } }; return false }
        if middle { if type == .leftMouseUp { middle = false }; return post(middle: type, p) }
        if eaten { if up { eaten = false }; return false }
        if r.on.contains(.clickFilter), leftKind, !r.mouse.skip.contains(app) {
            let t = EventClock.seconds(e.timestamp)
            if down, !clicks.down(0, at: t, window: r.mouse.clickWindow) { return false }
            if up, !clicks.release(0, at: t) { return false }
        }
        guard down else { return true }
        if r.on.contains(.dragWindows), !r.windows.dragKeys.isEmpty {
            let want = r.windows.dragKeys.reduce(CGEventFlags()) { $0.union($1.flag) }
            if e.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]) == want { dragging = true; let size = !leftKind, raise = r.windows.dragRaise; DispatchQueue.main.async { DragWindow.shared.begin(at: p, resize: size, raise: raise) }; return false }
        }
        guard leftKind else { return true }
        if r.on.contains(.middleClick), Touches.fingers == Touches.want, !r.mouse.skip.contains(app) { middle = true; Touches.clicked = true; return post(middle: .leftMouseDown, p) }
        let plain = e.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]).isEmpty
        if plain, r.on.contains(.dockClick), DockIcon.near(p), let d = DockIcon.at(p), d.bundle == app, DockClicks.handle(d, r.windows.dockAct) { eaten = true; return false }
        if plain, r.on.contains(.greenButton), GreenButton.press(at: p, skip: r.windows.greenSkip) { eaten = true; return false }
        return true
    }
    private func post(middle t: CGEventType, _ p: CGPoint) -> Bool {
        let k: CGEventType = t == .leftMouseDown ? .otherMouseDown : t == .leftMouseUp ? .otherMouseUp : .otherMouseDragged
        if let e = CGEvent(mouseEventSource: nil, mouseType: k, mouseCursorPosition: p, mouseButton: .center) { e.setIntegerValueField(.eventSourceUserData, value: Input.mark); e.post(tap: .cgSessionEventTap) }
        return false
    }

    // Extra mouse buttons
    private var held: (button: Int64, from: CGPoint, used: Bool)?
    private func other(_ type: CGEventType, _ e: CGEvent, _ r: Rules, _ app: String) -> Bool {
        let b = e.getIntegerValueField(.mouseEventButtonNumber); guard !r.mouse.skip.contains(app) else { return true }
        if r.ringButton > 0, b == Int64(r.ringButton) { if type == .otherMouseDown { DispatchQueue.main.async { RadialMenu.shared.show(held: true) } } else if type == .otherMouseUp { DispatchQueue.main.async { RadialMenu.shared.release() } }; return false }
        let spaces = r.on.contains(.buttonKeys) && r.mouse.dragSpaces && b == Int64(r.mouse.dragButton), keys = r.on.contains(.buttonKeys) ? r.mouse.buttons[String(b)] : nil
        let side = r.on.contains(.sideButtons) && (b == 3 || b == 4) && keys == nil
        guard spaces || keys != nil || side else { return true }
        switch type {
        case .otherMouseDown: held = (b, e.location, false)
        case .otherMouseDragged:
            guard spaces, var h = held, h.button == b else { break }
            if !h.used {
                let dx = e.location.x - h.from.x, dy = e.location.y - h.from.y
                if abs(dx) > 60, abs(dx) > abs(dy) { h.used = true; let right = r.mouse.dragFollows ? dx < 0 : dx > 0; Keyboard.press(CGKeyCode(right ? kVK_RightArrow : kVK_LeftArrow), [.maskControl, .maskSecondaryFn, .maskNumericPad]) }
                else if dy < -60 { h.used = true; Keyboard.press(CGKeyCode(kVK_UpArrow), [.maskControl, .maskSecondaryFn, .maskNumericPad]) }
                else if dy > 60 { h.used = true; Keyboard.press(CGKeyCode(kVK_DownArrow), [.maskControl, .maskSecondaryFn, .maskNumericPad]) }
            }
            held = h
        default:
            let used = held?.used ?? false; held = nil; if used { break }
            if let k = keys { Keyboard.press(CGKeyCode(k.code), Keyboard.flags(k.mods)) } else if side { Keyboard.press(CGKeyCode(b == 3 ? kVK_ANSI_LeftBracket : kVK_ANSI_RightBracket), .maskCommand) }
            else if let x = CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown, mouseCursorPosition: e.location, mouseButton: CGMouseButton(rawValue: UInt32(b)) ?? .center), let y = CGEvent(mouseEventSource: nil, mouseType: .otherMouseUp, mouseCursorPosition: e.location, mouseButton: CGMouseButton(rawValue: UInt32(b)) ?? .center) {
                for z in [x, y] { z.setIntegerValueField(.eventSourceUserData, value: Input.mark); z.post(tap: .cgSessionEventTap) } // it was a plain click after all
            }
        }
        return false
    }

    // Keys
    private var presses = Debounce(), superDown = false, superUsed = false, superAt = 0.0, typed = "", holdQuit: Timer?, twice = [Int64: DoubleTap](), swallowUp: Set<Int64> = [], cut = -1
    /// Set from other threads. A torn read only means the typed text is forgotten a moment later.
    private var clearTyped = false
    private func key(_ type: CGEventType, _ e: CGEvent, _ r: Rules, _ app: String) -> Bool {
        if r.locked { DispatchQueue.main.async { Cleaning.shared.key(type, Int(e.getIntegerValueField(.keyboardEventKeycode)), e.flags) }; return false }
        let code = e.getIntegerValueField(.keyboardEventKeycode), again = e.getIntegerValueField(.keyboardEventAutorepeat) != 0, t = EventClock.seconds(e.timestamp)
        if r.on.contains(.superKey), !r.keys.superSkip.contains(app) {
            let s = r.keys.source
            if code == s.code, type == .flagsChanged || s == .capsLock {
                let down = s == .capsLock ? type == .keyDown : !superDown
                if down { if !superDown { superDown = true; superUsed = false; superAt = t } } else if superDown { superDown = false; if !superUsed, t - superAt < 0.4 { solo(r.keys.solo) } }
                return false
            }
            if superDown {
                superUsed = superUsed || type == .keyDown
                e.flags = e.flags.union([.maskCommand, .maskControl, .maskAlternate]).union(r.keys.withShift ? .maskShift : [])
                // Shortcuts registered with macOS never see changed events, so send a fresh one.
                if type != .flagsChanged { Keyboard.send(CGKeyCode(code), type == .keyDown, e.flags); return false }
            }
        }
        if type == .flagsChanged { if r.on.contains(.switcher) { let f = e.flags; DispatchQueue.main.async { Switcher.shared.flags(f) } }; return true }
        if type == .keyUp {
            if [Int64(kVK_ANSI_Q), Int64(kVK_ANSI_W)].contains(code), holdQuit != nil { endHold() }
            if r.on.contains(.keyFilter), !presses.release(Int(code), at: t) { return false }
            return swallowUp.remove(code) == nil
        }
        if r.on.contains(.keyFilter), !again, !presses.down(Int(code), at: t, window: r.keys.bounce) { return false }
        let mods = e.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])
        if r.on.contains(.switcher) {
            if Switcher.open { let f = e.flags, c = Int(code), u = Keyboard.text(e); DispatchQueue.main.async { Switcher.shared.key(c, f, u) }; swallowUp.insert(code); return false }
            if r.windows.takeTab, code == kVK_Tab, mods.subtracting(.maskShift) == .maskCommand { let back = mods.contains(.maskShift); Switcher.open = true; DispatchQueue.main.async { Switcher.shared.step(back ? -1 : 1, all: true, holding: .maskCommand) }; swallowUp.insert(code); return false }
        }
        if r.on.contains(.quitGuard), code == kVK_ANSI_Q || code == kVK_ANSI_W, mods == .maskCommand || mods == [.maskCommand, .maskAlternate] { if let ok = guardKey(code, mods, again, t, r.keys, app) { return ok } }
        if app == "com.apple.finder", mods.isEmpty || mods == .maskCommand, let ok = finder(code, mods, e, r) { return ok }
        if r.on.contains(.snippets), !again { snippet(code, mods, e, r.keys) }
        return true
    }
    private func solo(_ s: KeyPrefs.Solo) {
        switch s {
        case .nothing: break
        case .escape: Keyboard.press(CGKeyCode(kVK_Escape), [])
        case .capsLock: DispatchQueue.main.async { SuperKey.toggleCaps() }
        case .launcher: DispatchQueue.main.async { Launcher.shared.toggle() }
        case .commandBar: DispatchQueue.main.async { CommandBar.shared.toggle() }
        }
    }
    private func guardKey(_ code: Int64, _ mods: CGEventFlags, _ again: Bool, _ t: Double, _ k: KeyPrefs, _ app: String) -> Bool? {
        let quit = code == kVK_ANSI_Q, how = quit ? k.quit : k.close
        guard how != .off, !k.guardSkip.contains(app), k.guardOnly.isEmpty || k.guardOnly.contains(app), app != "com.apple.finder" || !quit else { return nil }
        if mods == [.maskCommand, .maskAlternate] { if how == .extra { Keyboard.press(CGKeyCode(code), .maskCommand); swallowUp.insert(code); return false }; return nil }
        swallowUp.insert(code); if again { return false }
        func tell(_ s: String, _ time: Double) { if k.guardShow { DispatchQueue.main.async { Banner.shared.show(s, symbol: "shield", fill: time) } } }
        switch how {
        case .hold:
            endHold(); tell(quit ? "Keep holding to quit" : "Keep holding to close", k.holdTime)
            let h = Timer(timeInterval: k.holdTime, repeats: false) { [weak self] _ in self?.holdQuit = nil; Keyboard.press(CGKeyCode(code), .maskCommand); DispatchQueue.main.async { Banner.shared.hide() } }
            holdQuit = h; RunLoop.current.add(h, forMode: .common)
        case .twice:
            if twice[code, default: DoubleTap()].tap(at: t, within: k.twiceTime) { Keyboard.press(CGKeyCode(code), .maskCommand); DispatchQueue.main.async { Banner.shared.hide() } } else { tell(quit ? "Press again to quit" : "Press again to close", k.twiceTime) }
        default: tell(quit ? "Press Option-Command-Q to quit" : "Press Option-Command-W to close", 0)
        }
        return false
    }
    private func endHold() { if holdQuit != nil { holdQuit?.invalidate(); holdQuit = nil; DispatchQueue.main.async { Banner.shared.hide() } } }
    /// Finder's own Option-Command-V moves files, so a cut is a copy that remembers to use it.
    private func finder(_ code: Int64, _ mods: CGEventFlags, _ e: CGEvent, _ r: Rules) -> Bool? {
        if r.on.contains(.finderRename), code == kVK_F2, mods.isEmpty, !Keyboard.inText() { Keyboard.press(CGKeyCode(kVK_Return), []); swallowUp.insert(code); return false }
        guard r.on.contains(.finderCut), mods == .maskCommand else { return nil }
        if code == kVK_ANSI_X, !Keyboard.inText() {
            let before = NSPasteboard.general.changeCount; Keyboard.press(CGKeyCode(kVK_ANSI_C), .maskCommand); swallowUp.insert(code); cut = -1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { let b = NSPasteboard.general; if b.changeCount != before, b.types?.contains(.fileURL) == true { self.perform { self.cut = b.changeCount }; Banner.shared.show("Ready to move", symbol: "scissors") } }
            return false
        }
        if code == kVK_ANSI_V {
            let b = NSPasteboard.general
            if cut == b.changeCount, cut >= 0 { cut = -1; Keyboard.press(CGKeyCode(kVK_ANSI_V), [.maskCommand, .maskAlternate]); swallowUp.insert(code); return false }
            if Tools.shared.clip.cutPictures, b.types?.contains(.fileURL) != true, b.types?.contains(where: { $0 == .png || $0 == .tiff }) == true, !Keyboard.inText() { DispatchQueue.main.async { FinderHelp.pastePicture() }; swallowUp.insert(code); return false }
        }
        return nil
    }
    private func perform(_ f: @escaping () -> Void) { if let l = loop { CFRunLoopPerformBlock(l, CFRunLoopMode.commonModes.rawValue, f); CFRunLoopWakeUp(l) } }
    private func snippet(_ code: Int64, _ mods: CGEventFlags, _ e: CGEvent, _ k: KeyPrefs) {
        if clearTyped { clearTyped = false; typed = "" }
        if !mods.subtracting([.maskShift, .maskAlternate]).isEmpty { typed = ""; return }
        if code == kVK_Delete { typed = String(typed.dropLast()); return }
        guard let u = Keyboard.text(e), let c = u.unicodeScalars.first, c.value >= 32, c.value != 127, !(0xF700...0xF8FF).contains(c.value) else { typed = ""; return }
        typed = String((typed + u).suffix(64))
        guard let s = Snippet.match(typed, k.snippets) else { return }
        typed = ""; let n = s.trigger.count
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { for _ in 0..<n { Keyboard.press(CGKeyCode(kVK_Delete), []) }; Clipboard.shared.insert(s) }
    }
}

// MARK: Sending keys

enum Keyboard {
    static func flags(_ carbon: UInt32) -> CGEventFlags {
        var f: CGEventFlags = []; if carbon & UInt32(cmdKey) != 0 { f.insert(.maskCommand) }; if carbon & UInt32(shiftKey) != 0 { f.insert(.maskShift) }; if carbon & UInt32(optionKey) != 0 { f.insert(.maskAlternate) }; if carbon & UInt32(controlKey) != 0 { f.insert(.maskControl) }; return f
    }
    static func send(_ c: CGKeyCode, _ down: Bool, _ f: CGEventFlags) {
        guard let e = CGEvent(keyboardEventSource: nil, virtualKey: c, keyDown: down) else { return }
        e.flags = f; e.setIntegerValueField(.eventSourceUserData, value: Input.mark); e.post(tap: .cgSessionEventTap)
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

// MARK: Trackpad fingers

/// Counts the fingers on the trackpad, for the three-finger middle click.
final class Touches {
    static let shared = Touches()
    static var fingers = 0, clicked = false
    /// How many fingers make a middle click.
    static var want = 3
    private static var since = 0.0, from = (Float(0), Float(0)), moved = false, most = 0
    private var running = false
    func start() { guard !running else { return }; running = onset_touch_start { n, x, y, t in Touches.frame(Int(n), x, y, t) } }
    func stop() { if running { onset_touch_stop(); running = false; Self.fingers = 0 } }
    private static func frame(_ n: Int, _ x: Float, _ y: Float, _ t: Double) {
        if n > 0, fingers == 0 { since = t; from = (x, y); moved = false; most = 0; clicked = false }
        if n == want, fingers != want { from = (x, y) }
        if n == want, abs(x - from.0) + abs(y - from.1) > 0.04 { moved = true }
        most = max(most, n); let ended = n == 0 && fingers > 0; fingers = n
        if ended, most == want, !moved, !clicked, t - since < 0.25 {
            DispatchQueue.main.async {
                guard Tools.shared.has(.middleClick), Tools.shared.mouse.tapToo, let p = CGEvent(source: nil)?.location else { return }
                if let b = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, Tools.shared.mouse.skip.contains(b) { return }
                for k in [CGEventType.otherMouseDown, .otherMouseUp] { if let e = CGEvent(mouseEventSource: nil, mouseType: k, mouseCursorPosition: p, mouseButton: .center) { e.setIntegerValueField(.eventSourceUserData, value: Input.mark); e.post(tap: .cgSessionEventTap) } }
            }
        }
    }
}

// MARK: Pointer and Caps Lock

enum Pointer {
    /// Uses the same switch as System Settings, and puts back what was there before.
    static func setAcceleration(off: Bool) {
        let d = UserDefaults.standard, g = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain) ?? [:]
        if off, d.object(forKey: "t.linearBefore") == nil { d.set(g["com.apple.mouse.linear"] as? Bool ?? false, forKey: "t.linearBefore") }
        let v = off || (d.object(forKey: "t.linearBefore") as? Bool ?? false); if !off { guard d.object(forKey: "t.linearBefore") != nil else { return }; d.removeObject(forKey: "t.linearBefore") }
        onset_mouse_linear(v)
        DispatchQueue.global().async { run("/usr/bin/defaults", ["write", "-g", "com.apple.mouse.linear", "-bool", v ? "true" : "false"]) }
    }
}
enum SuperKey {
    private static let caps = 0x700000039, f18 = 0x70000006D
    /// Adds or removes one key swap and leaves any others in place.
    static func mapping(_ now: [[String: Int]], on: Bool) -> [[String: Int]] {
        let s = "HIDKeyboardModifierMappingSrc", d = "HIDKeyboardModifierMappingDst", rest = now.filter { !($0[s] == caps && (on || $0[d] == f18)) }
        return on ? rest + [[s: caps, d: f18]] : rest
    }
    static func set(_ on: Bool) {
        let want = on && Tools.shared.keys.source == .capsLock
        DispatchQueue.global().async {
            let t = String(data: run("/usr/bin/hidutil", ["property", "--get", "UserKeyMapping"]).out, encoding: .utf8) ?? ""
            let now = (try? PropertyListSerialization.propertyList(from: Data(t.utf8), format: nil)) as? [[String: Any]] ?? []
            let ints = now.map { $0.mapValues { ($0 as? Int) ?? Int("\($0)") ?? 0 } }, next = mapping(ints, on: want)
            guard next != ints, let j = try? JSONSerialization.data(withJSONObject: ["UserKeyMapping": next]) else { return }
            run("/usr/bin/hidutil", ["property", "--set", String(decoding: j, as: UTF8.self)])
        }
    }
    static func toggleCaps() { onset_caps_toggle() }
}

/// Brings the window under the resting pointer forward.
final class FocusFollow {
    static let shared = FocusFollow()
    private var monitor: Any?, work: DispatchWorkItem?
    func start() { guard monitor == nil else { return }; monitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in self?.moved() } }
    func stop() { if let m = monitor { NSEvent.removeMonitor(m) }; monitor = nil; work?.cancel() }
    private func moved() {
        work?.cancel(); let w = DispatchWorkItem { [weak self] in self?.look() }; work = w
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, Tools.shared.mouse.focusDelay), execute: w)
    }
    private func look() {
        guard NSEvent.pressedMouseButtons == 0, !Switcher.open, let p = CGEvent(source: nil)?.location, let w = AX.window(at: p), let a = NSRunningApplication(processIdentifier: w.pid), a.activationPolicy == .regular, a.processIdentifier != getpid() else { return }
        if let b = a.bundleIdentifier, Tools.shared.mouse.focusSkip.contains(b) { return }
        if a.isActive, let m = AX.element(AXUIElementCreateApplication(w.pid), kAXFocusedWindowAttribute), CFEqual(m, w.element) { return }
        AXUIElementSetAttributeValue(w.element, kAXMainAttribute as CFString, kCFBooleanTrue)
        if Tools.shared.mouse.focusRaise { w.raise() }; a.activate()
    }
}

/// Stops the Music app from opening when the play key had nothing to play.
enum MusicBlock {
    private static var at = 0.0, watching: Any?
    static func pressed() { let t = CACurrentMediaTime(); DispatchQueue.main.async { at = t } }
    static func set(_ on: Bool) {
        if let w = watching { NSWorkspace.shared.notificationCenter.removeObserver(w); watching = nil }; guard on else { return }
        watching = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willLaunchApplicationNotification, object: nil, queue: .main) { n in
            guard let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, a.bundleIdentifier == "com.apple.Music", CACurrentMediaTime() - at < 3 else { return }
            at = 0; a.forceTerminate(); let i = Tools.shared.sound.musicInstead
            if !i.isEmpty { NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: i), configuration: .init()) }
        }
    }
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
        }.padding(.horizontal, 20).padding(.vertical, 13).background(Color(white: 0.07).opacity(0.94), in: RoundedRectangle(cornerRadius: 16, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.12)))
            .frame(width: 360, height: 90).onChange(of: b.text + "\(b.fill)", initial: true) { _, _ in full = false; if b.fill > 0 { withAnimation(.linear(duration: b.fill)) { full = true } } }
    }
}
