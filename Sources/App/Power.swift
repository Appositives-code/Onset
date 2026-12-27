import AppKit
import IOKit.pwr_mgt
import SwiftUI

/// Performance controls. Everything needing root goes through the small helper.
final class Power: ObservableObject {
    static let shared = Power()
    enum Profile: String, CaseIterable, Identifiable {
        case quiet, balanced, boost
        var id: String { rawValue }
        var title: String { ["quiet": "Quiet", "balanced": "Balanced", "boost": "Full power"][rawValue]! }
        var symbol: String { ["quiet": "leaf", "balanced": "circle.lefthalf.filled", "boost": "bolt"][rawValue]! }
        var blurb: String { ["quiet": "Low Power Mode on, cooler and silent", "balanced": "Everything set the way macOS ships it", "boost": Chip.here == .apple ? "High Power Mode, for long, heavy work" : "Low Power Mode off, fans raised early to prevent slowdowns"][rawValue]! }
        /// Onset raises the fans itself on Intel only. On Apple silicon full power is macOS's own High Power Mode, on the Macs that have one.
        static func offered(_ c: Chip = .here, high: Bool) -> [Profile] { c == .intel || high ? allCases : [.quiet, .balanced] }
    }
    @Published var installed = false
    @Published var lowPower = false
    @Published var gpuMode: Int?          // 0 integrated, 1 discrete, 2 automatic
    /// macOS's High Power Mode. Nil on Macs without one.
    @Published var highPower: Bool?
    @Published var fanPercent: Double?    // nil means macOS is in charge
    /// Keeps the CPU between two temperatures. It carries on the next time Onset opens.
    @Published var keep = Saved.read("fanKeep", KeepRange(), .standard) { didSet { Saved.write(keep, "fanKeep", .standard) } }
    @Published private(set) var keepAway = false
    @Published private(set) var keepFan: Int?
    private var keeper = FanKeeper(), keepTimer: Timer?, asleep = false
    @Published var awake = false
    @Published var busy = false
    @Published var message: String?
    /// One keeps the display on, the other keeps the Mac working should the display go dark anyway, such as at the Lock Screen.
    private var assertion: IOPMAssertionID = 0, still: IOPMAssertionID = 0
    private var beat: Timer?
    private let q = DispatchQueue(label: "app.cove.power")
    static let sock = "/var/run/app.cove.helper.sock"

    var profile: Profile? {
        if keep.on && Chip.here == .intel { return nil }
        if lowPower && fanPercent == nil { return .quiet }
        if highPower == true { return .boost }
        if !lowPower && fanPercent == nil && (gpuMode == nil || gpuMode == 2) { return .balanced }
        if !lowPower, let f = fanPercent, f >= 60 { return .boost }
        return nil
    }
    func start() {
        // macOS only sends this once the setting has been read. It keeps the page right when Low Power Mode changes elsewhere.
        _ = ProcessInfo.processInfo.isLowPowerModeEnabled
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in self?.refresh() }
        refresh(); beat = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.heartbeat() }
        keepTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.keepStep() }
        let c = NSWorkspace.shared.notificationCenter
        c.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.rest() }
        c.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.asleep = false; self?.refresh() }
    }
    /// Gives the fans back before the Mac sleeps. A fixed speed doesn't come back by itself. A range does, starting afresh.
    func rest(_ ask: (String) -> String? = { Power.ask($0) }) {
        asleep = true; guard fanPercent != nil || keep.on else { return }
        _ = ask("fan auto"); fanPercent = nil; keepFan = nil; keepAway = false; keeper = FanKeeper()
    }
    /// For checks only.
    func pose(fan: Double?) { fanPercent = fan }
    func refresh() {
        q.async {
            let up = Self.ask("ping") != nil
            let s = String(data: run("/usr/bin/pmset", ["-g"]).out, encoding: .utf8) ?? ""
            let m = Self.modes(s, able: Self.able)
            DispatchQueue.main.async { self.installed = up; self.lowPower = m.low; self.gpuMode = m.gpu; self.highPower = m.high }
        }
    }
    /// What this Mac can change, asked once.
    private static let able = String(data: run("/usr/bin/pmset", ["-g", "cap"]).out, encoding: .utf8) ?? ""
    /// Reads pmset's list. Some Macs name the low, normal and high modes in one setting called powermode, others keep one for each.
    static func modes(_ now: String, able: String) -> (low: Bool, gpu: Int?, high: Bool?) {
        var vals: [String: Int] = [:]
        for line in now.split(separator: "\n") { let f = line.split(separator: " "); if f.count > 1, let n = Int(f[1]) { vals[String(f[0])] = n } }
        let has = able.split(whereSeparator: \.isWhitespace).contains("highpowermode")
        return (vals["lowpowermode"] == 1 || vals["powermode"] == 1, vals["gpuswitch"], has ? vals["highpowermode"] == 1 || vals["powermode"] == 2 : nil)
    }
    private func heartbeat() {
        guard installed, fanPercent != nil else { return }
        q.async {
            let r = Self.ask("ping")
            DispatchQueue.main.async {
                if r == nil { self.installed = false; self.fanPercent = nil }
                else if r == "ok auto" { self.fanPercent = nil; self.message = "The Mac got hot, so fan control went back to macOS." }
            }
        }
    }
    /// Every step sends a speed, which also tells the helper that Onset is still running.
    private func keepStep() {
        guard Chip.here == .intel, installed, keep.on, !asleep else { return }; let r = keep
        q.async {
            let t = SMC.shared.read()
            DispatchQueue.main.async {
                guard self.keep.on, !self.busy else { return }; let was = self.keeper.away, m = self.keeper.step(t.cpu, gpu: t.gpu, r); var cmd: String?, pct: Int?
                switch m { case .fan(let p): cmd = "fan \(p)"; pct = p; case .auto: cmd = was ? nil : "fan auto" }
                self.keepAway = self.keeper.away; self.keepFan = pct; guard let cmd else { return }
                self.q.async {
                    let a = Self.ask(cmd)
                    DispatchQueue.main.async {
                        guard self.keep.on, a != "ok" else { return }; self.keepFan = nil
                        if a == nil { self.installed = false } else { self.keeper.leave(); self.keepAway = true }
                    }
                }
            }
        }
    }
    func setKeep(_ on: Bool) {
        keeper = FanKeeper(); keepAway = false; keepFan = nil; keep.on = on
        if on { fanPercent = nil; keepStep() } else { send(["fan auto"]) { self.fanPercent = nil } }
    }
    /// Choosing a speed or profile by hand ends the range.
    private func endKeep() { if keep.on { keep.on = false; keepAway = false; keepFan = nil } }
    static func ask(_ cmd: String) -> String? {
        let f = socket(AF_UNIX, SOCK_STREAM, 0); guard f >= 0 else { return nil }
        defer { close(f) }
        var on: Int32 = 1; setsockopt(f, SOL_SOCKET, SO_NOSIGPIPE, &on, 4)
        var tv = timeval(tv_sec: 8, tv_usec: 0); setsockopt(f, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var a = sockaddr_un(); a.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &a.sun_path) { p in _ = sock.withCString { strlcpy(p.baseAddress!.assumingMemoryBound(to: CChar.self), $0, p.count) } }
        let ok = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(f, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
        guard ok == 0, (cmd + "\n").withCString({ write(f, $0, strlen($0)) }) > 0 else { return nil }
        var b = [UInt8](repeating: 0, count: 64); let n = read(f, &b, 63)
        return n > 0 ? String(decoding: b[0..<n], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) : nil
    }
    private func send(_ cmds: [String], then: @escaping () -> Void) {
        busy = true; message = nil
        q.async {
            var fail: String?
            for c in cmds { let r = Self.ask(c); if r != "ok" { fail = r ?? "The helper did not answer."; break } }
            DispatchQueue.main.async {
                self.busy = false
                if let f = fail { self.message = Self.explain(f) } else { then() }
                self.refresh()
            }
        }
    }
    static func explain(_ f: String) -> String {
        switch f {
        case "err hot": return "The CPU is above 92°C, so macOS keeps control of the fans."
        case "err fans": return "On Apple silicon, macOS keeps control of the fans."
        case "err unknown": return "The helper is from an older Onset. Remove it below, then install it again."
        default: return "That setting could not be changed (\(f))."
        }
    }
    func apply(_ p: Profile) {
        let gpu = gpuMode != nil; endKeep()
        if Chip.here == .apple {
            let had = highPower == true
            switch p {
            case .quiet: send((had ? ["highpower 0"] : []) + ["lowpower 1"]) {}
            case .balanced: send((had ? ["highpower 0"] : []) + ["lowpower 0"]) {}
            case .boost: send(["lowpower 0", "highpower 1"]) {}
            }
            return
        }
        switch p {
        case .quiet: send(["fan auto", "lowpower 1"]) { self.fanPercent = nil }
        case .balanced: send(["fan auto", "lowpower 0"] + (gpu ? ["gpu 2"] : [])) { self.fanPercent = nil }
        case .boost: send(["lowpower 0", "fan 70"]) { self.fanPercent = 70 }
        }
    }
    func setFan(_ p: Double?) { endKeep(); send([p.map { "fan \(Int($0))" } ?? "fan auto"]) { self.fanPercent = p } }
    func setLowPower(_ on: Bool) { send(["lowpower \(on ? 1 : 0)"]) {} }
    func setGPU(_ m: Int) { send(["gpu \(m)"]) {} }
    func setAwake(_ on: Bool) {
        if on, assertion == 0 {
            awake = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Onset is keeping this Mac awake" as CFString, &assertion) == kIOReturnSuccess
            if awake { IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Onset is keeping this Mac awake" as CFString, &still) }
        } else if !on, assertion != 0 { IOPMAssertionRelease(assertion); assertion = 0; if still != 0 { IOPMAssertionRelease(still); still = 0 }; awake = false; Awake.shared.ended() }
    }
    func shutdown() { if fanPercent != nil || keep.on { _ = Self.ask("fan auto") }; setAwake(false) }

    // MARK: helper install

    static let installScript = """
    set -e
    L=app.cove.helper
    D=/Library/PrivilegedHelperTools
    P=/Library/LaunchDaemons/$L.plist
    case "$2" in ''|*[!0-9]*) exit 9;; esac
    /bin/launchctl bootout system/$L 2>/dev/null || true
    /bin/mkdir -p "$D"
    /usr/bin/install -o root -g wheel -m 0755 "$1" "$D/$L"
    /usr/bin/printf '%s' '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>Label</key><string>app.cove.helper</string><key>ProgramArguments</key><array><string>/Library/PrivilegedHelperTools/app.cove.helper</string><string>--uid</string><string>'"$2"'</string></array><key>RunAtLoad</key><true/><key>KeepAlive</key><true/></dict></plist>' > "$P"
    /usr/sbin/chown root:wheel "$P"
    /bin/chmod 644 "$P"
    /bin/launchctl bootstrap system "$P"
    """
    static let removeScript = """
    /bin/launchctl bootout system/app.cove.helper 2>/dev/null
    /bin/rm -f /Library/LaunchDaemons/app.cove.helper.plist /Library/PrivilegedHelperTools/app.cove.helper /var/run/app.cove.helper.sock
    """
    func install() {
        guard let h = Bundle.main.url(forAuxiliaryExecutable: "onset-helper") else { message = "The helper is missing from the app."; return }
        admin(Self.installScript, [h.path, "\(getuid())"], "Onset needs to install its helper to control fans, Low Power Mode and graphics switching.")
    }
    func removeHelper() { endKeep(); fanPercent = nil; admin(Self.removeScript, [], "Onset will remove its performance helper.") }
    private func admin(_ s: String, _ a: [String], _ p: String) {
        busy = true; message = nil
        q.async {
            let r = runAsAdmin(s, args: a, prompt: p); Thread.sleep(forTimeInterval: 0.8)
            DispatchQueue.main.async { self.busy = false; if !r.ok { self.message = r.message }; self.refresh() }
        }
    }
}
