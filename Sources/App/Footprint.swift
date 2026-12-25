import Accelerate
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
    /// The colors of a picture and nothing else: a small, deeply blurred copy that can be stretched over a whole screen.
    func soft() -> NSImage {
        let n = compact(64); guard let i = n.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return n }
        let w = i.width, h = i.height, row = w * 4; var a = [UInt8](repeating: 0, count: row * h), b = a
        return a.withUnsafeMutableBytes { p -> NSImage in b.withUnsafeMutableBytes { q -> NSImage in
            guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: row, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return n }
            c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
            var x = vImage_Buffer(data: p.baseAddress, height: UInt(h), width: UInt(w), rowBytes: row), y = vImage_Buffer(data: q.baseAddress, height: UInt(h), width: UInt(w), rowBytes: row)
            // Averaging twice there and back comes out like a smooth lens blur.
            for _ in 0..<2 { vImageBoxConvolve_ARGB8888(&x, &y, nil, 0, 0, 19, 19, nil, vImage_Flags(kvImageEdgeExtend)); vImageBoxConvolve_ARGB8888(&y, &x, nil, 0, 0, 19, 19, nil, vImage_Flags(kvImageEdgeExtend)) }
            return c.makeImage().map { NSImage(cgImage: $0, size: size) } ?? n
        } }
    }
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
