import AppKit
import SwiftUI

/// The window's frame: a floating glass sidebar, and the page beside it on a wash of its area's color.
struct Shell: View {
    @ObservedObject var nav: Nav
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject private var book = PermitBook.shared
    @ObservedObject private var net = Online.shared
    @State var query = ""
    @FocusState private var searching: Bool
    @Namespace private var space
    static let side: CGFloat = 212
    var body: some View {
        let hue = nav.page.hue
        HStack(spacing: 0) {
            sidebar.frame(width: Self.side).padding(.leading, 10).padding(.vertical, 10)
            page.environment(\.page, nav.page).environment(\.hue, hue).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background { ZStack { SkinFill(skin: prefs.windowSkin); if prefs.windowSkin.finish == .system { Wash(hue: hue) } }.animation(.easeInOut(duration: 0.45), value: hue) }
        .ignoresSafeArea().tint(Theme.accentDeep).accentColor(Theme.accentDeep)
        .background { Button("Search") { searching = true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true) }
    }
    @ViewBuilder private var page: some View {
        switch nav.page {
        case .home: HomePage(nav: nav)
        case .activity: ActivityPage()
        case .temperature: TemperaturePage()
        case .performance: PerformancePage()
        case .cleaner: CleanerPage()
        case .uninstaller: UninstallerPage()
        case .features: FeaturesPage(find: nav.find, open: Set(Feat.allCases.filter { $0.title == nav.find })).id(nav.find)
        case .music: MusicPage()
        case .lock: LockPage()
        case .weather: WeatherPage()
        case .phone: PhoneSettings()
        case .utilities: UtilitiesPage()
        case .convert: ConvertPage()
        case .launcher: LauncherPage()
        case .appearance: AppearancePage(part: nav.part).id(nav.part)
        case .permissions: PermissionsPage()
        case .settings: SettingsPage()
        }
    }
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $query).textFieldStyle(.plain).focused($searching).onSubmit { if let s = Spot.find(query).first { open(s) } }.onExitCommand { query = ""; searching = false }
                if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear the search") }
            }.font(.system(size: 13)).padding(.horizontal, 11).frame(height: 30).background(Color.primary.opacity(0.07), in: Capsule())
            ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: 1) { if query.trimmingCharacters(in: .whitespaces).isEmpty { pages } else { results } }.padding(.bottom, 8) }
        }.padding(.horizontal, 10).padding(.top, 42).padding(.bottom, 4).frame(maxHeight: .infinity, alignment: .top).modifier(SidePane())
    }
    private var pages: some View {
        ForEach(Array(Page.areas.enumerated()), id: \.offset) { i, a in
            if !a.0.isEmpty { Text(a.0).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 10).padding(.top, 9).padding(.bottom, 2).accessibilityAddTraits(.isHeader) }
            ForEach(a.1) { row($0) }
        }
    }
    private func row(_ p: Page) -> some View {
        let on = nav.page == p
        return Button { withAnimation(Island.calm ? nil : .spring(response: 0.34, dampingFraction: 0.92)) { nav.find = ""; nav.page = p } } label: {
            HStack(spacing: 9) {
                Image(systemName: p.symbol).font(.system(size: 13, weight: .medium)).frame(width: 20).foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(p.hue.ink))
                Text(p.title).foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary)); Spacer(minLength: 0)
                if let n = badge(p) { Text(n).font(.system(size: 10.5, weight: .semibold)).monospacedDigit().foregroundStyle(on ? AnyShapeStyle(p.hue.ink) : AnyShapeStyle(.white)).padding(.horizontal, 6).frame(minWidth: 17, minHeight: 17).background(on ? AnyShapeStyle(.white) : AnyShapeStyle(p.hue.fill), in: Capsule()) }
            }
            .font(.system(size: 13, weight: on ? .semibold : .regular)).padding(.horizontal, 9).frame(height: 27)
            .background { if on { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.hue.fill).matchedGeometryEffect(id: "pill", in: space) } }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    /// What needs a look: permissions that switched-on features are waiting for, and an update.
    private func badge(_ p: Page) -> String? {
        switch p {
        case .permissions: let n = Permit.allCases.filter { $0.wanted && $0 != .login && !book.on($0) }.count; return n > 0 ? "\(n)" : nil
        case .settings: return net.found == nil ? nil : "1"
        default: return nil
        }
    }
    @ViewBuilder private var results: some View {
        let l = Spot.find(query)
        if l.isEmpty { Text("Nothing called “\(query)”").font(.system(size: 12.5)).foregroundStyle(.secondary).padding(9) }
        ForEach(l) { s in
            Button { open(s) } label: {
                HStack(spacing: 9) { Image(systemName: s.symbol).frame(width: 20).foregroundStyle(s.page.hue.ink); VStack(alignment: .leading, spacing: 0) { Text(s.title).font(.system(size: 12.5)).lineLimit(2).multilineTextAlignment(.leading); if s.title != s.page.title { Text(s.page.title).font(.system(size: 10.5)).foregroundStyle(.secondary) } }; Spacer(minLength: 0) }
                    .padding(.horizontal, 9).padding(.vertical, 5).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
    private func open(_ s: Spot) { withAnimation(.easeOut(duration: 0.2)) { nav.go(s); query = "" }; searching = false }
}
/// The sidebar's pane: the system's glass where there is some, and its nearest material before that.
private struct SidePane: ViewModifier {
    func body(content: Content) -> some View {
        let s = RoundedRectangle(cornerRadius: 20, style: .continuous)
        if #available(macOS 26.0, *), !Effects.plain, !Island.solid { content.glassEffect(.regular, in: s) }
        else { content.background { s.fill(.ultraThinMaterial) }.overlay { s.strokeBorder(Color.primary.opacity(0.08), lineWidth: 1).allowsHitTesting(false) }.clipShape(s) }
    }
}
/// The first light of a page: its color, coming up from behind the header.
struct Wash: View {
    let hue: Hue
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        ZStack(alignment: .top) {
            Theme.pair(NSColor(srgbRed: 0.085, green: 0.092, blue: 0.115, alpha: 1), NSColor(srgbRed: 0.955, green: 0.962, blue: 0.975, alpha: 1))
            RadialGradient(colors: [hue.glow.opacity(dark ? 0.30 : 0.24), hue.glow.opacity(0)], center: UnitPoint(x: 0.12, y: -0.1), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [hue.late.opacity(dark ? 0.20 : 0.15), hue.late.opacity(0)], center: UnitPoint(x: 0.85, y: -0.15), startRadius: 0, endRadius: 460)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
