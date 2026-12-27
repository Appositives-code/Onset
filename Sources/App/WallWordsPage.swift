import SwiftUI

/// The designer for the words on the wallpaper: a small copy of your screen to drag them on, every font on this Mac, and a slider for everything else.
struct WordsEditor: View {
    @ObservedObject private var tools = Tools.shared
    @ObservedObject private var wall = LiveWall.shared
    @State private var shelf = "Favorites"
    @State private var find = ""
    @State private var small = false
    @State private var held: CGPoint?
    @State var more = false
    @ObservedObject private var vista = Vista.shared
    private var t: Binding<WallText> { $tools.text }
    var body: some View {
        let v = tools.text
        Panel {
            Toggle(isOn: t.on) { label("Text on your wallpaper", "The day, the time or your own words, with whatever stands out in the picture in front of them") }
            StyleRow(name: "Text style", now: v.on ? v.style : nil, first: nil) { s in var n = tools.text.styled(s ?? ""); n.on = true; tools.text = n }
            if v.on {
                Toggle(isOn: t.depth) { label("Depth", "A person, a car or a mountain in the wallpaper stands in front of the words") }
                Toggle(isOn: t.lock) { label("Show on the Lock Screen", "In place of the clock there, with the time always in it") }
                if v.lock { StyleRow(name: "Lock Screen style", now: v.lockStyle.isEmpty ? "Same" : v.lockStyle, first: "Same") { tools.text.lockStyle = $0 ?? "" } }
                HStack { label("Make it your own", "Fonts, color, size, place and your own words"); Spacer(); Button(more ? "Done" : "Customize") { withAnimation(Theme.spring) { more.toggle() } } }
            }
            // Built only when asked for: a card for every font takes more memory than all the rest of the page.
            if v.on, more {
                stage(v)
                row("Large line") { menu("Large line", t.big) }
                if v.big == .own { words("Your large words", t.bigWords) }
                row("Small line") { menu("Small line", t.small) }
                if v.small == .own { words("Your small words", t.smallWords) }
                Divider().opacity(0.5)
                fonts(v)
                Divider().opacity(0.5)
                row("Style") { Segments("Style", t.finish, WallText.Finish.allCases.map { ($0, $0.title) }) }
                Swatch(t: "Color", c: t.color)
                Divider().opacity(0.5)
                bar("Size", t.size, 40...420) { "\(Int($0))" }
                bar("Weight", t.weight, 0...1) { "\(Int($0 * 100))%" }
                bar("Letter spacing", t.space, -0.08...1.2) { "\(Int($0 * 100))%" }
                bar("Small line size", t.smallSize, 0.08...0.8) { "\(Int($0 * 100))%" }
                bar("Small line spacing", t.smallSpace, -0.08...1.2) { "\(Int($0 * 100))%" }
                bar("Space between lines", t.gap, 0...1.5) { "\(Int($0 * 100))%" }
                bar("Tilt", t.tilt, -45...45) { "\(Int($0.rounded()))°" }
                bar("Opacity", t.opacity, 0.1...1) { "\(Int($0 * 100))%" }
                bar("Shadow", t.shadow, 0...1) { "\(Int($0 * 100))%" }
                bar("Across", t.x, 0...1) { "\(Int($0 * 100))%" }
                bar("Down", t.y, 0...1) { "\(Int($0 * 100))%" }
                Divider().opacity(0.5)
                row("Clock") { Segments("Clock", t.clock, [(.mac, "As on this Mac"), (.twelve, "12 hours"), (.day, "24 hours")]) }
                Toggle(isOn: t.caps) { Text("Capital letters").font(.system(size: 13)) }
                HStack { Spacer(); Button("Center it") { tools.text.x = 0.5 }; Button("Start over") { var n = WallText(); n.on = true; n.lock = v.lock; tools.text = n } }
            }
        }.toggleStyle(Trailing())
    }
    private func row<C: View>(_ n: String, @ViewBuilder _ c: () -> C) -> some View { HStack { Text(n).font(.system(size: 13)); Spacer(minLength: 12); c() } }
    private func menu(_ n: String, _ v: Binding<WallText.Says>) -> some View { Picker(n, selection: v) { ForEach(WallText.Says.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 170) }
    private func words(_ n: String, _ v: Binding<String>) -> some View { TextField(n, text: v).textFieldStyle(.roundedBorder).font(.system(size: 13)) }
    private func bar(_ n: String, _ v: Binding<Double>, _ r: ClosedRange<Double>, _ say: @escaping (Double) -> String) -> some View {
        HStack { Text(n).font(.system(size: 13)); Spacer(minLength: 12); WhiteBar(name: n, v: v, r: r).frame(width: 240); Text(say(v.wrappedValue)).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).frame(width: 46, alignment: .trailing) }
    }

    // MARK: Your screen, small

    private func stage(_ v: WallText) -> some View {
        let s = NSScreen.main?.frame.size ?? CGSize(width: 1512, height: 982)
        return GeometryReader { g in
            let z = g.size, k = z.width / s.width
            ZStack {
                picture.frame(width: z.width, height: z.height).clipped()
                if let p = WordsArt.draw(v, s, scale: k * 2, mask: v.depth ? WallWords.mask() : nil, ground: WallWords.shared.ground) {
                    Image(decorative: p.image, scale: 2).position(x: p.frame.midX * k, y: z.height - p.frame.midY * k)
                }
            }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 1).onChanged { d in
                let shown = WallWords.mask().map { WordsArt.placed(tools.text, s, $0, now: Date()) } ?? tools.text, from = held ?? CGPoint(x: shown.x, y: shown.y); if held == nil { tools.text.size = shown.size }; held = from; var x = min(1, max(0, from.x + d.translation.width / z.width)); if abs(x - 0.5) < 0.012 { x = 0.5 }
                tools.text = tools.text.moved(x, min(1, max(0, from.y + d.translation.height / z.height)))
            }.onEnded { _ in held = nil })
        }.aspectRatio(s.width / s.height, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).overlay { Rim(corner: 16, strength: 0.7) }.frame(maxWidth: 620).frame(maxWidth: .infinity)
            .accessibilityElement().accessibilityLabel("Preview of your wallpaper with the words. Move them with Across and Down.").help("Drag to move the words")
    }
    @ViewBuilder private var picture: some View {
        if let i = vista.set?.wide { Image(decorative: i, scale: 1).resizable().scaledToFill() } else { Color(white: 0.16).onAppear { vista.load() } }
    }

    // MARK: Fonts

    private var list: [String] {
        let q = find.trimmingCharacters(in: .whitespaces); if !q.isEmpty { return Letters.every.filter { Letters.name($0).localizedCaseInsensitiveContains(q) } }
        return shelf == "All" ? Letters.every : Letters.groups.first { $0.id == shelf }?.fonts ?? []
    }
    @ViewBuilder private func fonts(_ v: WallText) -> some View {
        row("Font") { Segments("Font of", $small, [(false, "Large line"), (true, "Small line")]) }
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(Letters.groups.map(\.id) + ["All"], id: \.self) { g in PageChip(title: g, symbol: nil, badge: g == "All" ? "\(Letters.every.count)" : nil, on: shelf == g && find.isEmpty) { find = ""; shelf = g } } } }
            TextField("Search", text: $find).textFieldStyle(.roundedBorder).frame(width: 130)
        }
        let word = String((v.say(small ? v.small : v.big, small ? v.smallWords : v.bigWords, Date(), large: !small)).prefix(12)), now = small ? v.smallFont : v.font
        ScrollView { LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) { ForEach(list, id: \.self) { f in
            Button { if small { tools.text.smallFont = f } else { tools.text.font = f } } label: { FontCard(font: f, word: word.isEmpty ? "Onset" : word, on: now == f) }.buttonStyle(Press()).accessibilityLabel(Letters.name(f)).accessibilityAddTraits(now == f ? .isSelected : [])
        } }.padding(2) }.frame(height: 214)
        if list.isEmpty { Text("No font with that name").font(.system(size: 12)).foregroundStyle(.secondary) }
    }
}
/// The finished designs, each drawn once over your wallpaper when the page opens.
struct StyleRow: View {
    let name: String, now: String?, first: String?, pick: (String?) -> Void
    @ObservedObject private var vista = Vista.shared
    static let size = CGSize(width: 150, height: 94)
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(name).font(.system(size: 13, weight: .semibold))
            ScrollView(.horizontal, showsIndicators: false) { LazyHStack(spacing: 12) {
                if let first { card(first, nil) { pick(nil) } }
                ForEach(WallText.styles) { s in card(s.id, vista.cards[s.id]) { pick(s.id) } }
            }.padding(3) }.frame(height: 124)
        }.onReceive(vista.$set) { _ in DispatchQueue.main.async { vista.deal() } }
    }
    private func card(_ n: String, _ i: CGImage?, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { VStack(spacing: 6) {
            ZStack { if let p = vista.set?.small { Image(decorative: p, scale: 1).resizable().scaledToFill() } else { Color(white: 0.2) }; Color.black.opacity(0.22); if let i { Image(decorative: i, scale: 2) } else if n == first { Image(systemName: "equal").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white) } }
                .frame(width: Self.size.width, height: Self.size.height).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(now == n ? 1 : 0.18), lineWidth: now == n ? 2.5 : 1) }
            Text(n).font(.system(size: 11.5, weight: now == n ? .semibold : .regular)).foregroundStyle(now == n ? .primary : .secondary)
        }.contentShape(Rectangle()) }.buttonStyle(Press()).accessibilityLabel(n).accessibilityAddTraits(now == n ? .isSelected : [])
    }
}
/// One font, shown with your own word in it.
private struct FontCard: View {
    let font: String, word: String, on: Bool
    var body: some View {
        VStack(spacing: 7) {
            Drawn(font: font, word: word).fill(on ? Color.black : .primary).frame(height: 24).padding(.horizontal, 12)
            Text(Letters.name(font)).font(.system(size: 10.5, weight: .medium)).lineLimit(1).foregroundStyle(on ? AnyShapeStyle(Color.black.opacity(0.6)) : AnyShapeStyle(.secondary)).padding(.horizontal, 6)
        }.frame(maxWidth: .infinity).frame(height: 62).background { RoundedRectangle(cornerRadius: 13, style: .continuous).fill(on ? Color.white : Color.black.opacity(0.24)).overlay { if !on { Rim(corner: 13, strength: 0.5) } } }.contentShape(Rectangle())
    }
    private struct Drawn: Shape {
        let font: String, word: String
        func path(in r: CGRect) -> Path {
            let p = Letters.path(word, font, tall: 18, weight: 0.45, space: ["ring", "cut", "sf-wide"].contains(font) ? 0.16 : 0.02), b = p.boundingBoxOfPath; guard !b.isNull, b.width > 0, b.height > 0 else { return Path() }
            let k = min(1, r.width / b.width, r.height / b.height); return Path(p).applying(CGAffineTransform(translationX: r.midX, y: r.midY).scaledBy(x: k, y: -k).translatedBy(x: -b.midX, y: -b.midY))
        }
    }
}
