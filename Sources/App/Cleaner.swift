import AppKit
import SwiftUI

func allocatedSize(_ u: URL) -> Int64 {
    let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey]
    func one(_ x: URL) -> Int64 {
        guard let v = try? x.resourceValues(forKeys: keys), v.isRegularFile == true else { return 0 }
        return Int64(v.totalFileAllocatedSize ?? 0)
    }
    if (try? u.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true { return 0 }
    var t = one(u)
    if let e = FileManager.default.enumerator(at: u, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true }) {
        for case let f as URL in e { t += one(f) }
    }
    return t
}

struct CleanItem: Identifiable, Equatable {
    var id: String { url.path }
    let url: URL, name: String, note: String?, root: URL, size: Int64
    var on: Bool
}
struct CleanCategory: Identifiable {
    enum Disposal { case delete, trash }
    let id: String, title: String, symbol: String, blurb: String, disposal: Disposal
    var items: [CleanItem]
    var blocked = false
    var total: Int64 { items.reduce(0) { $0 + $1.size } }
    var chosen: Int64 { items.filter(\.on).reduce(0) { $0 + $1.size } }
    /// What the last question before cleaning says.
    static let promise = "Everything you selected moves to the Trash, so you can put it back. Only things already in the Trash are deleted for good."
}

/// Finds files that are safe to remove. Works only inside a fixed list of folders and never follows links out of them.
struct CleanEngine {
    var home = FileManager.default.homeDirectoryForCurrentUser
    var running: Set<String> = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    var trash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    /// Tests turn this off so they never touch protected folders.
    var protectedFolders = true
    private let fm = FileManager.default

    private func children(_ rel: String) -> (URL, [URL], Bool) {
        let r = home.appendingPathComponent(rel)
        guard fm.fileExists(atPath: r.path) else { return (r, [], false) }
        do { return (r, try fm.contentsOfDirectory(at: r, includingPropertiesForKeys: [.contentModificationDateKey]), false) }
        catch { return (r, [], true) }
    }
    static let appleOK: Set<String> = ["com.apple.Safari", "com.apple.dt.Xcode", "com.apple.dt.instruments", "com.apple.helpd", "com.apple.QuickLookDaemon"]

    func scan(progress: (String) -> Void = { _ in }) -> [CleanCategory] {
        var out: [CleanCategory] = []
        progress("Looking through app caches")
        let (cr, cs, cb) = children("Library/Caches")
        let dev = Set(["Homebrew", "pip", "Yarn", "node-gyp", "CocoaPods", "go-build", "ms-playwright", "org.swift.swiftpm", "typescript"])
        let ids = Dictionary(NSWorkspace.shared.runningApplications.compactMap { a in a.localizedName.map { ($0.lowercased(), true) } }, uniquingKeysWith: { a, _ in a })
        func cacheItem(_ u: URL, on: Bool) -> CleanItem {
            let n = u.lastPathComponent
            let open = running.contains(n) || ids[n.lowercased()] == true || running.contains { $0.hasPrefix(n + ".") || n.hasPrefix($0 + ".") }
            return CleanItem(url: u, name: Self.label(n), note: open ? "Open now" : nil, root: cr, size: allocatedSize(u), on: on && !open)
        }
        // Apple's own caches are skipped apart from a short known-safe list.
        let apps = cs.filter { let n = $0.lastPathComponent; return !dev.contains(n) && !n.hasPrefix(".") && !n.hasPrefix("app.cove") &&
            (n.contains(".") || n.first?.isUppercase == true) && (!n.hasPrefix("com.apple.") || Self.appleOK.contains(n)) && !["CloudKit", "FamilyCircle", "GeoServices", "PassKit", "GameKit"].contains(n) }
        out.append(CleanCategory(id: "caches", title: "App caches", symbol: "shippingbox", blurb: "Temporary files that apps rebuild when they need them", disposal: .trash, items: tidy(apps.map { cacheItem($0, on: true) }), blocked: cb))

        progress("Looking through logs")
        let (lr, ls, lb) = children("Library/Logs")
        out.append(CleanCategory(id: "logs", title: "Logs and crash reports", symbol: "doc.text", blurb: "Records of past activity, useful only when fixing a problem", disposal: .trash,
                                 items: tidy(ls.map { CleanItem(url: $0, name: $0.lastPathComponent, note: nil, root: lr, size: allocatedSize($0), on: true) }), blocked: lb))

        progress("Looking through developer files")
        var dv = cs.filter { dev.contains($0.lastPathComponent) }.map { cacheItem($0, on: false) }
        for (rel, name) in [("Library/Developer/Xcode/DerivedData", "Xcode build files"), ("Library/Developer/CoreSimulator/Caches", "Simulator caches"),
                            (".npm/_cacache", "npm downloads"), (".gradle/caches", "Gradle downloads"), (".cargo/registry/cache", "Cargo downloads"),
                            (".cache/pip", "pip downloads"), (".cache/yarn", "Yarn downloads"), (".pnpm-store", "pnpm downloads")] {
            let u = home.appendingPathComponent(rel)
            if fm.fileExists(atPath: u.path) { dv.append(CleanItem(url: u, name: name, note: nil, root: u.deletingLastPathComponent(), size: allocatedSize(u), on: false)) }
        }
        out.append(CleanCategory(id: "dev", title: "Developer files", symbol: "hammer", blurb: "Build output and package downloads. The next build will be slower.", disposal: .trash, items: tidy(dv)))

        if protectedFolders {
            progress("Looking for old installers")
            let (dr, ds, db) = children("Downloads")
            let cutoff = Date().addingTimeInterval(-14 * 86400)
            let inst = ds.filter { ["dmg", "pkg", "xip", "iso", "mpkg"].contains($0.pathExtension.lowercased()) &&
                ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()) < cutoff }
            out.append(CleanCategory(id: "installers", title: "Old installers", symbol: "opticaldisc", blurb: "Installers in Downloads older than two weeks. These move to the Trash.", disposal: .trash,
                                     items: tidy(inst.map { CleanItem(url: $0, name: $0.lastPathComponent, note: nil, root: dr, size: allocatedSize($0), on: false) }), blocked: db))
            progress("Looking for files from chats")
            let days = max(1, Tools.shared.tools.chatDays), old = Date().addingTimeInterval(-Double(days) * 86400), chats = ChatFiles.find(in: dr).filter { $0.date < old && !inst.contains($0.url) }
            out.append(CleanCategory(id: "chats", title: "Files from chats", symbol: "bubble.left.and.text.bubble.right", blurb: "Downloads that came from WhatsApp, Telegram, Slack and other chat apps more than \(days) days ago", disposal: .trash,
                                     items: tidy(chats.map { CleanItem(url: $0.url, name: $0.url.lastPathComponent, note: $0.app, root: $0.url.deletingLastPathComponent(), size: allocatedSize($0.url), on: false) }), blocked: db))
            progress("Checking the Trash")
            let (tr, ts, tb) = children(".Trash")
            out.append(CleanCategory(id: "trash", title: "Trash", symbol: "trash", blurb: "Everything already in your Trash. This cannot be undone.", disposal: .delete,
                                     items: tidy(ts.filter { $0.lastPathComponent != ".DS_Store" }.map { CleanItem(url: $0, name: $0.lastPathComponent, note: nil, root: tr, size: allocatedSize($0), on: false) }), blocked: tb))
        }
        return out
    }
    private func tidy(_ i: [CleanItem]) -> [CleanItem] { i.filter { $0.size > 0 }.sorted { $0.size > $1.size } }
    static func label(_ n: String) -> String {
        if n.split(separator: ".").count >= 3, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: n) { return u.deletingPathExtension().lastPathComponent }
        return n
    }
    func allowed(_ i: CleanItem) -> Bool {
        let parent = i.url.deletingLastPathComponent().resolvingSymlinksInPath().path, h = home.resolvingSymlinksInPath().path
        let ok = ["Library/Caches", "Library/Logs", "Library/Developer/Xcode", "Library/Developer/CoreSimulator", ".npm", ".gradle", ".cargo/registry", ".cache", "Downloads", "Downloads/Telegram Desktop", ".Trash"]
        let isRootChild = ok.contains { parent == h + "/" + $0 } || (parent == h && i.url.lastPathComponent == ".pnpm-store")
        return isRootChild && !["", ".", ".."].contains(i.url.lastPathComponent)
    }
    /// What is inside a folder that can't go as a whole. A link counts as empty, so cleaning never reaches the place it points to.
    private func inside(_ u: URL) -> [URL] { (try? fm.attributesOfItem(atPath: u.path))?[.type] as? FileAttributeType == .typeDirectory ? (try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? [] : [] }
    func clean(_ cats: [CleanCategory], progress: (String) -> Void = { _ in }) -> (freed: Int64, trashed: Int64, failed: [String]) {
        var freed: Int64 = 0, trashed: Int64 = 0, failed: [String] = []
        for c in cats { for i in c.items where i.on {
            progress(i.name)
            guard allowed(i) else { failed.append(i.name); continue }
            if c.disposal == .trash {
                do { try trash(i.url); trashed += i.size } catch {
                    // Something inside is in use or protected: move what can be moved.
                    var left = false; for k in inside(i.url) { let z = allocatedSize(k); do { try trash(k); trashed += z } catch { left = true } }
                    if left || allocatedSize(i.url) > 0 { failed.append(i.name) }
                }
                continue
            }
            let before = allocatedSize(i.url)
            if (try? fm.removeItem(at: i.url)) == nil {
                // Something inside is in use or protected: remove what can be removed.
                for k in inside(i.url) { try? fm.removeItem(at: k) }
            }
            let left = fm.fileExists(atPath: i.url.path) ? allocatedSize(i.url) : 0
            freed += max(0, before - left)
            if left > 0 { failed.append(i.name) }
        } }
        return (freed, trashed, failed)
    }
}

final class Cleaner: ObservableObject {
    static let shared = Cleaner()
    @Published var categories: [CleanCategory] = []
    @Published var working: String?
    @Published var result: String?
    @Published var problems: [String] = []
    /// Something went to the Trash, where it still takes up space.
    @Published var moved = false
    /// For pictures only.
    func preview(_ l: [CleanCategory], _ r: String?) { categories = l; result = r; moved = r != nil }
    static func words(_ freed: Int64, _ trashed: Int64) -> String { trashed == 0 ? "Freed \(bytes(freed))" : freed == 0 ? "Moved \(bytes(trashed)) to the Trash" : "Freed \(bytes(freed)) and moved \(bytes(trashed)) to the Trash" }
    var chosen: Int64 { categories.reduce(0) { $0 + $1.chosen } }
    private let q = DispatchQueue(label: "app.cove.clean", qos: .userInitiated)
    private func say(_ s: String) { DispatchQueue.main.async { self.working = s } }
    func scan(keepResult: Bool = false) {
        guard working == nil else { return }
        working = "Starting"; if !keepResult { result = nil; problems = []; moved = false }
        q.async { let c = CleanEngine().scan(progress: self.say); DispatchQueue.main.async { self.categories = c; self.working = nil } }
    }
    func clean() { guard working == nil else { return }; FacePass.shared.ask(.clean, "Clean up files") { self.cleanNow() } }
    private func cleanNow() {
        guard working == nil else { return }
        let c = categories; working = "Cleaning"
        q.async {
            let r = CleanEngine().clean(c) { self.say("Removing \($0)") }
            DispatchQueue.main.async {
                self.working = nil; self.problems = r.failed
                self.result = Self.words(r.freed, r.trashed); self.moved = r.trashed > 0
                self.scan(keepResult: true)
            }
        }
    }
}
