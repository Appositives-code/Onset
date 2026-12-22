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
            HStack { Text("Material").font(.system(size: 13)); Spacer(); Picker("Material", selection: $skin.finish) { ForEach(finishes) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 160) }
            if skin.finish != .system {
                Swatch(t: skin.finish == .solid ? "Color" : "First color", c: $skin.top)
                if skin.finish != .solid { Swatch(t: "Second color", c: $skin.bottom); slide("Direction", $skin.angle, 0...360, "\(Int(skin.angle))°") }
                if skin.finish.glass { slide("Color strength", $skin.tint, 0...0.9, "\(Int(skin.tint * 100))%") }
            }
        }
    }
}
/// A small drawing of the notch that follows every change.
struct NotchPreview: View {
    let look: NotchLook
    var body: some View {
        let shape = NotchShape(flare: 8, round: CGFloat(look.corner) * 0.7, pill: look.pill)
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.10, green: 0.16, blue: 0.30), Color(red: 0.30, green: 0.48, blue: 0.80)], startPoint: .top, endPoint: .bottom)
            ZStack {
                if look.skin.finish.glass { Rectangle().fill(.ultraThinMaterial); look.skin.gradient.opacity(look.skin.tint); Color.black.opacity(look.skin.scrim); if look.skin.finish == .clear { Sheen() } } else { SkinFill(skin: look.skin) }
                HStack(spacing: 10) { RoundedRectangle(cornerRadius: 9).fill(LinearGradient(colors: [look.accent.color, look.accent.mixed(with: .black, 0.6).color], startPoint: .top, endPoint: .bottom)).frame(width: 46, height: 46)
                    VStack(alignment: .leading, spacing: 5) { Capsule().fill(.white.opacity(0.9)).frame(width: 90, height: 6); Capsule().fill(.white.opacity(0.4)).frame(width: 60, height: 5); Meter(value: 0.4, tint: look.accent.color, height: 4) } }.padding(.horizontal, 26)
            }.frame(width: 260 * look.safeWidth / 740, height: 84 * (0.6 + 0.4 * look.safeHeight / 152)).clipShape(shape)
                .overlay { if look.outline == .off, let r = look.skin.rim { shape.stroke(r, lineWidth: 1.2).padding(.top, -1) } }
                .overlay { if look.outline != .off { shape.stroke(look.outline == .soft ? .white.opacity(0.3) : look.accent.color, lineWidth: look.outlineWidth).padding(.top, -1) } }.shadow(color: .black.opacity(look.shadow ? 0.45 : 0), radius: 8, y: 4)
        }.frame(height: 150).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).environment(\.colorScheme, .dark).accessibilityHidden(true)
    }
}
struct AppearancePage: View {
    enum Part: String, CaseIterable, Identifiable { case notch = "Notch", bar = "Menu bar", dock = "Dock", window = "Window", lock = "Lock Screen"; var id: String { rawValue } }
    @ObservedObject var p = Prefs.shared
    @ObservedObject var dock = DockTools.shared
    @State var part = Part.notch
    private static let accents = [0x5aa9ff, 0x7c8cff, 0xb08bff, 0xff7eb0, 0xff8a5c, 0xffc857, 0x4fd6a0, 0xe8ecf2].map(RGB.init(hex:))
    var body: some View {
        Scroll {
            Head(t: "Appearance", d: "Shape the notch, menu bar, Dock and windows your way")
            Picker("Part", selection: $part) { ForEach(Part.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden()
            switch part { case .notch: notch; case .bar: bar; case .dock: dockPart; case .window: window; case .lock: lock }
        }.onAppear { dock.load() }
    }
    @ViewBuilder private var notch: some View {
        NotchPreview(look: p.look)
        Panel { Text("Material").font(.headline); SkinEditor(skin: $p.look.skin, finishes: [.solid, .gradient, .moonlight, .clear, .frosted]) }
        Panel {
            Text("Accent").font(.headline)
            HStack(spacing: 10) { ForEach(Self.accents, id: \.self) { c in Button { p.look.accent = c } label: { Circle().fill(c.color).frame(width: 22, height: 22).overlay(Circle().strokeBorder(.primary.opacity(p.look.accent == c ? 0.9 : 0.15), lineWidth: p.look.accent == c ? 2 : 1)) }.buttonStyle(.plain).accessibilityLabel("Accent color").accessibilityAddTraits(p.look.accent == c ? .isSelected : []) }; Spacer(); ColorPicker("Custom accent", selection: Binding(get: { p.look.accent.color }, set: { p.look.accent = RGB($0) }), supportsOpacity: false).labelsHidden() }
        }
        Panel {
            Text("Size and shape").font(.headline)
            slide("Open width", $p.look.openWidth, NotchLook.widths, "\(Int(p.look.openWidth))"); slide("Open height", $p.look.openHeight, NotchLook.heights, "\(Int(p.look.openHeight))"); slide("Open corners", $p.look.corner, 8...44, "\(Int(p.look.corner))")
            Divider()
            slide("Extra closed width", $p.look.extraWidth, 0...160, "\(Int(p.look.extraWidth))"); slide("Extra closed height", $p.look.extraHeight, 0...24, "\(Int(p.look.extraHeight))"); slide("Closed corners", $p.look.closedCorner, 4...20, "\(Int(p.look.closedCorner))")
            Divider()
            slide("Width without a notch", $p.look.simulatedWidth, 120...320, "\(Int(p.look.simulatedWidth))")
            Toggle(isOn: $p.look.pill) { label("Floating pill", "On displays without a notch, sits just below the edge") }
        }.toggleStyle(Trailing())
        Panel {
            Text("Edge").font(.headline)
            HStack { Text("Outline").font(.system(size: 13)); Spacer(); Picker("Outline", selection: $p.look.outline) { ForEach(Outline.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 160) }
            if p.look.outline != .off { slide("Outline width", $p.look.outlineWidth, 0.5...3, String(format: "%.1f", p.look.outlineWidth)) }
            Toggle("Shadow when open", isOn: $p.look.shadow); Toggle("Glow from the artwork", isOn: $p.look.artGlow)
        }.toggleStyle(Trailing())
        Panel {
            Text("Volume and brightness").font(.headline)
            HStack { Text("Style").font(.system(size: 13)); Spacer(); Picker("Style", selection: $p.look.hud) { ForEach(HUDStyle.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 160) }
            Toggle("Show the number", isOn: $p.look.hudNumber).disabled(p.look.hud == .icon || p.look.hud == .slim); Toggle(isOn: $p.look.overshoot) { label("Stretch at the end", "The notch gives a little when a level can't go further") }
            Button("Try it") { Activities.shared.present(.level(.volume, Double(Volume.shared.level ?? 0.6), muted: false), for: 1.5) }.controlSize(.small)
        }.toggleStyle(Trailing())
        Panel {
            Text("Activities").font(.headline)
            HStack { Text("Music waveform").font(.system(size: 13)); Spacer(); Picker("Music waveform", selection: $p.look.wave) { ForEach(WaveStyle.allCases.filter { $0 != .live || SoundTap.supported }) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 190) }
            if p.look.wave == .live { Text("macOS asks to let Onset record system audio. The sound is measured for the bars and never kept.").font(.system(size: 11.5)).foregroundStyle(.secondary) }
            HStack { Text("Headphones").font(.system(size: 13)); Spacer(); Picker("Headphones", selection: $p.look.ears) { ForEach(EarStyle.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 190) }
            HStack { Text("Try it").font(.system(size: 13)); Spacer(); ForEach(EarKind.allCases) { k in Button(k.title) { var e = EarPower(); if k == .airPods { e.left = 84; e.right = 81; e.box = 62 } else { e.main = 76 }; Activities.shared.present(.ears(name: k.title, k, e, connected: true), for: 5) }.controlSize(.small) } }
            Toggle(isOn: $p.look.duo) { label("Two at once", "Shows the artwork beside a timer or a conversion") }
        }.toggleStyle(Trailing())
        Panel {
            Text("Motion").font(.headline)
            slide("Speed", Binding(get: { 0.8 - p.look.speed }, set: { p.look.speed = 0.8 - $0 }), 0.15...0.6, String(format: "%.2f s", p.look.speed)); slide("Bounce", $p.look.bounce, 0...0.5, "\(Int(p.look.bounce * 200))%"); slide("Open after", $p.look.hoverDelay, 0.05...1, String(format: "%.2f s", p.look.hoverDelay)); Toggle("Trackpad tap when it opens", isOn: $p.look.haptics)
        }.toggleStyle(Trailing())
        TabArranger()
        Button("Restore the standard look") { p.look = NotchLook() }
    }
    @ViewBuilder private var bar: some View {
        Panel {
            Toggle(isOn: $p.bar.on) { label("Color the menu bar", "Places a layer behind it, so its menus and icons stay on top") }
            if p.bar.on {
                HStack { Text("Shape").font(.system(size: 13)); Spacer(); Picker("Shape", selection: $p.bar.shape) { ForEach(BarLook.Shape.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 160) }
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
            HStack { Text("Position").font(.system(size: 13)); Spacer(); Picker("Position", selection: $dock.edge) { Text("Left").tag("left"); Text("Bottom").tag("bottom"); Text("Right").tag("right") }.pickerStyle(.segmented).labelsHidden().frame(width: 200) }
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
    @ViewBuilder private var lock: some View {
        Panel {
            Toggle(isOn: $p.lock.on) { label("Cards on the Lock Screen", p.lockScreen ? "Shown while your Mac is locked" : "Turn on Lock Screen in Settings first") }.disabled(!p.lockScreen)
            if p.lock.on { Toggle("Music and controls", isOn: $p.lock.media); Toggle("Battery", isOn: $p.lock.battery); Toggle("Time", isOn: $p.lock.clock); Toggle(isOn: $p.lock.calendar) { label("Next event", "Anyone near your Mac can read its name") }; slide("Height on screen", $p.lock.height, 0.05...0.6, "\(Int(p.lock.height * 100))%") }
        }.toggleStyle(Trailing())
        if p.lock.on { Panel { Text("Material").font(.headline); SkinEditor(skin: $p.lock.skin, finishes: [.solid, .gradient, .moonlight, .clear, .frosted]) } }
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
