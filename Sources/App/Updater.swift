import AppKit
import CryptoKit
import ServiceManagement

/// The kind of processor inside this Mac. Asked of the Mac itself, because an app made for Intel is told it is on Intel even when Apple silicon translates it.
enum Chip: String {
    case apple = "Apple-silicon", intel = "Intel"
    static let here: Chip = { var v: Int32 = 0, n = MemoryLayout<Int32>.size; return sysctlbyname("hw.optional.arm64", &v, &n, nil, 0) == 0 && v == 1 ? .apple : .intel }()
    var title: String { self == .apple ? "Apple silicon" : "Intel" }
    /// The downloads that suit it, best first. The last one holds both.
    var images: [String] { ["Onset-\(rawValue).dmg", "Onset.dmg"] }
    /// Whether an app runs on this chip by itself, without being translated.
    func runs(_ app: URL) -> Bool {
        guard let b = Bundle(url: app), let l = b.executableArchitectures?.map(\.intValue) else { return false }
        return l.contains(self == .apple ? NSBundleExecutableArchitectureARM64 : NSBundleExecutableArchitectureX86_64)
    }
}

/// Opening a newer Onset, for example from its disk image, updates the installed one in place.
/// Settings live outside the app, so they carry over.
struct Updater {
    enum Step: Equatable { case none, install, update(from: String), openInstalled }
    var target = URL(fileURLWithPath: "/Applications/Onset.app")
    /// Copies under any other file name. Every version shares one internal identifier, so settings carry over.
    var legacy: [URL] {
        let all = (try? FileManager.default.contentsOfDirectory(at: target.deletingLastPathComponent(), includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        return all.filter { $0.pathExtension == "app" && $0.lastPathComponent != target.lastPathComponent && Self.info($0)?.id == "app.cove.Cove" }
    }
    var trash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    static func info(_ u: URL) -> (id: String, version: String, build: Int)? {
        guard let i = NSDictionary(contentsOf: u.appendingPathComponent("Contents/Info.plist")), let id = i["CFBundleIdentifier"] as? String else { return nil }
        return (id, i["CFBundleShortVersionString"] as? String ?? "?", Int(i["CFBundleVersion"] as? String ?? "") ?? 0)
    }
    func plan(for me: URL) -> Step {
        let p = me.standardizedFileURL.path
        if p.hasPrefix("/Applications/") || p.hasPrefix(NSHomeDirectory() + "/Applications/") || p == target.standardizedFileURL.path { return .none }
        guard let mine = Self.info(me) else { return .none }
        guard let old = Self.info(target) else { return legacy.compactMap(Self.info).first { $0.id == mine.id }.map { .update(from: $0.version) } ?? .install }
        guard old.id == mine.id else { return .none }
        return mine.build > old.build ? .update(from: old.version) : .openInstalled
    }
    /// Copies the new app beside the old one, checks the copy, then swaps them in a single step.
    func apply(from me: URL) throws {
        let fm = FileManager.default, tmp = target.deletingLastPathComponent().appendingPathComponent(".Onset-\(UUID().uuidString).app")
        defer { try? fm.removeItem(at: tmp) }
        try fm.copyItem(at: me, to: tmp)
        run("/usr/bin/xattr", ["-d", "com.apple.FinderInfo", tmp.path])
        guard run("/usr/bin/codesign", ["--verify", "--deep", "--strict", tmp.path]).code == 0, Self.info(tmp)?.id == Self.info(me)?.id else {
            throw NSError(domain: "Onset", code: 1, userInfo: [NSLocalizedDescriptionKey: "The new copy did not pass its check."])
        }
        if fm.fileExists(atPath: target.path) { _ = try fm.replaceItemAt(target, withItemAt: tmp) } else { try fm.moveItem(at: tmp, to: target) }
        for l in legacy where l.path != me.path && Self.info(l)?.id == Self.info(target)?.id { try? trash(l) }
    }
    /// An older copy that updates itself in place leaves this version inside a bundle with the old file name. Gives it its own name.
    func renameLegacy(_ me: URL) -> Bool {
        let fm = FileManager.default
        guard me.deletingLastPathComponent().standardizedFileURL.path == target.deletingLastPathComponent().standardizedFileURL.path,
              !fm.fileExists(atPath: target.path), Self.info(me)?.id == "app.cove.Cove" else { return false }
        return (try? fm.moveItem(at: me, to: target)) != nil
    }

    /// Runs first at launch. Returns true when another copy takes over and this one should quit.
    static func handleLaunch() -> Bool {
        let me = Bundle.main.bundleURL, u = Updater(), step = u.plan(for: me)
        let others = { NSRunningApplication.runningApplications(withBundleIdentifier: "app.cove.Cove").filter { $0.processIdentifier != getpid() } }
        func quitOthers() -> Bool { others().forEach { $0.terminate() }; for _ in 0..<50 where !others().isEmpty { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }; return others().isEmpty }
        func handOver() -> Bool { run("/usr/bin/open", ["-n", u.target.path, "--args", "--relaunched"]).code == 0 }
        let atLogin = SMAppService.mainApp.status == .enabled
        if u.renameLegacy(me) {
            // The login item points at the old name, so the renamed copy adds itself again.
            if atLogin { UserDefaults.standard.set(true, forKey: "restoreLogin") }
            return handOver()
        }
        let a = NSAlert(); a.icon = NSApp.applicationIconImage
        switch step {
        case .none: return false
        case .openInstalled: if others().isEmpty { return handOver() }; return false
        case .install: a.messageText = "Move Onset to Applications?"; a.informativeText = "Onset works best from there, and future versions can update it."; a.addButton(withTitle: "Move and Open")
        case .update(let old): a.messageText = "Update Onset to \(info(me)?.version ?? "the new version")?"; a.informativeText = "This replaces version \(old) and keeps your settings."; a.addButton(withTitle: "Update")
        }
        a.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn else { return step != .install }
        do {
            guard quitOthers() else { throw NSError(domain: "Onset", code: 2, userInfo: [NSLocalizedDescriptionKey: "The older Onset is still open. Quit it, then try again."]) }
            try u.apply(from: me); return handOver()
        } catch {
            let f = NSAlert(); f.messageText = "Onset could not be updated"; f.informativeText = "\(error.localizedDescription)\n\nYou can drag Onset to Applications and choose Replace instead. Your settings are kept either way."; f.runModal()
            return true
        }
    }
    static var justUpdated = false
    static func noteVersion() {
        let d = UserDefaults.standard
        if d.bool(forKey: "restoreLogin") { d.removeObject(forKey: "restoreLogin"); try? SMAppService.mainApp.register() }
        let now = info(Bundle.main.bundleURL)?.build ?? 0, was = d.integer(forKey: "lastBuild")
        guard now != was else { return }
        d.set(now, forKey: "lastBuild"); justUpdated = d.bool(forKey: "welcomed")
        // macOS ties Accessibility access to the exact build, and a stale entry blocks a new one. Clear Onset's own.
        if justUpdated && !AXIsProcessTrusted() { run("/usr/bin/tccutil", ["reset", "Accessibility", "app.cove.Cove"]) }
    }
}

/// Looks for newer releases on GitHub. It downloads nothing until the person chooses to update.
final class Online: ObservableObject {
    static let shared = Online()
    struct Release: Equatable { let version: String, url: URL, sha256: String, page: URL? }
    @Published var found: Release?
    @Published var status: String?
    @Published var busy = false
    /// "owner/name", written into the app when it is built. Empty means there is nowhere to check.
    static let repo = Bundle.main.object(forInfoDictionaryKey: "OnsetRepository") as? String ?? ""
    static var available: Bool { repo.split(separator: "/").count == 2 }
    private var timer: Timer?

    func start() {
        guard Self.available else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in self?.automatic() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { self.automatic() }
    }
    private func automatic() {
        guard Prefs.shared.autoCheck, Date().timeIntervalSince(UserDefaults.standard.object(forKey: "lastCheck") as? Date ?? .distantPast) > 20 * 3600 else { return }
        check(quiet: true)
    }
    static func newer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }
    /// Accepts only a release whose disk image comes over HTTPS with a checksum from GitHub. Of those, the one made for this Mac's chip.
    static func parse(_ d: Data, chip: Chip = .here) -> Release? {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let tag = j["tag_name"] as? String, j["draft"] as? Bool != true, j["prerelease"] as? Bool != true,
              let all = j["assets"] as? [[String: Any]], let a = chip.images.lazy.compactMap({ n in all.first { $0["name"] as? String == n } }).first,
              let u = (a["browser_download_url"] as? String).flatMap(URL.init(string:)), u.scheme == "https",
              let g = a["digest"] as? String, g.hasPrefix("sha256:"), g.count == 71 else { return nil }
        return Release(version: tag.hasPrefix("v") ? String(tag.dropFirst()) : tag, url: u, sha256: String(g.dropFirst(7)).lowercased(), page: (j["html_url"] as? String).flatMap(URL.init(string:)))
    }
    func check(quiet: Bool = false) {
        guard Self.available, !busy, let u = URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest") else { return }
        busy = true; status = quiet ? nil : "Checking"
        var r = URLRequest(url: u, timeoutInterval: 20); r.setValue("Onset", forHTTPHeaderField: "User-Agent"); r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: r) { d, resp, _ in DispatchQueue.main.async {
            self.busy = false
            guard (resp as? HTTPURLResponse)?.statusCode == 200, let d, let rel = Self.parse(d) else { self.status = quiet ? nil : "Could not check for updates. Try again later."; return }
            UserDefaults.standard.set(Date(), forKey: "lastCheck")
            let mine = Updater.info(Bundle.main.bundleURL)?.version ?? "0"
            // A copy made for the other chip is replaced too, even by the same version.
            if Self.newer(rel.version, than: mine) || (rel.version == mine && !Chip.here.runs(Bundle.main.bundleURL)) { self.found = rel; self.status = nil; if quiet { Activities.shared.present(.update(rel.version), for: 6) } }
            else { self.found = nil; self.status = "Onset is up to date." }
        } }.resume()
    }
    func install() { guard let rel = found, !busy else { return }; FacePass.shared.ask(.updates, "Update Onset to \(rel.version)") { self.fetch(rel) } }
    private func fetch(_ rel: Release) {
        guard !busy else { return }
        busy = true; status = "Downloading Onset \(rel.version)"
        URLSession.shared.downloadTask(with: rel.url) { f, _, e in
            let r = Result { () throws -> Void in
                guard let f else { throw e ?? Self.fail("The download did not finish.") }
                try Self.install(dmg: f, sha256: rel.sha256, updater: Updater())
            }
            DispatchQueue.main.async {
                self.busy = false
                switch r {
                case .failure(let e): self.status = "The update was not installed. \(e.localizedDescription)"
                case .success: Onset.run("/usr/bin/open", ["-n", Updater().target.path, "--args", "--relaunched"]); NSApp.terminate(nil)
                }
            }
        }.resume()
    }
    static func fail(_ s: String) -> NSError { NSError(domain: "Onset", code: 3, userInfo: [NSLocalizedDescriptionKey: s]) }
    /// Checks the download against GitHub's checksum before opening it, then swaps the app.
    static func install(dmg: URL, sha256: String, updater: Updater) throws {
        let sum = SHA256.hash(data: try Data(contentsOf: dmg, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
        guard sum == sha256 else { throw fail("The download was damaged or changed.") }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("onset-update-\(UUID().uuidString)"), image = dir.appendingPathComponent("Onset.dmg"), mount = dir.appendingPathComponent("mount")
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.copyItem(at: dmg, to: image)
        guard Onset.run("/usr/bin/hdiutil", ["attach", "-quiet", "-nobrowse", "-readonly", "-mountpoint", mount.path, image.path]).code == 0 else { throw fail("The disk image could not be opened.") }
        defer { Onset.run("/usr/bin/hdiutil", ["detach", "-quiet", "-force", mount.path]) }
        let new = mount.appendingPathComponent("Onset.app")
        guard let n = Updater.info(new), n.id == "app.cove.Cove" else { throw fail("The disk image does not contain Onset.") }
        guard Signing.follows(new) else { throw fail("It isn't signed by the same maker as this copy. Get it from Onset's website instead.") }
        guard Chip.here.runs(new) else { throw fail("It isn't made for this Mac's \(Chip.here.title) chip.") }
        if let old = Updater.info(updater.target), n.build < old.build || n.build == old.build && Chip.here.runs(updater.target) { throw fail("That version is not newer.") }
        try updater.apply(from: new)
    }
}
