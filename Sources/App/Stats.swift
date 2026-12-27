import AppKit
import Darwin
import IOKit
import SwiftUI

extension View {
    /// For a page that lists the busiest apps or every sensor.
    func readsClosely() -> some View { onAppear { Stats.shared.lookers += 1 }.onDisappear { Stats.shared.lookers = max(0, Stats.shared.lookers - 1) } }
}

struct Proc: Identifiable, Equatable { let id: Int32, name: String, cpu: Double, memory: Int64, mine: Bool }

final class Stats: ObservableObject {
    static let shared = Stats()
    @Published var cpu = 0.0
    @Published var cores: [Double] = []
    @Published var gpu: Double?
    @Published var memUsed: Int64 = 0
    @Published var memPressure = 0.0
    /// Bytes since Onset opened.
    private(set) var sumIn: Int64 = 0, sumOut: Int64 = 0
    @Published var netIn = 0.0
    @Published var netOut = 0.0
    @Published var diskFree: Int64 = 0
    @Published var diskTotal: Int64 = 0
    @Published var sensors: [Sensor] = []
    @Published var cpuTemp: Double?
    @Published var gpuTemp: Double?
    @Published var fans: [Fan] = []
    @Published var watts: Double?
    @Published var procs: [Proc] = []
    @Published var cpuHistory: [Double] = []
    @Published var tempHistory: [Double] = []
    @Published var speedLimit = 100
    let memTotal = Int64(ProcessInfo.processInfo.physicalMemory)
    /// Views that show detail raise this, so the app does little work otherwise.
    var watchers = 0 { didSet { if oldValue == 0, watchers > 0, let t = timer { t.schedule(deadline: .now() + 0.6, repeating: 2, leeway: .milliseconds(300)) } } } // once the island has finished opening
    /// Raised by the pages that list the busiest apps or every sensor. Both take real work, so nobody else gets them.
    var lookers = 0
    private var diskAt = Date.distantPast, procsAt = Date.distantPast
    private let q = DispatchQueue(label: "app.cove.stats", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var prev: [[UInt32]] = [], prevNet: (UInt64, UInt64, Date)?
    private var tickCount = 0, hotSince: Date?, lastHeat = Date.distantPast

    func start() {
        let t = DispatchSource.makeTimerSource(queue: q)
        t.schedule(deadline: .now(), repeating: 2, leeway: .milliseconds(300))
        t.setEventHandler { [weak self] in self?.sample() }
        t.resume(); timer = t
    }
    func sample() {
        let detail = watchers > 0, close = lookers > 0 && detail, now = Date(); tickCount += 1
        guard detail || tickCount % 2 == 1 else { return }
        let full = close || tickCount == 1, c = readCPU(), s = SMC.shared.read(all: full), g = readGPU(), m = readMemory(), n = readNet()
        var p: [Proc]?; if close, now.timeIntervalSince(procsAt) > 5 { procsAt = now; p = readProcs() }
        // macOS goes through every cache on the disk to answer this, so it is asked rarely.
        var vals: URLResourceValues?; if now.timeIntervalSince(diskAt) > (detail ? 600 : 7200) { diskAt = now; vals = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]) }
        let limit = readLimit()
        DispatchQueue.main.async { [self] in
            cpu = c.0; cores = c.1; gpu = g; memUsed = m.0; memPressure = m.1; netIn = n.0; netOut = n.1
            if !s.sensors.isEmpty { sensors = s.sensors }; cpuTemp = s.cpu; gpuTemp = s.gpu; fans = s.fans; watts = s.watts
            if let p { procs = p }
            if let v = vals { diskFree = v.volumeAvailableCapacityForImportantUsage ?? 0; diskTotal = Int64(v.volumeTotalCapacity ?? 0) }
            speedLimit = limit
            cpuHistory = Array((cpuHistory + [c.0]).suffix(60))
            if let t = s.cpu { tempHistory = Array((tempHistory + [t]).suffix(60)); heat(t) }
            FocusWatcher.shared.poll(); CalendarStore.shared.tick();
        }
    }
    private func heat(_ t: Double) {
        guard Prefs.shared.heatAlerts else { return }
        if t < 95 { hotSince = nil; return }
        if hotSince == nil { hotSince = Date() }
        if Date().timeIntervalSince(hotSince!) > 20, Date().timeIntervalSince(lastHeat) > 600 {
            lastHeat = Date(); Activities.shared.present(.heat(t), for: 5)
        }
    }
    private func readCPU() -> (Double, [Double]) {
        var n: natural_t = 0, info: processor_info_array_t?, cnt: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &n, &info, &cnt) == KERN_SUCCESS, let info else { return (0, []) }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(cnt) * vm_size_t(MemoryLayout<integer_t>.stride)) }
        let now = (0..<Int(n)).map { i in (0..<4).map { UInt32(bitPattern: info[i * 4 + $0]) } }
        defer { prev = now }
        guard prev.count == now.count else { return (0, now.map { _ in 0 }) }
        var busyAll = 0.0, all = 0.0
        let per = zip(prev, now).map { a, b -> Double in
            let d = zip(a, b).map { Double($1 &- $0) }, tot = d.reduce(0, +), busy = tot - d[Int(CPU_STATE_IDLE)]
            busyAll += busy; all += tot; return tot > 0 ? busy / tot : 0
        }
        return (all > 0 ? busyAll / all : 0, per)
    }
    private func readGPU() -> Double? {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &it) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(it) }
        var best: Double?
        while case let s = IOIteratorNext(it), s != 0 {
            if let d = IORegistryEntryCreateCFProperty(s, "PerformanceStatistics" as CFString, nil, 0)?.takeRetainedValue() as? [String: Any],
               let u = (d["Device Utilization %"] ?? d["GPU Activity(%)"]) as? Int { best = max(best ?? 0, Double(u) / 100) }
            IOObjectRelease(s)
        }
        return best
    }
    private func readMemory() -> (Int64, Double) {
        var v = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &v) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n) } }
        guard r == KERN_SUCCESS else { return (0, 0) }
        let page = Int64(vm_kernel_page_size)
        let app = Int64(v.internal_page_count) - Int64(v.purgeable_count)
        let used = (max(0, app) + Int64(v.wire_count) + Int64(v.compressor_page_count)) * page
        return (used, Double(used) / Double(memTotal))
    }
    private func readNet() -> (Double, Double) {
        var p: UnsafeMutablePointer<ifaddrs>?; guard getifaddrs(&p) == 0 else { return (0, 0) }
        defer { freeifaddrs(p) }
        var i: UInt64 = 0, o: UInt64 = 0, c = p
        while let a = c {
            let name = String(cString: a.pointee.ifa_name)
            if name.hasPrefix("en"), let ad = a.pointee.ifa_addr, ad.pointee.sa_family == UInt8(AF_LINK), let d = a.pointee.ifa_data {
                let x = d.assumingMemoryBound(to: if_data.self).pointee; i += UInt64(x.ifi_ibytes); o += UInt64(x.ifi_obytes)
            }
            c = a.pointee.ifa_next
        }
        defer { prevNet = (i, o, Date()) }
        guard let q = prevNet, i >= q.0, o >= q.1 else { return (0, 0) }
        sumIn += Int64(i - q.0); sumOut += Int64(o - q.1)
        let dt = max(0.1, Date().timeIntervalSince(q.2))
        return (Double(i - q.0) / dt, Double(o - q.1) / dt)
    }
    private func readProcs() -> [Proc] {
        let r = run("/bin/ps", ["-Aceo", "pid=,uid=,pcpu=,rss=,comm=", "-r"]), me = Int(getuid())
        return (String(data: r.out, encoding: .utf8) ?? "").split(separator: "\n").prefix(8).compactMap { l in
            let f = l.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true)
            guard f.count == 5, let pid = Int32(f[0]), let uid = Int(f[1]) else { return nil }
            return Proc(id: pid, name: f[4].trimmingCharacters(in: .whitespaces), cpu: Double(f[2].replacingOccurrences(of: ",", with: ".")) ?? 0, memory: (Int64(f[3]) ?? 0) * 1024, mine: uid == me)
        }
    }
    /// How far macOS is holding the processor back because of heat (100 means not at all).
    private func readLimit() -> Int {
        var d: Unmanaged<CFDictionary>?
        guard IOPMCopyCPUPowerStatus(&d) == kIOReturnSuccess, let x = d?.takeRetainedValue() as? [String: Any] else { return 100 }
        return x["CPU_Speed_Limit"] as? Int ?? 100
    }
}
