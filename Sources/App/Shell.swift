import AppKit
import SwiftUI

/// The window's frame: the places on the left and the page beside them, on one sheet that is black at the top and melts into glass, as the notch does.
struct Shell: View {
    @ObservedObject var nav: Nav
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject private var book = PermitBook.shared
    @ObservedObject private var net = Online.shared
    @State var query = ""
    @FocusState private var searching: Bool
    @Namespace private var space
    static let side: CGFloat = 188
    var body: some View {
        let hue = nav.page.hue
        HStack(spacing: 0) {
            sidebar.frame(width: Self.side)
            page.environment(\.page, nav.page).environment(\.hue, hue).environment(\.turn) { p in go(p) }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background { ZStack { SkinFill(skin: prefs.windowSkin); if prefs.windowSkin.finish == .system { FrostSheet() } } }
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
        case .airdrop: AirPage()
        case .face: FacePage()
        case .utilities: UtilitiesPage()
        case .convert: ConvertPage()
        case .launcher: LauncherPage()
        case .appearance: AppearancePage(part: nav.part).id(nav.part)
        case .permissions: PermissionsPage()
        case .settings: SettingsPage()
        }
    }
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $query).textFieldStyle(.plain).focused($searching).onSubmit { if let s = Spot.find(query).first { open(s) } }.onExitCommand { query = ""; searching = false }
                if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear the search") }
            }.font(.system(size: 13)).padding(.horizontal, 11).frame(height: 30).background(Color.primary.opacity(0.07), in: Capsule())
            ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: 1) { if query.trimmingCharacters(in: .whitespaces).isEmpty { pages } else { results } }.padding(.bottom, 8) }
        }.padding(.leading, 14).padding(.trailing, 6).padding(.top, 46).padding(.bottom, 6).frame(maxHeight: .infinity, alignment: .top)
    }
    private var pages: some View { ForEach(Array(Page.areas.enumerated()), id: \.offset) { i, a in VStack(alignment: .leading, spacing: 1) { ForEach(a) { row($0) } }.padding(.top, i == 0 ? 0 : 15) } }
    private func go(_ p: Page) { withAnimation(Island.calm ? nil : .easeOut(duration: 0.16)) { nav.find = ""; nav.page = p } }
    private func row(_ l: Page.Place) -> some View {
        let on = l.pages.contains(nav.page)
        return Button { if !on { go(l.pages[0]) } } label: {
            HStack(spacing: 9) {
                Image(systemName: l.symbol).font(.system(size: 13.5, weight: .medium)).frame(width: 21); Text(l.name); Spacer(minLength: 0)
                if let n = l.pages.compactMap(badge).first { Text(n).font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.accentDeep) }
            }
            .font(.system(size: 13, weight: on ? .semibold : .regular)).foregroundStyle(.primary.opacity(on ? 1 : 0.72)).padding(.horizontal, 9).frame(height: 29)
            .background { if on { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.13)).matchedGeometryEffect(id: "pill", in: space) } }.contentShape(Rectangle())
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
                HStack(spacing: 9) { Image(systemName: s.symbol).frame(width: 20).foregroundStyle(.secondary); VStack(alignment: .leading, spacing: 0) { Text(s.title).font(.system(size: 12.5)).lineLimit(2).multilineTextAlignment(.leading); if s.title != s.page.title { Text(s.page.title).font(.system(size: 10.5)).foregroundStyle(.secondary) } }; Spacer(minLength: 0) }
                    .padding(.horizontal, 9).padding(.vertical, 5).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
    private func open(_ s: Spot) { withAnimation(.easeOut(duration: 0.2)) { nav.go(s); query = "" }; searching = false }
}
/// The sheet the pages lie on. In the dark it is black where the window meets the menu bar and lets more of the desktop through further down. Without see-through windows it is a plain page.
struct FrostSheet: View {
    @Environment(\.colorScheme) private var scheme
    private static let night = LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.94), location: 0.16), .init(color: .black.opacity(0.74), location: 0.45), .init(color: .black.opacity(0.52), location: 1)], startPoint: .top, endPoint: .bottom)
    var body: some View {
        if Island.solid { scheme == .dark ? Color(red: 0.07, green: 0.07, blue: 0.075) : Color(nsColor: .windowBackgroundColor) }
        else { ZStack { Behind(kind: scheme == .dark ? .hudWindow : .sidebar); if scheme == .dark { Self.night } else { Color.white.opacity(0.34) } }.allowsHitTesting(false).accessibilityHidden(true) }
    }
}
/// What is chosen, as a piece of clear glass.
struct GlassPill: View {
    let corner: CGFloat
    @Environment(\.colorScheme) private var scheme
    var body: some View { let s = RoundedRectangle(cornerRadius: corner, style: .continuous), dark = scheme == .dark; s.fill(.white.opacity(dark ? 0.15 : 0.75)).overlay { s.strokeBorder(.white.opacity(dark ? 0.2 : 0.95), lineWidth: 0.8) }.shadow(color: .black.opacity(dark ? 0.18 : 0.1), radius: 3, y: 1) }
}
