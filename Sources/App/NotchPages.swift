import SwiftUI

// The pages in Onset's window for things that live in the notch and on the Lock Screen.

/// A switch for one optional tool, for a page of its own.
struct FeatSwitch: View {
    let f: Feat
    @ObservedObject var t = Tools.shared
    var body: some View {
        HStack(spacing: 10) {
            label(f.title, f.blurb); Spacer()
            if t.has(f), let n = f.needs.first(where: { !Access.ok($0) }) { Button("Allow \(n.rawValue)") { Access.ask(n) }.controlSize(.small) }
            Toggle(f.title, isOn: Binding(get: { t.has(f) }, set: { t.set(f, $0) })).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}
/// Shows a page of the notch the way it looks up there.
struct NotchStage<C: View>: View {
    @ViewBuilder let c: () -> C
    var body: some View { c().padding(20).frame(maxWidth: .infinity, alignment: .topLeading).foregroundStyle(.white).background(.black, in: RoundedRectangle(cornerRadius: 26, style: .continuous)).environment(\.colorScheme, .dark) }
}

struct MusicPage: View {
    @ObservedObject var p = Prefs.shared
    @ObservedObject var t = Tools.shared
    @ObservedObject var m = Media.shared
    @Namespace private var space
    /// The usual players, and whatever else is playing now or was chosen before.
    private var players: [(String, String)] {
        var l = Media.players
        for b in [m.track?.bundle ?? "", p.mediaFrom] where !b.isEmpty && !l.contains(where: { $0.0 == b }) { l.append((b, NSWorkspace.shared.urlForApplication(withBundleIdentifier: b).map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? b)) }
        return l
    }
    var body: some View {
        Scroll {
            Head(t: "Music", d: "What plays in the island, and how it sounds")
            if m.track != nil { NotchStage { NowTab(space: space).frame(height: Island.page(.now)) } }
            Panel {
                Text("Player").font(.headline)
                Toggle("Show music and video in the island", isOn: $p.showMedia)
                choice("Follow", $p.mediaFrom) { ForEach(players, id: \.0) { Text($0.1).tag($0.0) } }
                Toggle("Color from the cover behind the player", isOn: $p.look.coverGlow)
                if p.look.coverGlow, p.look.style == .custom { choice("Color", $p.look.player) { ForEach(PlayerLook.allCases) { Text($0.title).tag($0) } } }
                choice("Waveform", $p.look.wave) { ForEach(WaveStyle.allCases.filter { $0 != .live || SoundTap.supported }) { Text($0.title).tag($0) } }
            }.toggleStyle(Trailing())
            Panel {
                FeatSwitch(f: .lyrics)
                if t.has(.lyrics) { Divider(); LyricOptions() }
            }.toggleStyle(Trailing())
            Panel {
                FeatSwitch(f: .mixer)
                if t.has(.mixer) { Divider(); MicRow(); MixerList(); Toggle("Scroll on a slider to move it", isOn: $t.sound.scrollSliders).toggleStyle(Trailing()); Text("The sliders button beside an app's volume opens its equalizer. Drag the points to shape the sound.").font(.system(size: 11.5)).foregroundStyle(.secondary) }
            }
        }
    }
    private func choice<V: Hashable, C: View>(_ n: String, _ v: Binding<V>, @ViewBuilder _ c: () -> C) -> some View { HStack { Text(n).font(.system(size: 13)); Spacer(); Picker(n, selection: v, content: c).labelsHidden().fixedSize() } }
}

struct LockPage: View {
    @ObservedObject var p = Prefs.shared
    var body: some View {
        Scroll {
            Head(t: "Lock Screen", d: "What shows while your Mac is locked")
            if p.lockScreen, p.lock.on, p.lock.scene { LockSketch(lock: p.lock) }
            Panel {
                Toggle(isOn: $p.lockScreen) { label("Use the Lock Screen", "Your password field always stays as macOS draws it") }
                if p.lockScreen { Toggle(isOn: $p.lock.on) { label("Music, battery and more", "Shown while your Mac is locked") } }
            }.toggleStyle(Trailing())
            if p.lockScreen, p.lock.on {
                Panel {
                    Toggle(isOn: $p.lock.scene) { label("Fill the screen while music plays", "A large clock, the cover, and a sun that follows the song") }
                    if p.lock.scene {
                        HStack { Text("Clock").font(.system(size: 13)); Spacer(); ForEach(ClockFace.allCases) { f in
                            Button { p.lock.face = f } label: { Text("9:41").font(f.font(17)).frame(width: 66, height: 34).background(Color.primary.opacity(p.lock.face == f ? 0.14 : 0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(p.lock.face == f ? Theme.accentDeep : .clear, lineWidth: 1.5)).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(f.title).accessibilityAddTraits(p.lock.face == f ? .isSelected : [])
                        } }
                        HStack { Text("Behind it").font(.system(size: 13)); Spacer(); Picker("Behind it", selection: $p.lock.full) { Text("Colors of the cover").tag(false); Text("The whole cover").tag(true) }.pickerStyle(.segmented).labelsHidden().fixedSize() }
                        if p.lock.full { Toggle(isOn: $p.lock.depth) { label("Let the cover stand in front of the clock", "A person or thing on the cover overlaps the time a little. Skipped when it would hide it") } }
                        Toggle(isOn: $p.lock.words) { label("Sing along", Tools.shared.has(.lyrics) ? "The line being sung fills in as it goes" : "Turn on Lyrics on the Music page first") }
                        Toggle(isOn: $p.lock.weather) { label("Weather", Tools.shared.has(.weather) ? "Anyone near your Mac can see it" : "Turn on Weather on its own page first") }
                    }
                }.toggleStyle(Trailing())
                Panel {
                    Text("Shown there").font(.headline)
                    Toggle("Music and controls", isOn: $p.lock.media); Toggle("Battery", isOn: $p.lock.battery); Toggle(isOn: $p.lock.calendar) { label("Next event", "Anyone near your Mac can read its name") }
                    Toggle(isOn: $p.lock.clock) { label("Time", "On the small cards, when nothing is playing") }
                    slide("Height of the small cards", $p.lock.height, 0.05...0.6, "\(Int(p.lock.height * 100))%")
                }.toggleStyle(Trailing())
                Panel { Text("Material").font(.headline); SkinEditor(skin: $p.lock.skin, finishes: [.solid, .gradient, .moonlight, .clear, .frosted]) }
            }
        }
    }
}
/// A small drawing of the scene that follows every change.
struct LockSketch: View {
    let lock: LockPrefs
    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.06, green: 0.08, blue: 0.18), Color(red: 0.24, green: 0.2, blue: 0.42), Color(red: 0.62, green: 0.32, blue: 0.3)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 5) {
                Text("9:41").font(lock.face.font(38)).foregroundStyle(LinearGradient(stops: [.init(color: .white, location: 0.3), .init(color: Theme.ember, location: 1)], startPoint: .top, endPoint: .bottom))
                HStack(spacing: 10) { if lock.weather { Label("18°", systemImage: "cloud.sun.fill") }; if lock.battery { Label("84%", systemImage: "battery.75percent") }; if lock.calendar { Label("Lunch at 1", systemImage: "calendar") } }.font(.system(size: 9.5, weight: .medium)).frame(height: 11)
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(LinearGradient(colors: [Theme.ember, Color(red: 0.25, green: 0.2, blue: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 64, height: 64)
                SunArc(along: 0.36, line: 1.5, sun: 7).frame(width: 150, height: 20)
                if lock.words { Sweep(text: "And the light came over the hill", share: 0.55, size: 10.5).frame(height: 14) }
            }.padding(.top, 14)
        }.frame(height: 212).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).environment(\.colorScheme, .dark).accessibilityHidden(true)
    }
}

struct WeatherPage: View {
    @ObservedObject var t = Tools.shared
    @ObservedObject var w = Weather.shared
    var body: some View {
        Scroll {
            Head(t: "Weather", d: "The sun's path and the hours ahead, in the island")
            if !t.has(.weather) { Invite(f: .weather, title: "See the day ahead in the island", lines: [("sun.horizon", "The sun's path, with sunrise and sunset"), ("clock", "Hour by hour, with rain and UV"), ("lock", "On the Lock Screen too, if you want it")]) }
            if t.has(.weather), w.report != nil { NotchStage { WeatherTab() } }
            if t.has(.weather) { Panel { FeatSwitch(f: .weather); Divider(); WeatherOptions() } }
        }
    }
}

struct PhoneSettings: View {
    @ObservedObject var t = Tools.shared
    var body: some View {
        Scroll {
            Head(t: "Phone", d: "Pass photos, files and links between your phone and this Mac")
            if !t.has(.phone) { Invite(f: .phone, title: "Your phone and this Mac, side by side", lines: [("qrcode.viewfinder", "Scan once with the camera. There's no app to install"), ("wifi", "Straight over your own Wi-Fi, never through a server"), ("arrow.left.arrow.right", "Photos, files and links, both ways")]) }
            if t.has(.phone) { Panel { FeatSwitch(f: .phone); Group { Divider(); HStack { label("Scan to connect", "Your phone's camera opens the page. There's nothing to install."); Spacer(); Button("Show the code") { NotchManager.shared.open(.phone) } } } } }
            if t.has(.phone) { Panel { PhoneOptions() }.toggleStyle(Trailing()) }
        }
    }
}

/// One thing the search in the sidebar can find, and where it lives.
struct Spot: Identifiable {
    let title: String, page: Page; var part: AppearancePage.Part?, tab: SettingsPage.Part?, feat: Feat?, also = ""
    var id: String { "\(page.rawValue)/\(feat?.rawValue ?? "")/\(title)" }
    var symbol: String { feat?.symbol ?? page.symbol }
    private static func many(_ p: Page, _ part: AppearancePage.Part? = nil, _ l: [(String, String)]) -> [Spot] { l.map { Spot(title: $0.0, page: p, part: part, also: $0.1) } }
    private static func own(_ t: SettingsPage.Part, _ l: [(String, String)]) -> [Spot] { l.map { Spot(title: $0.0, page: .settings, tab: t, also: $0.1) } }
    static let settings: [Spot] =
        many(.appearance, .notch, [("Material", "glass gradient black moonlight finish skin"), ("Accent color", "tint colour"), ("Island size", "width height shape round scale notch"), ("Line of light", "dawn glow edge"), ("Hang from the edge", "island external display pill"), ("Outline and shadow", "border edge glow"), ("Volume and brightness style", "hud indicator bar"), ("Headphones style", "airpods animation"), ("Two at once", "split drop second activity"), ("Speed and bounce", "motion animation spring"), ("Swipe to turn pages", "gesture trackpad"), ("Trackpad taps", "haptic feedback"), ("Tabs", "pages order hide")])
        + many(.appearance, .bar, [("Color the menu bar", "background layer"), ("Hide the menu bar", "autohide"), ("Space between menu bar icons", "spacing")])
        + many(.appearance, .dock, [("Dock size and position", "left right bottom magnify"), ("Hide the Dock", "autohide"), ("Layer behind the Dock", "background glass")])
        + many(.appearance, .window, [("Onset's window", "glass background")])
        + many(.music, nil, [("Which player to follow", "spotify apple music source"), ("Player style", "glass cover"), ("Waveform", "bars dots live visualizer"), ("Equalizer", "eq bass treble tone")])
        + many(.lock, nil, [("Lock Screen scene", "full screen cover album art"), ("Lock Screen clock", "font time face"), ("Lyrics on the Lock Screen", "sing along"), ("Lock Screen cards", "battery event")])
        + many(.weather, nil, [("Town for the weather", "city location forecast")]) + many(.phone, nil, [("Where files from your phone go", "iphone android folder airdrop"), ("Keep the same address", "bookmark home screen")])
        + many(.performance, nil, [("Fans", "cooling speed noise"), ("Quiet, Balanced and Full power", "mode turbo"), ("Graphics", "gpu switching")])
        + many(.launcher, nil, [("Launcher shortcut", "wheel grid hot corner")]) + many(.convert, nil, [("Conversion wheel", "shift drag formats")])
        + own(.island, [("Messages and notifications", "mail whatsapp previews text"), ("Charging and low battery", "power"), ("Remind me to unplug at 80%", "battery health"), ("Bluetooth devices", "headphones battery airpods"), ("Upcoming events", "calendar meeting"), ("Overheating alert", "temperature hot"), ("Focus changes", "do not disturb"), ("Replace the volume and brightness indicators", "hud keyboard light"), ("Keyboard language", "input source layout"), ("When nothing is happening", "idle left right readout")])
        + own(.behavior, [("Clipboard history", "copy paste"), ("Open without a click", "hover click pointer swipe"), ("Show on every display", "monitor external"), ("Hide in full screen", "game video"), ("Make room for menus and icons", "menu bar overlap"), ("Fahrenheit", "celsius temperature units"), ("Open Onset at login", "startup launch")])
        + own(.timer, [("Focus rounds", "pomodoro timer"), ("Keep ringing", "timer alarm sound")]) + own(.backup, [("Export or import settings", "backup file move another mac"), ("Reset every setting", "start over defaults"), ("Show the introduction again", "tour welcome first launch")]) + own(.about, [("What's new", "changes version"), ("Updates", "version check")])
        + many(.permissions, nil, [("Accessibility and other access", "privacy allow screen recording calendar location")])
    static var all: [Spot] { Page.allCases.map { Spot(title: $0.title, page: $0) } + settings + Feat.allCases.map { Spot(title: $0.title, page: .features, feat: $0, also: $0.blurb) } }
    /// The best matches first. A match on a name counts for more than one on the words that go with it.
    static func find(_ q: String) -> [Spot] {
        all.enumerated().compactMap { i, s -> (Spot, Int, Int)? in
            if let n = Fuzzy.score(q, s.title), n >= 300 { return (s, n + (s.feat == nil ? 20 : 0), i) }
            let words = q.lowercased().split(separator: " "); return !words.isEmpty && words.allSatisfy { w in (s.also + " " + s.title).lowercased().split { !$0.isLetter && !$0.isNumber }.contains { $0.hasPrefix(w) } } ? (s, 100, i) : nil
        }.sorted { $0.1 == $1.1 ? $0.2 < $1.2 : $0.1 > $1.1 }.prefix(14).map(\.0)
    }
}
