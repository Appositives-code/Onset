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
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) { ForEach(Skin.presets.filter { finishes.contains($0.1.finish) }, id: \.0) { n, s in
                Button { skin = s } label: { VStack(spacing: 4) {
                    ZStack { if s.finish.glass { LinearGradient(colors: [.white.opacity(0.5), .gray.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing) } else { SkinFill(skin: s) } }.frame(width: 44, height: 28).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(skin == s ? Theme.accentDeep : .primary.opacity(0.18), lineWidth: skin == s ? 2 : 1))
                    Text(n).font(.system(size: 10)).foregroundStyle(.secondary) } }.buttonStyle(.plain).accessibilityAddTraits(skin == s ? .isSelected : [])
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
    private static let accents = [0x5aa9ff, 0x7c8cff, 0xb08bff, 0xff7eb0, 0xff8a5c, 0xffc857, 0x4fd6a0, 0xe8ecf2].map(RGB.init(hex:))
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
            HStack { Text("Style").font(.headline); Spacer(); Picker("Style", selection: $p.look.style.animation(Theme.spring)) { ForEach(IslandStyle.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented).labelsHidden().frame(width: 300, alignment: .trailing) }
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
            Toggle("Shadow when open", isOn: $p.look.shadow).disabled(p.look.liquid && !Lens.on); Toggle(isOn: $p.look.coverGlow) { label("Color from the cover", "Lets the cover of what is playing color the open notch") }
        }.toggleStyle(Trailing())
        Panel {
            Text("Volume and brightness").font(.headline)
            HStack { Text("Style").font(.system(size: 13)); Spacer(); Picker("Style", selection: $p.look.hud) { ForEach(HUDStyle.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 160, alignment: .trailing) }
            Toggle("Show the number", isOn: $p.look.hudNumber).disabled(p.look.hud == .icon || p.look.hud == .slim); Toggle(isOn: $p.look.overshoot) { label("Stretch at the end", "The notch gives a little when a level can't go further") }
            Button("Try it") { Activities.shared.present(.level(.volume, Double(Volume.shared.level ?? 0.6), muted: false), for: 1.5) }.controlSize(.small)
        }.toggleStyle(Trailing())
        Panel {
            Text("Activities").font(.headline)
            HStack { Text("Music waveform").font(.system(size: 13)); Spacer(); Picker("Music waveform", selection: $p.look.wave) { ForEach(WaveStyle.allCases.filter { $0 != .live || SoundTap.supported }) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 190, alignment: .trailing) }
            if p.look.wave == .live { Text("macOS asks to let Onset record system audio. The sound is measured for the bars and never kept.").font(.system(size: 11.5)).foregroundStyle(.secondary) }
            HStack { Text("Headphones").font(.system(size: 13)); Spacer(); Picker("Headphones", selection: $p.look.ears) { ForEach(EarStyle.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 190, alignment: .trailing) }
            HStack { Text("Try it").font(.system(size: 13)); Spacer(); ForEach(EarKind.allCases) { k in Button(k.title) { var e = EarPower(); if k == .airPods { e.left = 84; e.right = 81; e.box = 62 } else { e.main = 76 }; Activities.shared.present(.ears(name: k.title, k, e, connected: true), for: 5) }.controlSize(.small) } }
            Toggle(isOn: $p.look.duo) { label("Two at once", "A second activity, such as a timer while music plays, splits off into its own drop") }
        }.toggleStyle(Trailing())
        Panel {
            Text("Motion").font(.headline)
            slide("Speed", Binding(get: { 0.8 - p.look.speed }, set: { p.look.speed = 0.8 - $0 }), 0.15...0.6, String(format: "%.2f s", p.look.speed)); slide("Bounce", $p.look.bounce, 0...0.5, "\(Int(p.look.bounce * 200))%"); slide("Open after", $p.look.hoverDelay, 0.05...1, String(format: "%.2f s", p.look.hoverDelay)); Toggle("Trackpad taps", isOn: $p.look.haptics); Toggle(isOn: $p.look.swipePages) { label("Swipe across to turn the page", "While the notch is open. When off, it changes the track on the Now page") }
        }.toggleStyle(Trailing())
        TabArranger()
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
        if p.bar.on { Panel { Text("Material").font(.headline); SkinEditor(skin: $p.bar.skin, finishes: [.solid, .gradient, .moonlight, .clear, .frosted]) }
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
            HStack { Text("Position").font(.system(size: 13)); Spacer(); Picker("Position", selection: $dock.edge) { Text("Left").tag("left"); Text("Bottom").tag("bottom"); Text("Right").tag("right") }.pickerStyle(.segmented).labelsHidden().frame(width: 200, alignment: .trailing) }
            Toggle("Hide when not in use", isOn: $dock.autohide); Toggle("Show recent apps", isOn: $dock.recents)
            HStack { Text("The Dock restarts for a moment. Your windows stay open.").font(.system(size: 11.5)).foregroundStyle(.secondary); Spacer(); if dock.busy { ProgressView().controlSize(.small) }; Button("Apply") { dock.applyDock() }.buttonStyle(.borderedProminent).disabled(dock.busy) }
        }.toggleStyle(Trailing())
        Panel {
            Toggle(isOn: $p.bar.dockOn) { label("Add a layer behind the Dock", KeyTap.trusted ? "Follows the Dock's size and place" : "Needs Accessibility access to find the Dock") }
            if p.bar.dockOn { if !KeyTap.trusted { Button("Allow access") { KeyTap.ask() }.controlSize(.small) }; slide("Reach", $p.bar.dockPad, 0...24, "\(Int(p.bar.dockPad))"); slide("Corners", $p.bar.dockCorner, 0...44, "\(Int(p.bar.dockCorner))"); slide("Opacity", $p.bar.dockOpacity, 0.2...1, "\(Int(p.bar.dockOpacity * 100))%") }
        }.toggleStyle(Trailing())
        if p.bar.dockOn { Panel { Text("Material").font(.headline); SkinEditor(skin: $p.bar.dockSkin, finishes: [.solid, .gradient, .moonlight, .clear, .frosted]) } }
    }
    @ViewBuilder private var window: some View {
        Panel { Text("Onset's window").font(.headline); SkinEditor(skin: $p.windowSkin) }
        Text("macOS doesn't let apps restyle System Settings or other apps' windows, so this applies to Onset's own window. The launcher has its own background on the Launcher page.").font(.system(size: 12)).foregroundStyle(.secondary)
    }
}
struct TabArranger: View {
    @ObservedObject var p = Prefs.shared
    private var all: [NotchModel.Tab] { let f = p.look.tabOrder.compactMap(NotchModel.Tab.init(rawValue:)); return f + NotchModel.Tab.allCases.filter { !f.contains($0) } }
    var body: some View {
        Panel {
            Text("Tabs").font(.headline)
            ForEach(Array(all.enumerated()), id: \.element) { i, t in
                HStack(spacing: 10) {
                    Image(systemName: t.symbol).frame(width: 18).foregroundStyle(Theme.accentDeep); Text(t.title).font(.system(size: 13)); Spacer()
                    move("chevron.up", "Move \(t.title) up", i, i - 1).disabled(i == 0); move("chevron.down", "Move \(t.title) down", i, i + 1).disabled(i == all.count - 1)
                    Toggle(t.title, isOn: Binding(get: { !p.look.hiddenTabs.contains(t.rawValue) }, set: { on in if on { p.look.hiddenTabs.removeAll { $0 == t.rawValue } } else { p.look.hiddenTabs.append(t.rawValue) } })).labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
        }
    }
    private func move(_ s: String, _ t: String, _ i: Int, _ j: Int) -> some View { Button { var l = all; l.swapAt(i, j); p.look.tabOrder = l.map(\.rawValue) } label: { Image(systemName: s).font(.system(size: 11)) }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel(t) }
}
