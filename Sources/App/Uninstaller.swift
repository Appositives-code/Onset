import AppKit
import SwiftUI

struct InstalledApp: Identifiable, Hashable {
    var id: String { url.path }
    let url: URL, name: String, bundleID: String
}
struct Leftover: Identifiable, Equatable {
    var id: String { url.path }
    let url: URL, kind: String, size: Int64, needsAdmin: Bool
    var on = true
}

/// Finds an app's files by its bundle identifier, app groups and exact name, leaving anything another app also claims.
struct UninstallEngine {
    var home = FileManager.default.homeDirectoryForCurrentUser
    var root = URL(fileURLWithPath: "/")
    var useAdmin = true
    var trash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    private let fm = FileManager.default

    func apps() -> [InstalledApp] {
        var out: [InstalledApp] = []
        func look(_ d: URL, _ depth: Int) {
            for u in (try? fm.contentsOfDirectory(at: d, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: .skipsHiddenFiles)) ?? [] {
                let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                if v?.isSymbolicLink == true { continue }
                if u.pathExtension == "app" {
                    guard let i = NSDictionary(contentsOf: u.appendingPathComponent("Contents/Info.plist")), let b = i["CFBundleIdentifier"] as? String,
                          !b.lowercased().hasPrefix("com.apple."), b != "app.cove.Cove" else { continue }
                    out.append(InstalledApp(url: u, name: u.deletingPathExtension().lastPathComponent, bundleID: b))
                } else if depth > 0, v?.isDirectory == true { look(u, depth - 1) }
            }
        }
        look(root.appendingPathComponent("Applications"), 1); look(home.appendingPathComponent("Applications"), 1)
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Bundle identifiers of the app and of the helpers and extensions packed inside it.
    func identifiers(_ a: InstalledApp) -> Set<String> {
        var s: Set<String> = [a.bundleID]
        if let e = fm.enumerator(at: a.url.appendingPathComponent("Contents"), includingPropertiesForKeys: nil, options: [], errorHandler: { _, _ in true }) {
            for case let u as URL in e {
                if ["Resources", "_CodeSignature", "MacOS"].contains(u.lastPathComponent) && e.level == 1 { e.skipDescendants(); continue }
                if e.level > 7 { e.skipDescendants(); continue }
                if ["app", "appex", "xpc", "systemextension"].contains(u.pathExtension),
                   let i = NSDictionary(contentsOf: u.appendingPathComponent("Contents/Info.plist")), let b = i["CFBundleIdentifier"] as? String,
                   Self.usable(b), Self.sameFamily(b, a.bundleID) { s.insert(b) }
            }
        }
        // Helper tools installed for this app, as declared by the app itself.
        if let i = NSDictionary(contentsOf: a.url.appendingPathComponent("Contents/Info.plist")), let t = i["SMPrivilegedExecutables"] as? [String: Any] { s.formUnion(t.keys.filter(Self.usable)) }
        return s.filter { Self.usable($0) || $0 == a.bundleID }
    }
    static func usable(_ b: String) -> Bool { b.split(separator: ".").count >= 3 && !b.lowercased().hasPrefix("com.apple.") }
    /// Shares the first two parts, as in com.vendor. Third-party frameworks inside an app do not.
    static func sameFamily(_ a: String, _ b: String) -> Bool {
        let x = a.lowercased().split(separator: ".").prefix(2), y = b.lowercased().split(separator: ".").prefix(2)
        return x.count == 2 && x.elementsEqual(y)
    }
    func groups(_ a: InstalledApp) -> Set<String> {
        let r = run("/usr/bin/codesign", ["-d", "--entitlements", "-", "--xml", a.url.path])
        guard let p = try? PropertyListSerialization.propertyList(from: r.out, format: nil) as? [String: Any],
              let g = p["com.apple.security.application-groups"] as? [String] else { return [] }
        return Set(g.filter { $0.count > 6 && $0.contains(".") })
    }

    func leftovers(_ a: InstalledApp, all: [InstalledApp]) -> [Leftover] {
        let ids = identifiers(a), others = all.filter { $0.id != a.id }
        let otherIDs = Set(others.map { $0.bundleID.lowercased() }), otherNames = Set(others.map { $0.name.lowercased() })
        let mine = Set(ids.map { $0.lowercased() }).subtracting(otherIDs)
        let otherGroups = others.filter { Self.sameFamily($0.bundleID, a.bundleID) }.reduce(into: Set<String>()) { $0.formUnion(groups($1)) }
        let grp = groups(a).subtracting(otherGroups)
        let nameOK = a.name.count >= 3 && !otherNames.contains(a.name.lowercased()) && !Self.sharedNames.contains(a.name.lowercased())

        func ownsID(_ raw: String) -> Bool {
            let n = raw.lowercased()
            func hit(_ id: String) -> Bool { n == id || n.hasPrefix(id + ".") }
            guard let best = mine.filter(hit).map(\.count).max() else { return false }
            // A longer match by another installed app means the file is theirs.
            return !otherIDs.contains { hit($0) && $0.count > best }
        }
        var out: [Leftover] = [Leftover(url: a.url, kind: "Application", size: allocatedSize(a.url), needsAdmin: needsAdmin(a.url))]
        var seen: Set<String> = [a.url.path]
        func add(_ u: URL, _ kind: String) {
            guard seen.insert(u.path).inserted else { return }
            out.append(Leftover(url: u, kind: kind, size: allocatedSize(u), needsAdmin: needsAdmin(u)))
        }
        func list(_ base: URL, _ rel: String) -> [URL] { (try? fm.contentsOfDirectory(at: base.appendingPathComponent(rel), includingPropertiesForKeys: nil)) ?? [] }

        let lib = home.appendingPathComponent("Library"), sys = root.appendingPathComponent("Library")
        let userDirs = [("Application Support", "App data"), ("Caches", "Cache"), ("Preferences", "Settings"), ("Preferences/ByHost", "Settings"), ("Containers", "App data"),
                        ("Saved Application State", "Saved windows"), ("HTTPStorages", "Web data"), ("WebKit", "Web data"), ("Cookies", "Web data"), ("Logs", "Logs"),
                        ("LaunchAgents", "Background item"), ("Application Scripts", "Scripts"), ("Internet Plug-Ins", "Plug-in"), ("PreferencePanes", "Settings pane"), ("Services", "Service")]
        let sysDirs = [("Application Support", "Shared app data"), ("Caches", "Cache"), ("Preferences", "Settings"), ("LaunchAgents", "Background item"), ("LaunchDaemons", "Background item"),
                       ("PrivilegedHelperTools", "Helper tool"), ("Logs", "Logs"), ("Internet Plug-Ins", "Plug-in"), ("PreferencePanes", "Settings pane")]
        for (base, dirs) in [(lib, userDirs), (sys, sysDirs)] {
            for (d, kind) in dirs {
                for u in list(base, d) {
                    let n = u.lastPathComponent
                    if n.lowercased().hasPrefix("com.apple.") { continue }
                    let named = nameOK && ["Application Support", "Caches", "Logs"].contains(d) && n.lowercased() == a.name.lowercased()
                    if ownsID(n) || named { add(u, kind) }
                }
            }
        }
        for u in list(lib, "Group Containers") + list(lib, "Application Scripts") where grp.contains(u.lastPathComponent) || ownsID(u.lastPathComponent) { add(u, "Shared app data") }
        for u in list(root, "private/var/db/receipts") where ownsID(u.lastPathComponent) { add(u, "Install receipt") }
        return [out[0]] + out.dropFirst().sorted { $0.size > $1.size }
    }
    static let sharedNames: Set<String> = ["google", "microsoft", "adobe", "mozilla", "apple", "crashreporter", "caches", "default", "data", "logs", "updater", "installer"]

    private func needsAdmin(_ u: URL) -> Bool {
        guard useAdmin else { return false }
        return !fm.isWritableFile(atPath: u.deletingLastPathComponent().path) ||
            ((try? fm.attributesOfItem(atPath: u.path)[.ownerAccountID] as? Int) ?? Int(getuid())) != Int(getuid())
    }
    /// Only these places may ever be handed to the administrator step.
    static func adminPathOK(_ p: String) -> Bool {
        let home = NSHomeDirectory()
        let ok = ["/Applications/", "/Library/Application Support/", "/Library/Caches/", "/Library/Preferences/", "/Library/LaunchAgents/", "/Library/LaunchDaemons/", "/Library/PrivilegedHelperTools/",
                  "/Library/Logs/", "/Library/Internet Plug-Ins/", "/Library/PreferencePanes/", "/private/var/db/receipts/", home + "/Library/", home + "/Applications/"]
        return !p.contains("/../") && !p.hasSuffix("/..") && ok.contains { p.hasPrefix($0) && p.count > $0.count }
    }
    static let adminScript = """
    T="$1"; U="$2"; shift 2
    /bin/mkdir -p "$T" || exit 1
    for f in "$@"; do
      [ -e "$f" ] || [ -L "$f" ] || continue
      case "$f" in /Library/LaunchDaemons/*.plist) /bin/launchctl bootout system "$f" 2>/dev/null;; esac
      b=$(/usr/bin/basename "$f"); n="$b"; i=2
      while [ -e "$T/$n" ]; do n="$b $i"; i=$((i+1)); done
      /bin/mv "$f" "$T/$n" 2>/dev/null
    done
    /usr/sbin/chown -Rh "$U" "$T"
    exit 0
    """
    func remove(_ a: InstalledApp, _ items: [Leftover]) -> (removed: Int, freed: Int64, failed: [String], message: String?) {
        let pick = items.filter(\.on)
        if useAdmin {
            for r in NSRunningApplication.runningApplications(withBundleIdentifier: a.bundleID) {
                r.terminate()
                for _ in 0..<30 where !r.isTerminated { Thread.sleep(forTimeInterval: 0.1) }
                if !r.isTerminated { return (0, 0, [], "\(a.name) is still open. Save your work, quit it, then try again.") }
            }
        }
        // Ask for the password first, so cancelling leaves everything as it was.
        let admin = useAdmin ? pick.filter { $0.needsAdmin && Self.adminPathOK($0.url.path) } : []
        if !admin.isEmpty {
            let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH.mm.ss"
            let t = home.appendingPathComponent(".Trash/\(a.name) (removed \(f.string(from: Date())))").path
            let r = runAsAdmin(Self.adminScript, args: [t, "\(getuid())"] + admin.map(\.url.path), prompt: "Onset needs permission to remove \(a.name)'s system-wide files.")
            if !r.ok { return (0, 0, [], r.message == "Cancelled." ? "Cancelled. Nothing was removed." : r.message) }
        }
        for i in pick where !i.needsAdmin {
            if useAdmin && i.kind == "Background item" && i.url.pathExtension == "plist" { run("/bin/launchctl", ["bootout", "gui/\(getuid())", i.url.path]) }
            try? trash(i.url)
        }
        if useAdmin { run("/usr/bin/tccutil", ["reset", "All", a.bundleID]) }
        let gone = pick.filter { !fm.fileExists(atPath: $0.url.path) }
        return (gone.count, gone.reduce(0) { $0 + $1.size }, pick.filter { fm.fileExists(atPath: $0.url.path) }.map(\.url.path), nil)
    }
}

final class Uninstaller: ObservableObject {
    static let shared = Uninstaller()
    @Published var apps: [InstalledApp] = []
    @Published var selected: InstalledApp?
    @Published var items: [Leftover] = []
    @Published var working: String?
    @Published var result: String?
    @Published var failed: [String] = []
    private let q = DispatchQueue(label: "app.cove.uninstall", qos: .userInitiated)
    var chosen: Int64 { items.filter(\.on).reduce(0) { $0 + $1.size } }
    func load() { q.async { let a = UninstallEngine().apps(); DispatchQueue.main.async { self.apps = a } } }
    func pick(_ a: InstalledApp) {
        guard working == nil else { return }
        selected = a; items = []; result = nil; failed = []; working = "Finding \(a.name)'s files"
        let all = apps
        q.async { let l = UninstallEngine().leftovers(a, all: all); DispatchQueue.main.async { self.items = l; self.working = nil } }
    }
    func remove() { guard let a = selected, working == nil else { return }; FacePass.shared.ask(.uninstall, "Uninstall \(a.name)") { self.removeNow() } }
    private func removeNow() {
        guard let a = selected, working == nil else { return }
        let l = items; working = "Removing \(a.name)"
        q.async {
            let r = UninstallEngine().remove(a, l), apps = UninstallEngine().apps()
            DispatchQueue.main.async {
                self.working = nil; self.apps = apps; self.failed = r.failed
                self.result = r.message ?? "\(r.removed) item\(r.removed == 1 ? "" : "s") moved to the Trash (\(bytes(r.freed)))"
                if r.message == nil && r.failed.isEmpty { self.selected = nil; self.items = [] } else { self.items = l.filter { FileManager.default.fileExists(atPath: $0.url.path) } }
            }
        }
    }
}
