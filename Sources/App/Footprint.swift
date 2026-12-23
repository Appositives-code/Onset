import AppKit

/// Keeps Onset light: measures the memory macOS counts against the app, and gives back what is only needed while something is open.
enum Footprint {
    /// The most Onset may hold once nothing is open, in megabytes. The checks fail above it.
    static let limit = 200.0
    /// The same number Activity Monitor shows, in megabytes.
    static var now: Double {
        var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &i) { p in p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return r == KERN_SUCCESS ? Double(i.phys_footprint) / 1_048_576 : 0
    }
    private static var pressure: DispatchSourceMemoryPressure?
    /// Lets go early when the Mac itself runs short.
    static func start() {
        let s = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        s.setEventHandler { release() }; s.resume(); pressure = s
    }
    static func release() { Launcher.shared.letGo(); MainWindow.shared.letGo(); trim() }
    static func trim() { DispatchQueue.global(qos: .utility).async { _ = malloc_zone_pressure_relief(nil, 0) } }
}

extension NSImage {
    /// A copy with one bitmap no larger than this many pixels, instead of every size the original carries.
    func compact(_ side: Int) -> NSImage {
        guard size.width > 0, size.height > 0 else { return self }
        let k = CGFloat(side) / max(size.width, size.height), w = max(1, Int((size.width * k).rounded())), h = max(1, Int((size.height * k).rounded()))
        var box = CGRect(x: 0, y: 0, width: w, height: h)
        guard let i = cgImage(forProposedRect: &box, context: nil, hints: nil),
              let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return self }
        c.interpolationQuality = .high; c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c.makeImage().map { NSImage(cgImage: $0, size: size) } ?? self
    }
}
