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
            Head(t: "Music")
            if m.track != nil { NotchStage { NowTab(space: space).frame(height: Island.page(.now)) } }
            Panel {
                Text("Player").font(.headline)
                Toggle("Show music and video in the notch", isOn: $p.showMedia)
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
            Head(t: "Lock Screen")
            if p.lockScreen, p.lock.on { LockSketch(lock: p.lock) }
            Panel {
                Toggle(isOn: $p.lockScreen) { label("Use the Lock Screen", "Your password field always stays as macOS draws it") }
                if p.lockScreen { Toggle(isOn: $p.lock.on) { label("The song", "The cover, a glass player and the words, right on your wallpaper") } }
            }.toggleStyle(Trailing())
            if p.lockScreen, p.lock.on {
                Panel {
                    Group {
                        HStack { Text("Behind it").font(.system(size: 13)); Spacer(); Picker("Behind it", selection: $p.lock.fill) { Text("Your wallpaper").tag(false); Text("The whole cover").tag(true) }.pickerStyle(.segmented).labelsHidden().fixedSize() }
                        if p.lock.fill { Toggle(isOn: $p.lock.depth) { label("Let the cover stand in front of the clock", "A person or thing on the cover overlaps the time a little. Skipped when it would hide it") } } else { Toggle(isOn: $p.lock.big) { label("Large cover", "A click on the cover does the same on the Lock Screen") } }
                        if p.lock.fill {
                            HStack { Text("Clock").font(.system(size: 13)); Spacer(); ForEach(ClockFace.allCases) { f in
                            Button { p.lock.face = f } label: { Text("9:41").font(f.font(17)).frame(width: 66, height: 34).background(Color.primary.opacity(p.lock.face == f ? 0.14 : 0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(p.lock.face == f ? Theme.accentDeep : .clear, lineWidth: 1.5)).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(f.title).accessibilityAddTraits(p.lock.face == f ? .isSelected : [])
                        } }
                        }
                        Toggle(isOn: $p.lock.words) { label("Sing along", Tools.shared.has(.lyrics) ? "The line being sung fills in as it goes" : "Turn on Lyrics on the Music page first") }
                        if p.lock.words { HStack { label("Lyrics", p.lock.under ? "Three lines between the cover and the player" : "A column of lines beside the cover"); Spacer(); Picker("Lyrics", selection: $p.lock.under) { Text("Beside the cover").tag(false); Text("Under the cover").tag(true) }.pickerStyle(.segmented).labelsHidden().fixedSize() } }
                    }
                }.toggleStyle(Trailing())
                Panel { HStack { label("Glass", p.lock.glass == .frosted ? "A deep blur with a thin bright rim" : Lens.ready ? "Uses a kind of macOS glass that Apple hasn't opened to apps. If macOS drops it, plain clear glass takes over" : "Needs macOS 26 to bend at the edges"); Spacer(); Picker("Glass", selection: $p.lock.glass) { ForEach(CardGlass.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented).labelsHidden().fixedSize() } }
            }
        }
    }
}
/// A small drawing of the scene that follows every change.
struct LockSketch: View {
    let lock: LockPrefs
    private var art: LinearGradient { LinearGradient(colors: [Theme.ember, Color(red: 0.25, green: 0.2, blue: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing) }
    var body: some View {
        let big = lock.big && !lock.fill
        ZStack(alignment: .top) {
            if lock.fill { art } else { PeakPhoto().overlay(.black.opacity(0.16)) }
            VStack(spacing: 7) {
                VStack(spacing: -2) { Text("Tuesday 9 September").font(.system(size: 8.5, weight: .semibold)); Text("9:41").font(lock.face.font(38)) }
                Spacer(minLength: 0)
                let less = lock.words && lock.under, z: CGFloat = less ? 64 : 104
                if big { RoundedRectangle(cornerRadius: 7, style: .continuous).fill(art).frame(width: z, height: z).shadow(color: .black.opacity(0.3), radius: 8, y: 4) }
                if less { VStack(spacing: 3) { Text("And the light came over the hill"); Text("Slowly, then all at once").opacity(0.5) }.font(.system(size: 10.5, weight: .bold)).frame(height: 33) }
                VStack(spacing: 5) { HStack(spacing: 6) { if !big { RoundedRectangle(cornerRadius: 4, style: .continuous).fill(art).frame(width: 18, height: 18) }; Text("First Light").font(.system(size: 9, weight: .semibold)); if !big { Spacer() } }; Capsule().fill(.white.opacity(0.35)).frame(height: 3).overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 46) }; HStack(spacing: 14) { ForEach(["backward.fill", "pause.fill", "forward.fill"], id: \.self) { Image(systemName: $0) } }.font(.system(size: 10)) }.padding(9).frame(width: 128).background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 10, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.3), lineWidth: 0.7) }
            }.padding(.vertical, 14)
            if lock.words, !lock.under { VStack(alignment: .leading, spacing: 5) { Text("And the light came over the hill"); Text("Slowly, then all at once").opacity(0.5); Text("Every window turned to gold").opacity(0.35) }.font(.system(size: 12, weight: .bold)).frame(width: 112, alignment: .leading).offset(x: 144, y: 92) }
        }.frame(height: 268).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).environment(\.colorScheme, .dark).accessibilityHidden(true)
    }
}

struct WeatherPage: View {
    @ObservedObject var t = Tools.shared
    @ObservedObject var w = Weather.shared
    var body: some View {
        Scroll {
            Head(t: "Weather")
            if !t.has(.weather) { Invite(f: .weather, title: "See the day ahead in the notch", lines: [("sun.horizon", "The sun's path, with sunrise and sunset"), ("clock", "Hour by hour, with rain and UV")]) }
            if t.has(.weather), w.report != nil { NotchStage { WeatherTab() } }
            if t.has(.weather) { Panel { FeatSwitch(f: .weather); Divider(); WeatherOptions() } }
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
        many(.appearance, .notch, [("Material", "glass gradient black moonlight finish skin"), ("Accent color", "tint colour"), ("Notch size", "width height shape round scale notch"), ("Line of light", "dawn glow edge"), ("Hang from the edge", "island external display pill"), ("Outline and shadow", "border edge glow"), ("Volume and brightness style", "hud indicator bar"), ("Headphones style", "airpods animation"), ("Two at once", "split drop second activity"), ("Speed and bounce", "motion animation spring"), ("Swipe to turn pages", "gesture trackpad"), ("Trackpad taps", "haptic feedback"), ("Tabs", "pages order hide")])
        + many(.appearance, .bar, [("Color the menu bar", "background layer"), ("Hide the menu bar", "autohide"), ("Space between menu bar icons", "spacing")])
        + many(.appearance, .dock, [("Dock size and position", "left right bottom magnify"), ("Hide the Dock", "autohide"), ("Layer behind the Dock", "background glass")])
        + many(.appearance, .desktop, [("Snow, rain and other effects", "weather desktop wallpaper storm autumn leaves blossom petals fireflies bubbles confetti animation")])
        + many(.appearance, .window, [("Onset's window", "glass background")])
        + many(.wallpaper, nil, [("Live wallpaper", "moving video desktop background gallery"), ("Use your own video as wallpaper", "movie mp4 mov")])
        + many(.assistant, nil, [("Connect an AI", "claude chatgpt openai ollama jarvis key agent"), ("Model for the assistant", "ai choose")])
        + many(.music, nil, [("Which player to follow", "spotify apple music source"), ("Player style", "glass cover"), ("Waveform", "bars dots live visualizer"), ("Equalizer", "eq bass treble tone")])
        + many(.lock, nil, [("Lock Screen scene", "full screen cover album art"), ("Lock Screen clock", "font time face"), ("Lyrics on the Lock Screen", "sing along beside under"), ("Glass on the Lock Screen", "clear soft frosted player")])
        + many(.weather, nil, [("Town for the weather", "city location forecast")]) + many(.airdrop, nil, [("AirDrop at the edge", "share send swipe side drag"), ("Light when sending and receiving", "animation effect splash ripple receive arrive")])
        + many(.face, nil, [("Add your face", "face id scan recognize camera password unlock"), ("Locked apps", "face id protect app"), ("Unlock this Mac with your face", "face id lock screen touch id login"), ("Fill in password windows", "face id touch id admin prompt")])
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
