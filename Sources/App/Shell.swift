import AppKit
import SwiftUI

/// The window's frame: tabs in a capsule of clear glass along the top, the pages of a tab as chips under it, and your wallpaper behind it all.
struct Shell: View {
    @ObservedObject var nav: Nav
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject private var book = PermitBook.shared
    @ObservedObject private var net = Online.shared
    @State var query = ""
    @State private var finding = false
    @FocusState private var searching: Bool
    @Namespace private var space
    /// Read here so the window is drawn again when Reduce Transparency changes.
    @Environment(\.accessibilityReduceTransparency) private var plain
    private var place: Page.Place? { Page.places.first { $0.pages.contains(nav.page) } }
    var body: some View {
        ZStack(alignment: .top) {
            if nav.page == .home { HomePage(nav: nav).environment(\.page, .home).environment(\.hue, Page.home.hue) } else {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 72)
                    if let l = place, l.pages.count > 1 { HStack(spacing: 8) { ForEach(l.pages) { p in PageChip(title: p.word, symbol: p.symbol, badge: badge(p), on: p == nav.page) { go(p) } } }.padding(.bottom, 10) }
                    page.environment(\.page, nav.page).environment(\.hue, nav.page.hue).environment(\.turn) { p in go(p) }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .mask { VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 12); Color.black } }
                }
            }
            top.padding(.horizontal, 20).padding(.top, 16)
        }
        .overlay(alignment: .top) { if finding, !query.trimmingCharacters(in: .whitespaces).isEmpty { found.padding(.top, 62).transition(.opacity) } }
        .background { if prefs.windowSkin.finish == .system { if plain || Island.solid { HomePage.floor } else { VistaView() } } else { SkinFill(skin: prefs.windowSkin) } }
        .environment(\.colorScheme, .dark).environment(\.onGlass, prefs.windowSkin.finish.glass && Veneer.detail != 0)
        .ignoresSafeArea().tint(Theme.accentDeep).accentColor(Theme.accentDeep)
        .background { Button("Search") { look(true) }.keyboardShortcut("f").opacity(0).accessibilityHidden(true) }
    }
    /// Close at the left, the tabs with the gear beside them in the middle, search at the right.
    private var top: some View {
        ZStack {
            HStack(spacing: 10) { Color.clear.frame(width: 44, height: 1); if finding { field } else { tabs }
                GlassRound(symbol: Page.gear.symbol, name: Page.gear.name, on: Page.gear.pages.contains(nav.page), badge: nil) { if !Page.gear.pages.contains(nav.page) { go(.settings) } } }
            HStack { GlassRound(symbol: "xmark", name: "Close the window") { MainWindow.shared.close() }; Spacer(); GlassRound(symbol: finding ? "arrow.uturn.backward" : "magnifyingglass", name: finding ? "Close the search" : "Search") { look(!finding) } }
        }.frame(height: 44).environment(\.colorScheme, .dark)
    }
    private var tabs: some View {
        HStack(spacing: 0) { ForEach(Page.tabs) { l in
            let on = l.pages.contains(nav.page)
            Button { if !on { go(l.pages[0]) } } label: {
                Text(l.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(on ? .black : .white).lineLimit(1).fixedSize().padding(.horizontal, 15).frame(height: 36)
                    .background { if on { Capsule().fill(.white).matchedGeometryEffect(id: "tab", in: space) } }.contentShape(Capsule())
            }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
        } }.padding(4).background { GlassSheet(corner: 22) }.environment(\.colorScheme, .dark)
    }
    private var field: some View {
        HStack(spacing: 9) { Image(systemName: "magnifyingglass").opacity(0.7); TextField("", text: $query, prompt: Text("Search every setting").foregroundStyle(.white.opacity(0.6))).textFieldStyle(.plain).focused($searching).onSubmit { if let s = Spot.find(query).first { open(s) } }.onExitCommand { look(false) }.accessibilityLabel("Search") }
            .font(.system(size: 14, weight: .medium)).foregroundStyle(.white).padding(.horizontal, 17).frame(width: 440, height: 44).background { GlassSheet(corner: 22) }.environment(\.colorScheme, .dark).onAppear { searching = true }
    }
    private func look(_ on: Bool) { withAnimation(Island.calm ? nil : .easeOut(duration: 0.16)) { finding = on; if !on { query = ""; searching = false } }; if on { searching = true } }
    private func go(_ p: Page) { withAnimation(Island.calm ? nil : .spring(response: 0.32, dampingFraction: 0.9)) { nav.find = ""; nav.page = p } }
    private var found: some View {
        ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: 1) { results }.padding(8) }.frame(width: 440).frame(maxHeight: 380).fixedSize(horizontal: false, vertical: true)
            .background { ZStack { RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(white: 0.11).opacity(0.97)); Rim(corner: 24) } }.shadow(color: .black.opacity(0.4), radius: 22, y: 10).environment(\.colorScheme, .dark)
    }
    @ViewBuilder private var page: some View {
        switch nav.page {
        case .home: EmptyView()
        case .today: TodayPage()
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
        case .assistant: AssistantPage()
        case .wallpaper: WallpaperPage()
        case .utilities: UtilitiesPage()
        case .convert: ConvertPage()
        case .launcher: LauncherPage()
        case .appearance: AppearancePage(part: nav.part).id(nav.part)
        case .permissions: PermissionsPage()
        case .settings: SettingsPage()
        }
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
    private func open(_ s: Spot) { withAnimation(.easeOut(duration: 0.2)) { nav.go(s); query = ""; finding = false }; searching = false }
}
/// What is chosen, as a piece of clear glass.
struct GlassPill: View {
    let corner: CGFloat
    @Environment(\.colorScheme) private var scheme
    var body: some View { let s = RoundedRectangle(cornerRadius: corner, style: .continuous), dark = scheme == .dark; s.fill(.white.opacity(dark ? 0.15 : 0.75)).overlay { s.strokeBorder(.white.opacity(dark ? 0.2 : 0.95), lineWidth: 0.8) }.shadow(color: .black.opacity(dark ? 0.18 : 0.1), radius: 3, y: 1) }
}
