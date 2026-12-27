import AppKit
import SwiftUI

struct Swatch: View {
    let t: String; @Binding var c: RGB
    var body: some View { HStack { Text(t).font(.system(size: 13)); Spacer(); ColorPicker(t, selection: Binding(get: { c.color }, set: { c = RGB($0) }), supportsOpacity: false).labelsHidden() } }
}
/// Picks a material and its colors for one surface.
struct SkinEditor: View {
    @Binding var skin: Skin
    var finishes: [Skin.Finish] = Skin.Finish.allCases
    private func same(_ s: Skin) -> Bool { skin == s || s.finish == .system && skin.finish == .system }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) { ForEach(([("Wallpaper", Skin(.system))] + Skin.presets).filter { finishes.contains($0.1.finish) }, id: \.0) { n, s in
                Button { skin = s } label: { VStack(spacing: 4) {
                    ZStack { if s.finish == .system { PeakPhoto() } else if s.finish.glass { LinearGradient(colors: [.white.opacity(0.5), .gray.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing) } else { SkinFill(skin: s) } }.frame(width: 58, height: 36).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(same(s) ? Theme.accentDeep : .primary.opacity(0.18), lineWidth: same(s) ? 2 : 1))
                    Text(n).font(.system(size: 11)).foregroundStyle(same(s) ? .primary : .secondary) }.contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(same(s) ? .isSelected : [])
            } }
            HStack { Text("Material").font(.system(size: 13)); Spacer(); Picker("Material", selection: $skin.finish) { ForEach(finishes) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 160, alignment: .trailing) }
            if skin.finish != .system {
                Swatch(t: skin.finish == .solid ? "Color" : "First color", c: $skin.top)
                if skin.finish != .solid { Swatch(t: "Second color", c: $skin.bottom); slide("Direction", $skin.angle, 0...360, "\(Int(skin.angle))°") }
                if skin.finish.glass { slide("Color strength", $skin.tint, 0...0.9, "\(Int(skin.tint * 100))%") }
            }
        }
    }
}
/// The real island on a small desktop. It follows every change, and clicking opens and closes it.
struct AppearancePage: View {
    enum Part: String, CaseIterable, Identifiable { case notch = "Notch", bar = "Menu bar", dock = "Dock", desktop = "Desktop", window = "Window"; var id: String { rawValue } }
    @ObservedObject var p = Prefs.shared
    @ObservedObject var dock = DockTools.shared
    @State var part = Part.notch
    private static let accents = [0xffffff, 0xd6d6d6, 0xadadad, 0x858585].map(RGB.init(hex:))
    var body: some View {
        Scroll {
            Head(t: "Appearance")
            Choices($part, [(.notch, "Notch", "capsule"), (.bar, "Menu bar", "menubar.rectangle"), (.dock, "Dock", "dock.rectangle"), (.desktop, "Desktop", "snowflake"), (.window, "Window", "macwindow")])
            switch part { case .notch: notch; case .bar: bar; case .dock: dockPart; case .desktop: FallPanel(); case .window: window }
        }.onAppear { dock.load() }
    }
    @ViewBuilder private var notch: some View {
        IslandStage { EmptyView() }
        Panel {
            HStack { Text("Style").font(.headline); Spacer(); Segments("Style", $p.look.style.animation(Theme.spring), IslandStyle.allCases.map { ($0, $0.title) }) }
            if p.look.liquid { slide("Depth", $p.look.depth, 0...1, "\(Int(p.look.depth * 100))%"); Text(p.look.style == .light ? "Lower is clearer. Higher is whiter, and easier to read on a busy wallpaper." : "Lower is clearer. Higher is darker, and easier to read on a busy wallpaper.").font(.system(size: 11.5)).foregroundStyle(.secondary)
                if Lens.ready { Toggle(isOn: $p.look.bend) { label("Clear, bending glass", "Uses a kind of macOS glass that Apple hasn't opened to apps. Off, or if macOS ever drops it, the notch uses the standard glass") } }
                if p.look.style == .glass, !p.look.bend, LightMeter.ready { Toggle(isOn: $p.look.adapts) { label("Darker over bright windows", "Keeps words readable over a white page. Uses a part of macOS that Apple hasn't opened to apps") } } }
            if p.look.style == .custom { SkinEditor(skin: $p.look.skin, finishes: [.solid, .gradient, .moonlight, .clear, .frosted]) }
            Toggle(isOn: $p.look.horizon) { label("Line of light", "Along the lower edge of the open notch. It fills while charging and swells once for an alert") }
        }.toggleStyle(Trailing())
        Panel {
            Text("Accent").font(.headline)
            HStack(spacing: 10) { ForEach(Self.accents, id: \.self) { c in Button { p.look.accent = c } label: { Circle().fill(c.color).frame(width: 22, height: 22).overlay(Circle().strokeBorder(.primary.opacity(p.look.accent == c ? 0.9 : 0.15), lineWidth: p.look.accent == c ? 2 : 1)) }.buttonStyle(.plain).accessibilityLabel("Accent color").accessibilityAddTraits(p.look.accent == c ? .isSelected : []) }; Spacer(); ColorPicker("Custom accent", selection: Binding(get: { p.look.accent.color }, set: { p.look.accent = RGB($0) }), supportsOpacity: false).labelsHidden() }
        }
        Panel {
            Text("Size and place").font(.headline)
            slide("Size", $p.look.scale, Island.scales, "\(Int((p.look.scale * 100).rounded()))%")
            Toggle(isOn: $p.look.floats) { label("Float below the edge", "On displays without a camera notch, a small pill just under the edge instead of a notch") }
        }.toggleStyle(Trailing())
        Panel {
            Text("Edge").font(.headline)
            HStack { Text("Outline").font(.system(size: 13)); Spacer(); Picker("Outline", selection: $p.look.outline) { ForEach(Outline.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 160, alignment: .trailing) }
            if p.look.outline != .off { slide("Outline width", $p.look.outlineWidth, 0.5...3, String(format: "%.1f", p.look.outlineWidth)) }
            Toggle("Shadow when open", isOn: $p.look.shadow).disabled(p.look.liquid && !Lens.on)
        }.toggleStyle(Trailing())
        Panel {
            Text("Motion").font(.headline)
            slide("Speed", Binding(get: { 0.8 - p.look.speed }, set: { p.look.speed = 0.8 - $0 }), 0.15...0.6, String(format: "%.2f s", p.look.speed)); slide("Bounce", $p.look.bounce, 0...0.5, "\(Int(p.look.bounce * 200))%"); slide("Open after", $p.look.hoverDelay, 0.05...1, String(format: "%.2f s", p.look.hoverDelay)); Toggle("Trackpad taps", isOn: $p.look.haptics); Toggle(isOn: $p.look.swipePages) { label("Swipe across to turn the page", "While the notch is open. When off, it changes the track on the Now page") }
        }.toggleStyle(Trailing())
        Button("Restore the standard look") { p.look = NotchLook() }
    }
    @ViewBuilder private var bar: some View {
        Panel {
            Toggle(isOn: $p.bar.on) { label("Color the menu bar", "Places a layer behind it, so its menus and icons stay on top") }
            if p.bar.on {
                HStack { Text("Shape").font(.system(size: 13)); Spacer(); Picker("Shape", selection: $p.bar.shape) { ForEach(BarLook.Shape.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 160, alignment: .trailing) }
                slide("Extra height", $p.bar.extra, 0...20, "\(Int(p.bar.extra))"); slide("Opacity", $p.bar.opacity, 0.2...1, "\(Int(p.bar.opacity * 100))%")
                Toggle("Thin border", isOn: $p.bar.border); Toggle("Shadow", isOn: $p.bar.shadow)
            }
        }.toggleStyle(Trailing())
        if p.bar.on {
        Panel { Toggle(isOn: $p.bar.auto) { label("Match my wallpaper", "Picks the color that suits your wallpaper best, and changes with it") } }.toggleStyle(Trailing())
            if !p.bar.auto { Panel { Text("Material").font(.headline); SkinEditor(skin: $p.bar.skin, finishes: [.solid, .gradient, .moonlight, .clear, .frosted]) } }
            Text("macOS picks black or white menu text from your wallpaper. If it gets hard to read, choose a layer closer to the wallpaper.").font(.system(size: 12)).foregroundStyle(.secondary) }
        Panel {
            Text("macOS menu bar").font(.headline)
            Toggle("Hide until the pointer reaches the top", isOn: Binding(get: { dock.menuHide }, set: { dock.menuHide = $0; dock.applyMenuBar() }))
            slide("Space between icons", $dock.spacing, 2...28, "\(Int(dock.spacing))")
            HStack { Text("Spacing changes after you log out and back in.").font(.system(size: 11.5)).foregroundStyle(.secondary); Spacer(); Button("Standard") { dock.spacing = 16; dock.applyMenuBar() }; Button("Apply spacing") { dock.applyMenuBar() } }.controlSize(.small)
        }.toggleStyle(Trailing())
    }
    @ViewBuilder private var dockPart: some View {
        Panel {
            Text("Dock size").font(.headline)
            slide("Size", $dock.size, DockTools.sizes, "\(Int(dock.size))"); Toggle("Grow icons under the pointer", isOn: $dock.magnify); if dock.magnify { slide("Largest size", $dock.magnifiedSize, DockTools.sizes, "\(Int(dock.magnifiedSize))") }
            HStack { Text("Position").font(.system(size: 13)); Spacer(); Segments("Position", $dock.edge, [("left", "Left"), ("bottom", "Bottom"), ("right", "Right")]) }
            Toggle("Hide when not in use", isOn: $dock.autohide); Toggle("Show recent apps", isOn: $dock.recents)
            HStack { Text("The Dock restarts for a moment. Your windows stay open.").font(.system(size: 11.5)).foregroundStyle(.secondary); Spacer(); if dock.busy { ProgressView().controlSize(.small) }; Button("Apply") { dock.applyDock() }.buttonStyle(MainButton()).disabled(dock.busy) }
        }.toggleStyle(Trailing())
        Panel {
            Toggle(isOn: $p.bar.dockOn) { label("Add a layer behind the Dock", KeyTap.trusted ? "Follows the Dock's size and place" : "Needs Accessibility access to find the Dock") }
            if p.bar.dockOn { if !KeyTap.trusted { Button("Allow access") { KeyTap.ask() }.controlSize(.small) }; slide("Reach", $p.bar.dockPad, 0...24, "\(Int(p.bar.dockPad))"); slide("Corners", $p.bar.dockCorner, 0...44, "\(Int(p.bar.dockCorner))"); slide("Opacity", $p.bar.dockOpacity, 0.2...1, "\(Int(p.bar.dockOpacity * 100))%") }
        }.toggleStyle(Trailing())
        if p.bar.dockOn {
        Panel { Toggle(isOn: $p.bar.auto) { label("Match my wallpaper", "Picks the color that suits your wallpaper best, and changes with it") } }.toggleStyle(Trailing())
            if !p.bar.auto { Panel { Text("Material").font(.headline); SkinEditor(skin: $p.bar.dockSkin, finishes: [.solid, .gradient, .moonlight, .clear, .frosted]) } } }
    }
    @ViewBuilder private var window: some View {
        Panel { HStack { label("Onset's window", "Always shows your own wallpaper, and changes with it"); Spacer(); PeakPhoto().frame(width: 96, height: 60).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)) } }
        Text("macOS doesn't let apps restyle System Settings or other apps' windows, so this applies to Onset's own window. The launcher has its own background on the Launcher page.").font(.system(size: 12)).foregroundStyle(.secondary)
    }
}
