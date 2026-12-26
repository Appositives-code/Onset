import AppKit
import CoreAudio
import SceneKit
import SwiftUI

/// How the notch greets headphones.
enum EarStyle: String, Codable, CaseIterable, Identifiable {
    case mini, card, icon
    var id: String { rawValue }
    var title: String { ["mini": "Small 3D model", "card": "Large 3D card", "icon": "Icon and name"][rawValue]! }
}
/// Notices headphones on a cable. Bluetooth ones are announced by `Bluetooth`.
final class Cords {
    static let shared = Cords()
    private var last: String?, asked = false, heard: Set<AudioObjectID> = []
    private static let socket: UInt32 = 0x6864_706E // 'hdpn'

    func start() {
        last = Self.now()?.name
        listen(Audio.system, kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal); watchSockets()
    }
    private func listen(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) {
        var a = Audio.addr(s, scope); guard AudioObjectHasProperty(o, &a) else { return }
        AudioObjectAddPropertyListenerBlock(o, &a, .main) { [weak self] _, _ in self?.soon() }
    }
    /// On Intel Macs the socket is a setting of the built-in speakers, so that is watched as well.
    private func watchSockets() {
        for d in Audio.devices(input: false) where d.transport == kAudioDeviceTransportTypeBuiltIn && !heard.contains(d.id) { heard.insert(d.id); listen(d.id, kAudioDevicePropertyDataSource, kAudioDevicePropertyScopeOutput) }
    }
    /// Several changes arrive together when something is plugged in.
    private func soon() {
        guard !asked else { return }; asked = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.asked = false; self?.look() }
    }
    private func look() {
        watchSockets(); let n = Self.now(); defer { last = n?.name }
        guard n?.name != last, Prefs.shared.showDevices else { return }
        if let n { Activities.shared.present(.ears(name: n.name, n.kind, EarPower(), connected: true), for: 4) }
    }
    static func now() -> (name: String, kind: EarKind)? {
        for d in Audio.devices(input: false) {
            let plug = d.transport == kAudioDeviceTransportTypeBuiltIn && (Audio.number(d.id, kAudioDevicePropertyDataSource, kAudioDevicePropertyScopeOutput) == socket || d.name.lowercased().contains("headphone"))
            guard plug || d.transport == kAudioDeviceTransportTypeUSB, let k = EarKind.wired(name: d.name, jack: plug) else { continue }
            return (plug ? k.title : d.name, k)
        }
        return nil
    }
}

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
struct EarSpin: NSViewRepresentable {
    let kind: EarKind
    final class Keeper { var kind: EarKind? }
    private static var spare: [SCNView] = []
    func makeCoordinator() -> Keeper { Keeper() }
    func makeNSView(context: Context) -> SCNView {
        // SceneKit keeps a renderer for every view it has ever made, so finished views are used again.
        if let v = Self.spare.popLast() { fill(v, context); return v }
        let v = SCNView(frame: .zero); v.backgroundColor = .clear; v.antialiasingMode = .multisampling4X; v.allowsCameraControl = false; v.preferredFramesPerSecond = 60; v.setAccessibilityElement(false)
        fill(v, context); return v
    }
    func updateNSView(_ v: SCNView, context: Context) { fill(v, context) }
    private func fill(_ v: SCNView, _ c: Context) {
        guard c.coordinator.kind != kind else { return }; c.coordinator.kind = kind; let k = kind, spin = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, keeper = c.coordinator
        DispatchQueue.global(qos: .userInitiated).async { let s = EarScene.scene(k, spin: spin); SCNTransaction.flush(); DispatchQueue.main.async { guard keeper.kind == k else { return }; v.scene = s; v.isPlaying = spin } }
    }
    /// Stops drawing as soon as the alert is gone.
    static func dismantleNSView(_ v: SCNView, coordinator: Keeper) { coordinator.kind = nil; v.isPlaying = false; v.scene = nil; if spare.count < 2 { spare.append(v) } }
}

/// A small ring that fills with the battery.
struct EarRing: View {
    let value: Int, size: CGFloat; var words = true
    private var tint: Color { value <= 20 ? Theme.flare : Theme.accent }
    var body: some View {
        ZStack {
            Circle().stroke(Theme.ink.opacity(0.16), lineWidth: size * 0.11)
            Circle().trim(from: 0, to: CGFloat(value) / 100).stroke(tint, style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round)).rotationEffect(.degrees(-90))
            if words { Text("\(value)").font(.system(size: size * 0.36, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.ink) }
        }.frame(width: size, height: size).accessibilityElement(children: .ignore).accessibilityLabel("\(value) percent")
    }
}
/// The large greeting: the model, the name, and how full each side is.
struct EarCard: View {
    let name: String, kind: EarKind, power: EarPower, on: Bool
    var body: some View {
        HStack(spacing: 11) {
            EarSpin(kind: kind).frame(width: 60, height: 60).opacity(on ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Text(on ? "Connected" : "Disconnected").font(.system(size: 11.5)).foregroundStyle(Theme.dim)
            }
            Spacer(minLength: 2)
            if on { HStack(spacing: 8) { if let l = power.left { part("L", l) }; if let r = power.right { part("R", r) }; if let m = power.main, power.left == nil, power.right == nil { part("", m) }; if let b = power.box { part("Case", b) } } }
        }.frame(height: 68).accessibilityElement(children: .combine)
    }
    private func part(_ t: String, _ v: Int) -> some View { VStack(spacing: 3) { EarRing(value: v, size: 30); if !t.isEmpty { Text(t).font(.system(size: 9.5, weight: .medium)).foregroundStyle(Theme.dim).fixedSize() } }.fixedSize() }
}
