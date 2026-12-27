import AppKit
import ImageIO
import SceneKit

// Draws the turning headphones for the app, one full turn on one sheet each. Run `bash Sources/Ears/draw.sh` after changing a shape.
/// The spinning models. Each is sculpted once, away from the main thread, and kept as plain numbers.
/// Every scene gets its own SceneKit geometry: each view draws on its own thread, and two that share a mesh can prepare it at the same moment and crash.
enum EarScene {
    private static let lock = NSLock()
    private static var made: [EarKind: [EarPart]] = [:]
    static let turn = 4.2

    private static func paint(_ f: EarPart.Finish) -> SCNMaterial {
        let m = SCNMaterial(); m.lightingModel = .physicallyBased
        func set(_ c: Int, _ rough: Double, _ metal: Double) { m.diffuse.contents = NSColor(srgbRed: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255, blue: CGFloat(c & 255) / 255, alpha: 1); m.roughness.contents = NSNumber(value: rough); m.metalness.contents = NSNumber(value: metal) }
        switch f { case .shell: set(0xf5f5f5, 0.24, 0); case .dark: set(0x141414, 0.55, 0); case .metal: set(0xc9c9c9, 0.22, 1); case .cushion: set(0x343434, 0.85, 0) }
        return m
    }
    static func model(_ k: EarKind) -> SCNNode {
        lock.lock(); let parts = made[k] ?? EarModel.build(k); made[k] = parts; lock.unlock()
        let n = SCNNode()
        for p in parts {
            let v = p.mesh.points.map { SCNVector3(CGFloat($0.x), CGFloat($0.y), CGFloat($0.z)) }, w = p.mesh.normals.map { SCNVector3(CGFloat($0.x), CGFloat($0.y), CGFloat($0.z)) }
            let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(normals: w)], elements: [SCNGeometryElement(indices: p.mesh.faces, primitiveType: .triangles)])
            g.materials = [paint(p.finish)]; n.addChildNode(SCNNode(geometry: g))
        }
        let (a, b) = n.boundingBox; n.position = SCNVector3(-(a.x + b.x) / 2, -(a.y + b.y) / 2, -(a.z + b.z) / 2)
        return n
    }
    /// A small studio: a bright ceiling and two soft panels for the plastic to reflect.
    private static let studio: CGImage? = {
        let w = 256, h = 128
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let g = CGGradient(colorsSpace: nil, colors: [CGColor(gray: 0.16, alpha: 1), CGColor(gray: 0.42, alpha: 1), CGColor(gray: 0.95, alpha: 1)] as CFArray, locations: [0, 0.5, 1]) else { return nil }
        c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(CGRect(x: 30, y: 56, width: 44, height: 50)); c.fill(CGRect(x: 170, y: 62, width: 26, height: 40)); return c.makeImage()
    }()
    static func scene(_ k: EarKind, spin: Bool) -> SCNScene {
        let s = SCNScene(); s.background.contents = NSColor.clear; s.lightingEnvironment.contents = studio; s.lightingEnvironment.intensity = 1.5
        let turner = SCNNode(); turner.addChildNode(model(k)); s.rootNode.addChildNode(turner)
        // The angle follows the clock, so a second alert carries on where the first one was.
        turner.eulerAngles.y = spin ? CGFloat(CACurrentMediaTime().truncatingRemainder(dividingBy: turn) / turn) * 2 * .pi : 0.45
        if spin {
            turner.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: turn)))
            turner.scale = SCNVector3(0.3, 0.3, 0.3); let grow = SCNAction.scale(to: 1, duration: 0.45); grow.timingMode = .easeOut; turner.runAction(grow)
        }
        let eye = SCNNode(), cam = SCNCamera(); cam.usesOrthographicProjection = true; cam.orthographicScale = 1.16; cam.zNear = 0.1; cam.zFar = 20; eye.camera = cam; eye.position = SCNVector3(0, 0.55, 6); eye.look(at: SCNVector3(0, 0, 0)); s.rootNode.addChildNode(eye)
        func light(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat, _ i: CGFloat, _ c: NSColor) { let l = SCNLight(); l.type = .directional; l.intensity = i; l.color = c; let n = SCNNode(); n.light = l; n.position = SCNVector3(x, y, z); n.look(at: SCNVector3(0, 0, 0)); s.rootNode.addChildNode(n) }
        light(2, 3, 4, 520, .white); light(-3, 1, -3, 620, NSColor(srgbRed: 0.72, green: 0.72, blue: 0.72, alpha: 1))
        return s
    }
}

let across = 10, down = 9, cell = 180, out = URL(fileURLWithPath: CommandLine.arguments[1])
for k in EarKind.allCases {
    let s = EarScene.scene(k, spin: false), r = SCNRenderer(device: MTLCreateSystemDefaultDevice()!, options: nil), turner = s.rootNode.childNodes[0]; r.scene = s; r.pointOfView = s.rootNode.childNodes { n, _ in n.camera != nil }.first
    let c = CGContext(data: nil, width: across * cell, height: down * cell, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!; c.interpolationQuality = .high
    for i in 0..<across * down { autoreleasepool {
        turner.eulerAngles.y = CGFloat(i) / CGFloat(across * down) * 2 * .pi
        let p = r.snapshot(atTime: 0, with: CGSize(width: cell * 2, height: cell * 2), antialiasingMode: .multisampling4X).cgImage(forProposedRect: nil, context: nil, hints: nil)!
        c.draw(p, in: CGRect(x: i % across * cell, y: (down - 1 - i / across) * cell, width: cell, height: cell))
    } }
    // It is all white and grey, and a grey PNG is unpacked in a few hundredths of a second. A HEIC with clear parts takes seconds.
    let i = c.makeImage()!, w = i.width, h = i.height; var px = [UInt8](repeating: 0, count: w * h * 4), g = [UInt8](repeating: 0, count: w * h * 2)
    let f = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!; f.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
    for n in 0..<w * h { let a = Int(px[n * 4 + 3]), v = Int(px[n * 4 + 1]); g[n * 2] = a == 0 ? 0 : UInt8(min(255, v * 255 / a)); g[n * 2 + 1] = UInt8(a) }
    let grey = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 16, bytesPerRow: w * 2, space: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: CGDataProvider(data: Data(g) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    let d = CGImageDestinationCreateWithURL(out.appendingPathComponent("Ears-\(k.rawValue).png") as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(d, grey, nil); print(k, CGImageDestinationFinalize(d))
}
