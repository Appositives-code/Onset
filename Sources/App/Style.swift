import AppKit
import SwiftUI

/// A color that can be saved.
struct RGB: Codable, Equatable, Hashable {
    var r, g, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    init(hex: Int) { self.init(Double(hex >> 16 & 255) / 255, Double(hex >> 8 & 255) / 255, Double(hex & 255) / 255) }
    init(_ c: Color) { let n = NSColor(c).usingColorSpace(.sRGB) ?? .black; self.init(Double(n.redComponent), Double(n.greenComponent), Double(n.blueComponent)) }
    static let black = RGB(0, 0, 0), white = RGB(1, 1, 1)
    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
    var ns: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
    /// How bright the color looks, from 0 to 1.
    var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
    func mixed(with o: RGB, _ k: Double) -> RGB { RGB(r + (o.r - r) * k, g + (o.g - g) * k, b + (o.b - b) * k) }
    var gray: RGB { RGB(luminance, luminance, luminance) }
    /// White, black or a gray.
    var plain: Bool { max(r, g, b) - min(r, g, b) < 0.08 }
    /// The same color, dark enough to read on white.
    var deep: RGB { let l = luminance; return l > 0.38 ? mixed(with: .black, 1 - 0.38 / l) : self }
}

/// Reads and writes groups of settings. Settings added in later versions take their defaults, so old saves keep working.
enum Saved {
    static func write<T: Encodable>(_ v: T, _ key: String, _ d: UserDefaults) { if let j = try? JSONEncoder().encode(v) { d.set(j, forKey: key) } }
    static func read<T: Codable>(_ key: String, _ base: T, _ d: UserDefaults) -> T { d.data(forKey: key).map { merge($0, base) } ?? base }
    private static func blend(_ base: Any?, _ saved: Any) -> Any { guard let b = base as? [String: Any], let s = saved as? [String: Any] else { return saved }; return b.merging(s) { blend($0, $1) } }
    static func merge<T: Codable>(_ saved: Data, _ base: T) -> T {
        guard let b = try? JSONEncoder().encode(base), var o = try? JSONSerialization.jsonObject(with: b) as? [String: Any],
              let s = try? JSONSerialization.jsonObject(with: saved) as? [String: Any] else { return base }
        for (k, v) in s {
            // One unreadable setting falls back to its default without losing the rest. A group saved before it gained a setting keeps what it had.
            for w in [v, blend(o[k], v)] { var t = o; t[k] = w; if let j = try? JSONSerialization.data(withJSONObject: t), (try? JSONDecoder().decode(T.self, from: j)) != nil { o = t; break } }
        }
        return (try? JSONSerialization.data(withJSONObject: o)).flatMap { try? JSONDecoder().decode(T.self, from: $0) } ?? base
    }
}

/// What a surface is made of.
struct Skin: Codable, Equatable {
    enum Finish: String, Codable, CaseIterable, Identifiable {
        case system, solid, gradient, moonlight, clear, frosted
        var id: String { rawValue }
        var title: String { ["system": "Wallpaper", "solid": "Solid", "gradient": "Gradient", "moonlight": "Moonlight", "clear": "Clear glass", "frosted": "Frosted glass"][rawValue]! }
        var glass: Bool { self == .clear || self == .frosted }
    }
    var finish: Finish
    var top = RGB.black, bottom = RGB(hex: 0x272727)
    /// Direction of the gradient in degrees. Zero runs from top to bottom.
    var angle = 0.0
    /// How much color sits on top of glass.
    var tint = 0.35
    /// A light surface with dark text. Missing from older settings, which were all dark.
    var light: Bool?
    var pale: Bool { light == true }
    init(_ f: Finish, _ top: RGB = .black, _ bottom: RGB = RGB(hex: 0x272727), angle: Double = 0, tint: Double = 0.35, light: Bool? = nil) { finish = f; self.top = top; self.bottom = bottom; self.angle = angle; self.tint = tint; self.light = light }
    var points: (UnitPoint, UnitPoint) {
        let a = angle * .pi / 180, x = sin(a) / 2, y = cos(a) / 2
        return (UnitPoint(x: 0.5 - x, y: 0.5 - y), UnitPoint(x: 0.5 + x, y: 0.5 + y))
    }
    var gradient: LinearGradient { LinearGradient(colors: [top.color, bottom.color], startPoint: points.0, endPoint: points.1) }
    /// How much black, or white on a light surface, it takes for the text to stay readable.
    var scrim: Double {
        if pale {
            switch finish {
            case .system: return 0
            case .solid: return max(0, min(0.8, (0.8 - top.luminance) * 1.15))
            case .gradient, .moonlight: return max(0, min(0.8, (0.8 - min(top.luminance, bottom.luminance)) * 1.15))
            case .clear: return 0.5
            case .frosted: return 0.4
            }
        }
        switch finish {
        case .system: return 0
        case .solid: return max(0, min(0.65, (top.luminance - 0.3) * 1.1))
        case .gradient, .moonlight: return max(0, min(0.65, (max(top.luminance, bottom.luminance) - 0.3) * 1.1))
        case .clear: return 0.28
        case .frosted: return 0.12
        }
    }
    /// The default: near black into a dark gray.
    static let dusk = Skin(.gradient, RGB(hex: 0x0f0f0f), RGB(hex: 0x474747)), duskDown = Skin(.gradient, RGB(hex: 0x474747), RGB(hex: 0x0f0f0f))
    /// The colored pairs Onset offered before 3.0.6. One of them turns gray; a color somebody mixed themselves stays.
    private static let old: Set<[RGB]> = Set([(0x000000, 0x0b2a5c), (0x05070b, 0x16407f), (0x141a2b, 0x04060c), (0x0a0a12, 0x2b1d5c), (0x0c0706, 0x6a2413), (0x050a08, 0x0f4a38), (0x0b0c0e, 0x3a3f47), (0xe3efff, 0xfff0dc), (0xffffff, 0xdfeaf8), (0xf7f6f3, 0x0b2a5c)].flatMap { [[RGB(hex: $0.0), RGB(hex: $0.1)], [RGB(hex: $0.1), RGB(hex: $0.0)]] })
    var warmed: Skin {
        guard Self.old.contains([top, bottom]) else { return self }
        var s = self; let blue = [RGB(hex: 0x05070b), RGB(hex: 0x16407f)]
        if [top, bottom] == blue { s.top = Self.dusk.top; s.bottom = Self.dusk.bottom } else if [bottom, top] == blue { s.top = Self.dusk.bottom; s.bottom = Self.dusk.top } else { s.top = top.gray; s.bottom = bottom.gray }
        return s
    }
    static let moonlight = Skin(.moonlight, RGB(hex: 0x1b1b1b), RGB(hex: 0x060606))
    static let presets: [(String, Skin)] = [
        ("Black", Skin(.solid)), ("Dusk", dusk), ("Moonlight", moonlight), ("Graphite", Skin(.gradient, RGB(hex: 0x0c0c0c), RGB(hex: 0x2b2b2b))), ("Silver", Skin(.gradient, RGB(hex: 0x2b2b2b), RGB(hex: 0x6e6e6e))),
        ("Clear", Skin(.clear, tint: 0.1)), ("Frost", Skin(.frosted, tint: 0.3))]
    /// Light surfaces, for the open notch.
    static let pales: [(String, Skin)] = [
        ("Paper", Skin(.solid, RGB(hex: 0xf6f6f6), light: true)), ("Daylight", Skin(.gradient, RGB(hex: 0xe6e6e6), RGB(hex: 0xffffff), light: true)), ("Haze", Skin(.frosted, RGB(hex: 0xffffff), RGB(hex: 0xe8e8e8), tint: 0.35, light: true))]
}

/// Real glass from macOS 26 when it is there, and the closest system material before that.
struct Glass: NSViewRepresentable {
    let clear: Bool; var corner: CGFloat = 0, light = false
    static let native = NSClassFromString("NSGlassEffectView") as? NSView.Type
    func makeNSView(context: Context) -> NSView {
        let host = NSView()
        let v: NSView
        if let t = Self.native { v = t.init(frame: .zero) } else {
            let e = NSVisualEffectView(); e.blendingMode = .behindWindow; e.state = .active; v = e
        }
        v.autoresizingMask = [.width, .height]; v.frame = host.bounds; host.addSubview(v); return host
    }
    func updateNSView(_ host: NSView, context: Context) {
        guard let v = host.subviews.first else { return }
        let want: NSAppearance.Name = light ? .aqua : .darkAqua; if host.appearance?.name != want { host.appearance = NSAppearance(named: want) }
        if let e = v as? NSVisualEffectView { e.material = clear ? .fullScreenUI : .hudWindow; e.alphaValue = clear ? 0.6 : 1; return }
        if v.responds(to: NSSelectorFromString("setStyle:")) { v.setValue(clear ? 1 : 0, forKey: "style") }
        if v.responds(to: NSSelectorFromString("setCornerRadius:")) { v.setValue(corner, forKey: "cornerRadius") }
    }
}

/// Glass for something as large as a window. macOS's own glass works everything under it out again, in full detail, for every picture of a moving wallpaper, which kept the graphics chip busy at 70 to 90%.
/// This one looks at what is behind it in a quarter of the detail, or half where it stays nearly sharp. Behind a blur nobody can tell, and it costs a fraction.
struct Veneer: View {
    let clear: Bool; var corner: CGFloat = 0, light = false
    static let detail = ProcessInfo.processInfo.environment["ONSET_PANE"].flatMap(Double.init)
    var body: some View {
        if Haze.ready, Self.detail != 0 { ZStack { Haze(round: corner, radius: clear ? 3 : 24, scale: Self.detail ?? (clear ? 0.5 : 0.25)); if !clear { (light ? Color.white.opacity(0.5) : Color(white: 0.14).opacity(0.55)) } } } else { Glass(clear: clear, corner: corner, light: light) }
    }
}
/// Moonlight: a soft glow from above, a faint halo and a few still stars.
struct Moonlight: View {
    /// Places across the width and height, and how bright each star is.
    static let stars: [(Double, Double, Double)] = [(0.06, 0.62, 0.5), (0.13, 0.86, 0.3), (0.24, 0.74, 0.65), (0.35, 0.9, 0.35), (0.47, 0.58, 0.3), (0.55, 0.88, 0.6), (0.66, 0.7, 0.35), (0.93, 0.8, 0.55), (0.97, 0.52, 0.3)]
    var body: some View {
        GeometryReader { g in
            let s = g.size, silver = Color(red: 0.86, green: 0.86, blue: 0.86), r: CGFloat = max(s.width * 0.5, 60)
            RadialGradient(stops: [.init(color: silver.opacity(0.42), location: 0), .init(color: silver.opacity(0.15), location: 0.3), .init(color: silver.opacity(0), location: 1)], center: UnitPoint(x: 0.8, y: -0.12), startRadius: 0, endRadius: r)
            if s.height > 90 {
                ForEach(0..<Self.stars.count, id: \.self) { i in let t = Self.stars[i]
                    Circle().fill(silver.opacity(t.2)).frame(width: 1.6, height: 1.6).position(x: s.width * t.0, y: s.height * t.1) }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
/// The light that clear glass catches on its surface.
struct Sheen: View {
    var body: some View {
        ZStack {
            LinearGradient(stops: [.init(color: .white.opacity(0.20), location: 0), .init(color: .white.opacity(0.03), location: 0.38), .init(color: .white.opacity(0), location: 0.7), .init(color: .white.opacity(0.09), location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
extension Skin {
    /// The bright edge that glass and moonlight have by themselves.
    var rim: LinearGradient? {
        if pale { return LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.18)], startPoint: .top, endPoint: .bottom) }
        switch finish {
        case .clear: return LinearGradient(stops: [.init(color: .white.opacity(0.65), location: 0), .init(color: .white.opacity(0.12), location: 0.45), .init(color: .white.opacity(0.45), location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .moonlight: let c = Color(red: 0.86, green: 0.86, blue: 0.86); return LinearGradient(stops: [.init(color: c.opacity(0.10), location: 0), .init(color: c.opacity(0.22), location: 0.5), .init(color: c.opacity(0.7), location: 1)], startPoint: .leading, endPoint: .trailing)
        default: return nil
        }
    }
}

/// Paints a skin. The caller clips it to the shape it needs.
struct SkinFill: View {
    let skin: Skin; var corner: CGFloat = 0
    var body: some View {
        ZStack {
            switch skin.finish {
            case .system: Color(nsColor: .windowBackgroundColor)
            case .solid: skin.top.color
            case .gradient: skin.gradient
            case .moonlight: skin.gradient; Moonlight()
            case .clear, .frosted: Veneer(clear: skin.finish == .clear, corner: corner, light: skin.pale); skin.gradient.opacity(skin.tint)
            }
            (skin.pale ? Color.white : .black).opacity(skin.scrim)
            if skin.finish == .clear { Sheen() }
        }
    }
}

extension View {
    /// Clear glass that lets what is behind it through, a little darker so white words stay readable.
    @ViewBuilder func liquid<S: InsettableShape>(_ s: S, tint: Double = 0.28) -> some View {
        if #available(macOS 26.0, *), !Effects.plain, !Island.solid { glassEffect(.clear.tint(.black.opacity(tint)), in: s) }
        else { background { ZStack { Behind(); Color.black.opacity(tint) }.clipShape(s) }.overlay { s.strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.08), .white.opacity(0.2)], startPoint: .top, endPoint: .bottom), lineWidth: 1).allowsHitTesting(false) } }
    }
    /// A card in the kind of glass someone chose. Where a kind isn't there, the public clear one stands in.
    @ViewBuilder func liquid<S: InsettableShape>(_ s: S, kind: CardGlass, round: CGFloat) -> some View {
        // The rim takes its color from what is behind it, as real glass does, so it is only a thin line of light.
        let rim = LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.12), .white.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing)
        // Something moves behind it all the time, so it looks at that in less detail. macOS's own glass kept the graphics chip at 86% on the Lock Screen.
        if Haze.ready, Veneer.detail != 0, !Island.solid {
            background { ZStack { switch kind { case .frosted: Haze(round: round, radius: 20, scale: 0.25); s.fill(.white.opacity(0.10)); case .soft: Haze(round: round, radius: 7, scale: 0.4); s.fill(.white.opacity(0.07)); default: Haze(round: round, radius: 2.2, scale: 0.5); s.fill(.white.opacity(0.03)) } } }.overlay { s.strokeBorder(rim, lineWidth: 0.8).blendMode(.plusLighter).allowsHitTesting(false) }
        } else { liquid(s, tint: kind == .frosted ? 0.08 : 0.04).overlay { s.strokeBorder(rim, lineWidth: 0.8).blendMode(.plusLighter).allowsHitTesting(false) } }
    }
}
/// A light blur over a piece of glass, softer than any material macOS offers. Without the parts it needs it draws nothing, and the glass stays sharp.
struct Haze: NSViewRepresentable {
    var round: CGFloat, radius = 2.6, scale = 1.0
    private static let sheet = NSClassFromString("CABackdropLayer") as? CALayer.Type
    private static func blur(_ r: Double) -> NSObject? {
        let make = NSSelectorFromString("filterWithType:"); guard let c = NSClassFromString("CAFilter") as? NSObject.Type, c.responds(to: make), let f = c.perform(make, with: "gaussianBlur")?.takeUnretainedValue() as? NSObject else { return nil }
        f.setValue(r, forKey: "inputRadius"); f.setValue(true, forKey: "inputNormalizeEdges"); return f
    }
    static let ready: Bool = ["windowServerAware", "groupName", "scale"].allSatisfy { (n: String) in sheet.map { class_getProperty($0, n) != nil } ?? false } && blur(1) != nil
    final class Sheet: NSView {
        var glass: CALayer?
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        override func layout() { super.layout(); CATransaction.begin(); CATransaction.setDisableActions(true); glass?.frame = bounds; CATransaction.commit() }
    }
    func makeNSView(context: Context) -> Sheet {
        let v = Sheet(); v.wantsLayer = true; guard Haze.ready, let t = Haze.sheet, let b = Haze.blur(radius) else { return v }
        let l = t.init(); l.cornerCurve = .continuous; l.masksToBounds = true; l.setValue(true, forKey: "windowServerAware"); l.setValue("onset-haze-\(ObjectIdentifier(v).hashValue)", forKey: "groupName"); l.setValue(scale, forKey: "scale"); l.filters = [b]; v.layer?.addSublayer(l); v.glass = l; return v
    }
    func updateNSView(_ v: Sheet, context: Context) { v.glass?.cornerRadius = round }
}
/// What lies behind the window, softened.
struct Behind: NSViewRepresentable {
    var kind = NSVisualEffectView.Material.hudWindow
    func makeNSView(context: Context) -> NSVisualEffectView { let v = NSVisualEffectView(); v.material = kind; v.blendingMode = .behindWindow; v.state = .active; return v }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

enum HUDStyle: String, Codable, CaseIterable, Identifiable {
    case sides, bar, slim, icon
    var id: String { rawValue }
    var title: String { ["sides": "Beside the notch", "bar": "Below the notch", "slim": "Thin line", "icon": "Icon and number"][rawValue]! }
}
enum WaveStyle: String, Codable, CaseIterable, Identifiable {
    case bars, live, dots, still
    var id: String { rawValue }
    var title: String { ["bars": "Bars", "live": "Live, follows the sound", "dots": "Dots", "still": "Still"][rawValue]! }
}
enum Outline: String, Codable, CaseIterable, Identifiable {
    case off, soft, accent, artwork
    var id: String { rawValue }
    var title: String { ["off": "None", "soft": "Soft white", "accent": "Accent color", "artwork": "Artwork color"][rawValue]! }
}

enum PlayerLook: String, Codable, CaseIterable, Identifiable {
    case glass, simple
    var id: String { rawValue }
    var title: String { ["glass": "Glass over the cover", "simple": "Simple"][rawValue]! }
}

/// Everything about how the notch looks and moves.
struct NotchLook: Codable, Equatable {
    var skin = Skin(.solid)
    var accent = RGB.white
    var style = IslandStyle.glass
    /// The size slider: 1 is the island's own size, from `Island`.
    var scale = 1.0
    /// How dark, or in the light style how white, the glass is.
    var depth = 0.5
    /// Clear glass that bends light at its rim, with words that turn black over something bright. Off, the island uses the softer glass that macOS offers to every app.
    var bend = false
    /// Turns the softer glass darker over something bright. How bright that is comes from a part of macOS that Apple hasn't opened to apps.
    var adapts = true
    /// Not used any more. It tells settings from 3.0.7 and later from older ones, see `saved`.
    var tinted = true
    /// The hairline of light along the lower edge.
    var horizon = false
    /// On displays without a camera notch: float below the edge as a small pill, instead of standing in for the notch.
    var floats = false
    var outline = Outline.off, outlineWidth = 1.0
    var shadow = true
    /// Lets the cover color the island behind the player. Only when asked for.
    var coverGlow = false
    /// The list of people in the drawer at the side. It uses parts of AirDrop that Apple hasn't opened to apps.
    var airList = true
    var speed = 0.40, bounce = 0.14
    var hoverDelay = 0.09, haptics = true
    var hud = HUDStyle.sides, hudNumber = true, overshoot = true
    var wave = WaveStyle.bars
    var duo = true
    var ears = EarStyle.mini
    var hiddenTabs: [String] = [], tabOrder: [String] = []
    var player = PlayerLook.glass
    /// Swiping across the open notch turns the page. Off, it changes the track on the Now page.
    var swipePages = true
    /// The parts that need a differently sized window.
    var frame: [Double] { [scale, floats ? 1 : 0] }
}

extension NotchLook {
    /// Without the blue Onset came with.
    var gray: NotchLook { var l = self; if l.accent == RGB(hex: 0x5aa9ff) { l.accent = .white }; l.skin = l.skin.warmed; return l }
    /// Settings from before the styles keep a material that was chosen by hand.
    static func saved(_ d: UserDefaults) -> NotchLook {
        var l = Saved.read("look", NotchLook(), d)
        if let j = d.data(forKey: "look"), let o = try? JSONSerialization.jsonObject(with: j) as? [String: Any], o["style"] == nil, l.skin != Skin(.solid) { l.style = .custom }
        // The glass before 3.0.7 was nearly black, and a depth chosen for it would hide the new one.
        if let j = d.data(forKey: "look"), let o = try? JSONSerialization.jsonObject(with: j) as? [String: Any], o["tinted"] == nil { l.depth = NotchLook().depth }
        // The movement 3.0 came with, untouched, becomes the calmer one.
        if l.speed == 0.38, l.bounce == 0.22 { let n = NotchLook(); l.speed = n.speed; l.bounce = n.bounce }
        // The blue every version before 3.0.6 came with becomes white.
        l = l.gray
        // The wait before it opens by itself was longer than it needs to be.
        if l.hoverDelay == 0.22 { l.hoverDelay = NotchLook().hoverDelay }
        return l
    }
}

/// The layers Onset can place behind the menu bar and the Dock.
struct BarLook: Codable, Equatable {
    enum Shape: String, Codable, CaseIterable, Identifiable {
        case full, rounded, floating
        var id: String { rawValue }
        var title: String { ["full": "Edge to edge", "rounded": "Rounded below", "floating": "Floating"][rawValue]! }
    }
    var on = false
    var skin = Skin.dusk
    var shape = Shape.full
    var extra = 0.0, opacity = 1.0, border = false, shadow = false
    var dockOn = false
    var dockSkin = Skin.duskDown
    var dockPad = 6.0, dockCorner = 26.0, dockOpacity = 1.0
    /// The colors follow the wallpaper.
    var auto = false
    var suits: Bool { auto && (on || dockOn) }
}

extension BarLook { var gray: BarLook { var b = self; b.skin = b.skin.warmed; b.dockSkin = b.dockSkin.warmed; return b }; static func saved(_ d: UserDefaults) -> BarLook { Saved.read("bar", BarLook(), d).gray } }
extension LaunchPrefs { var gray: LaunchPrefs { var l = self; l.skin = l.skin.warmed; return l }; static func saved(_ d: UserDefaults) -> LaunchPrefs { Saved.read("launch", LaunchPrefs(), d).gray } }

/// The blur and symbol animations need a full graphics driver. Intel Macs running as a virtual machine don't have one, and macOS stops the app there, so they get a plain fade.
enum Effects {
    /// Whether this Mac is a virtual machine.
    static let virtual: Bool = { var v: Int32 = 0, n = MemoryLayout<Int32>.size; return sysctlbyname("kern.hv_vmm_present", &v, &n, nil, 0) == 0 && v != 0 }()
    static let plain: Bool = {
        #if arch(x86_64)
        return virtual
        #else
        return false
        #endif
    }()
    static let swap: AnyTransition = plain ? .opacity : AnyTransition(.blurReplace)
}
extension View {
    /// Changes at once where the graphics driver can't animate one symbol or number into another.
    func steadyIfNeeded() -> some View { transaction { if Effects.plain { $0.animation = nil; $0.disablesAnimations = true } } }
    /// Lets one symbol turn into another.
    @ViewBuilder func morphs() -> some View { if Effects.plain { self } else { contentTransition(.symbolEffect(.replace)) } }
    /// Puts controls on the system's own glass. A notch that is already glass keeps them plain, because glass on glass turns muddy.
    @ViewBuilder func onGlass(_ on: Bool) -> some View {
        if !on || Prefs.shared.look.face.finish.glass { self }
        else if !Effects.plain, #available(macOS 26.0, *) { glassEffect(.clear.interactive(), in: .capsule) }
        else { background(Theme.ink.opacity(0.14), in: Capsule()).overlay(Capsule().strokeBorder(Theme.ink.opacity(0.16), lineWidth: 0.8).allowsHitTesting(false)) }
    }
}
