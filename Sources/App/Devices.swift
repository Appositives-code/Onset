import AppKit
import EventKit
import IOBluetooth
import IOKit.ps
import SwiftUI

final class Battery: ObservableObject {
    static let shared = Battery()
    @Published var present = false
    @Published var percent = 0
    @Published var plugged = false
    @Published var charging = false
    @Published var minutes: Int?
    @Published var cycles: Int?
    @Published var health: Int?
    @Published var watts: Double?
    @Published var adapter: Int?
    @Published var devices: [Gadget] = []
    private var low = LowWatch(), clock: Timer?, reading = false, again = false
    private var reminded = false
    private var warned: Int?
    private var ready = false

    func start() {
        let cb: IOPowerSourceCallbackType = { _ in Battery.shared.update() }
        if let s = IOPSNotificationCreateRunLoopSource(cb, nil)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), s, .commonModes)
        }
        update(); ready = true; loadDevices()
        let t = Timer(timeInterval: 120, repeats: true) { _ in Battery.shared.loadDevices() }; t.tolerance = 20; RunLoop.main.add(t, forMode: .common); clock = t
    }
    /// Asks macOS how full each connected Bluetooth device is. One question at a time, off the main thread.
    func loadDevices() {
        guard Prefs.shared.showDevices else { devices = []; return }
        guard !reading else { again = true; return }; reading = true
        DispatchQueue.global(qos: .utility).async {
            let l = Bluetooth.gadgets()
            DispatchQueue.main.async { [self] in
                reading = false; if devices != l { devices = l }
                for g in low.check(l) where Prefs.shared.showPower { Activities.shared.present(.notice(g.symbol, g.name, "\(g.percent)% left", warn: true), for: 5) }
                if again { again = false; loadDevices() }
            }
        }
    }
    func update() {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for s in list {
            guard let d = IOPSGetPowerSourceDescription(blob, s)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0, mx = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let pct = mx > 0 ? cur * 100 / mx : 0
            let plug = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let chg = d[kIOPSIsChargingKey] as? Bool ?? false
            let mins = d[chg ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
            if ready && plug != plugged && Prefs.shared.showPower { Activities.shared.present(.power(charging: plug, percent: pct), for: 3) }
            if plug { warned = nil }
            else if ready && Prefs.shared.showPower, let lim = [10, 20].first(where: { pct <= $0 }), warned == nil || lim < warned! {
                warned = lim; Activities.shared.present(.lowBattery(pct), for: 5)
            }
            if !plug || pct < 80 { reminded = false }
            else if ready, chg, pct >= 80, !reminded, Prefs.shared.unplugReminder { reminded = true; Activities.shared.present(.charged(pct), for: 6) }
            present = true; percent = pct; plugged = plug; charging = chg
            minutes = (mins ?? -1) > 0 ? mins : nil
        }
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if svc != 0 {
            func num(_ k: String) -> Int? { IORegistryEntryCreateCFProperty(svc, k as CFString, nil, 0)?.takeRetainedValue() as? Int }
            cycles = num("CycleCount")
            if let full = num("AppleRawMaxCapacity"), let design = num("DesignCapacity"), design > 0 { health = min(100, full * 100 / design) }
            if let mv = num("Voltage"), let raw = IORegistryEntryCreateCFProperty(svc, "InstantAmperage" as CFString, nil, 0)?.takeRetainedValue() as? NSNumber { watts = Double(raw.int64Value) * Double(mv) / 1e6 }
            IOObjectRelease(svc)
        }
    }
}

extension Battery {
    var symbol: String { charging ? "battery.100percent.bolt" : percent > 87 ? "battery.100percent" : percent > 62 ? "battery.75percent" : percent > 37 ? "battery.50percent" : percent > 12 ? "battery.25percent" : "battery.0percent" }
    var tint: Color { charging ? Theme.accent : percent <= 20 ? Theme.flare : .white }
    var timeLeft: String? { minutes.map { $0 >= 60 ? "\($0 / 60)h \($0 % 60)m" : "\($0)m" } }
    var status: String { charging ? (timeLeft.map { "Full in \($0)" } ?? "Charging") : plugged ? "Plugged in" : (timeLeft.map { "\($0) left" } ?? "On battery") }
    func loadDetails() {
        update(); adapter = (IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any])?["Watts"] as? Int
        loadDevices()
    }
}

final class Bluetooth: NSObject {
    static let shared = Bluetooth()
    private var token: IOBluetoothUserNotification?, since = Date()
    private var watched: [String: IOBluetoothUserNotification] = [:], kinds: [String: EarKind] = [:]
    func start() {
        since = Date()
        token = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(connected(_:device:)))
    }
    @objc private func connected(_ n: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let id = device.addressString ?? UUID().uuidString
        watched[id] = device.register(forDisconnectNotification: self, selector: #selector(disconnected(_:device:)))
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { Battery.shared.loadDevices() }
        // macOS reports everything already connected at launch; only announce new ones.
        guard Prefs.shared.showDevices, Date().timeIntervalSince(since) > 4 else { return }
        let name = device.name ?? "Bluetooth device", sym = Self.symbol(name, device.deviceClassMajor), major = Int(device.deviceClassMajor), minor = Int(device.deviceClassMinor)
        let first = EarKind.bluetooth(name: name, major: major, minor: minor)
        Activities.shared.present(first.map { Transient.ears(name: name, $0, EarPower(), connected: true) } ?? .device(name: name, symbol: sym, battery: nil, connected: true), for: 4)
        // The battery and the product number arrive a moment later.
        DispatchQueue.global().asyncAfter(deadline: .now() + 1.5) {
            guard let r = Self.report(id) else { return }; let p = EarPower(r)
            func hex(_ k: String) -> Int? { (r[k] as? String).flatMap { Int($0.lowercased().replacingOccurrences(of: "0x", with: ""), radix: 16) } }
            if let k = EarKind.bluetooth(name: name, vendor: hex("device_vendorID"), product: hex("device_productID"), major: major, minor: minor) {
                DispatchQueue.main.async { self.kinds[id] = k }
                if p.lowest != nil || k != first { Activities.shared.present(.ears(name: name, k, p, connected: true), for: 4) }
            } else if let b = p.lowest { Activities.shared.present(.device(name: name, symbol: sym, battery: b, connected: true), for: 3.5) }
        }
    }
    @objc private func disconnected(_ n: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let id = device.addressString ?? "", kind = kinds.removeValue(forKey: id); n.unregister(); watched[id] = nil
        let gone = id.replacingOccurrences(of: "-", with: ":").uppercased(); Battery.shared.devices.removeAll { $0.id.uppercased() == gone }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { Battery.shared.loadDevices() }
        guard Prefs.shared.showDevices else { return }
        let name = device.name ?? "Bluetooth device"
        if let k = kind ?? EarKind.bluetooth(name: name, major: Int(device.deviceClassMajor), minor: Int(device.deviceClassMinor)) { Activities.shared.present(.ears(name: name, k, EarPower(), connected: false), for: 2.5) }
        else { Activities.shared.present(.device(name: name, symbol: Self.symbol(name, device.deviceClassMajor), battery: nil, connected: false), for: 2.5) }
    }
    static func symbol(_ name: String, _ major: BluetoothDeviceClassMajor) -> String {
        let n = name.lowercased()
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        if n.contains("beats") || n.contains("headphone") || n.contains("buds") { return "beats.headphones" }
        if n.contains("keyboard") { return "keyboard" }
        if n.contains("mouse") { return "magicmouse" }
        if n.contains("trackpad") { return "rectangle.and.hand.point.up.left" }
        if n.contains("controller") || n.contains("dualsense") || n.contains("xbox") { return "gamecontroller" }
        if major == 2 { return "iphone" }
        return major == 4 ? "headphones" : "dot.radiowaves.left.and.right"
    }
    private static func connected() -> [[String: Any]] {
        let r = run("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"])
        let j = try? JSONSerialization.jsonObject(with: r.out) as? [String: Any]
        return (j?["SPBluetoothDataType"] as? [[String: Any]])?.first?["device_connected"] as? [[String: Any]] ?? []
    }
    static func gadgets() -> [Gadget] { Gadget.read(connected()) { symbol($0, 0) } }
    /// What the system reports about one connected device.
    static func report(_ address: String) -> [String: Any]? {
        let want = address.replacingOccurrences(of: "-", with: ":").uppercased()
        for entry in connected() { for case let d as [String: Any] in entry.values where (d["device_address"] as? String)?.uppercased() == want { return d } }
        return nil
    }
}

/// Focus state lives in a file macOS protects, so this works only once Onset has Full Disk Access.
final class FocusWatcher {
    static let shared = FocusWatcher()
    private let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/DoNotDisturb/DB")
    private var last: String?, first = true, stamp: Date?
    func poll() {
        let f = dir.appendingPathComponent("Assertions.json")
        guard Prefs.shared.showFocus,
              let m = (try? FileManager.default.attributesOfItem(atPath: f.path))?[.modificationDate] as? Date, m != stamp,
              let d = try? Data(contentsOf: f) else { return }
        stamp = m
        let id = Self.activeMode(d)
        defer { last = id; first = false }
        guard !first, id != last, let show = id ?? last else { return }
        let (name, sym) = describe(show)
        Activities.shared.present(.focus(name: name, symbol: sym, on: id != nil), for: 2.6)
    }
    static func activeMode(_ d: Data) -> String? {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let s = (j["data"] as? [[String: Any]])?.first,
              let recs = s["storeAssertionRecords"] as? [[String: Any]] else { return nil }
        return (recs.last?["assertionDetails"] as? [String: Any])?["assertionDetailsModeIdentifier"] as? String
    }
    private func describe(_ id: String) -> (String, String) {
        if let d = try? Data(contentsOf: dir.appendingPathComponent("ModeConfigurations.json")),
           let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
           let c = (j["data"] as? [[String: Any]])?.first?["modeConfigurations"] as? [String: Any],
           let mode = (c[id] as? [String: Any])?["mode"] as? [String: Any], let n = mode["name"] as? String {
            return (n, mode["symbolImageName"] as? String ?? "moon.fill")
        }
        return ("Do Not Disturb", "moon.fill")
    }
}

final class CalendarStore: ObservableObject {
    static let shared = CalendarStore()
    struct Item: Identifiable, Equatable { let id: String, title: String, start: Date, end: Date, color: Color; var allDay = false, place = "", link: URL? = nil }
    @Published var items: [Item] = []
    @Published var authorized = false
    @Published var agenda: [Item] = []
    @Published var busy: Set<Date> = []
    private let store = EKEventStore()
    private var alerted = Set<String>(), loaded = Date.distantPast
    func start() {
        authorized = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in self?.reload() }
        reload()
    }
    func ask() {
        store.requestFullAccessToEvents { ok, _ in DispatchQueue.main.async {
            self.authorized = ok; self.reload()
            if !ok { openPrivacy("Privacy_Calendars") }
        } }
    }
    func reload() {
        guard authorized else { return }; loaded = Date()
        let now = Date(), end = Calendar.current.date(byAdding: .day, value: 2, to: Calendar.current.startOfDay(for: now))!
        items = store.events(matching: store.predicateForEvents(withStart: now, end: end, calendars: nil))
            .filter { !$0.isAllDay && $0.endDate > now }.sorted { $0.startDate < $1.startDate }.prefix(4)
            .map(Self.item)
    }
    private static func item(_ e: EKEvent) -> Item {
        let link = Meeting.link([e.url?.absoluteString, e.location, e.notes]), place = e.location ?? ""
        return Item(id: (e.eventIdentifier ?? "") + "\(e.startDate.timeIntervalSince1970)", title: e.title ?? "Untitled event", start: e.startDate, end: e.endDate,
                    color: Color(cgColor: e.calendar?.cgColor ?? NSColor.systemBlue.cgColor), allDay: e.isAllDay, place: place.contains("://") ? "" : place.replacingOccurrences(of: "\n", with: " "), link: link)
    }
    /// Loads one day's events, and which days of the month have any.
    func load(day: Date, month: Date) {
        guard authorized else { return }
        let c = Calendar.current, d = c.startOfDay(for: day), days = Month.days(month, c)
        guard let next = c.date(byAdding: .day, value: 1, to: d), let from = days.first, let to = days.last.flatMap({ c.date(byAdding: .day, value: 1, to: $0) }) else { return }
        agenda = store.events(matching: store.predicateForEvents(withStart: d, end: next, calendars: nil)).sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }.prefix(30).map(Self.item)
        busy = store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: nil)).reduce(into: Set<Date>()) { $0.formUnion(Month.covered($1.startDate, $1.endDate, from, to, c)) }
    }
    func tick() {
        guard authorized, Prefs.shared.showCalendar else { return }
        if items.contains(where: { $0.end < Date() }) || Date().timeIntervalSince(loaded) > 900 { reload() } // later events come into range as time passes
        for i in items {
            let s = i.start.timeIntervalSinceNow
            if s > 0, s <= Double(max(1, Tools.shared.monitor.eventLead)) * 60, alerted.insert(i.id).inserted {
                Activities.shared.present(.event(title: i.title, minutes: max(1, Int((s / 60).rounded()))), for: 6)
            }
        }
    }
}

func openPrivacy(_ pane: String) {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
}
