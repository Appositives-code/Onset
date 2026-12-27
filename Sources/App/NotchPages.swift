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
            Toggle(f.title, isOn: Binding(get: { t.has(f) }, set: { t.set(f, $0) })).labelsHidden().toggleStyle(Flip())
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
    /// Onset draws the clock itself over a live wallpaper.
    private var films: Bool { !Tools.shared.wall.id.isEmpty && Tools.shared.wall.lock }
    var body: some View {
        Scroll {
            Head(t: "Lock Screen")
            if p.lockScreen, p.lock.on {
                HStack(spacing: 14) { ForEach(LockMode.allCases) { x in let on = p.lock.mode == x
                    Button { withAnimation(.easeOut(duration: 0.18)) { p.lock.mode = x } } label: { VStack(spacing: 8) {
                        LockSketch(lock: p.lock, mode: x).overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(on ? 1 : 0.16), lineWidth: on ? 2.5 : 1) }
                        VStack(spacing: 1) { Text(x.title).font(.system(size: 13, weight: .semibold)); Text(x.note).font(.system(size: 11.5)).foregroundStyle(.secondary) }.lineLimit(1).minimumScaleFactor(0.8)
                    }.contentShape(Rectangle()) }.buttonStyle(Press()).accessibilityLabel(x.title).accessibilityAddTraits(on ? .isSelected : [])
                } }
            }
            Panel {
                Toggle(isOn: $p.lockScreen) { label("Use the Lock Screen", "Your password field always stays as macOS draws it") }
                if p.lockScreen { Toggle(isOn: $p.lock.on) { label("The song", "The cover, a glass player and the words, right on your wallpaper") } }
            }.toggleStyle(Trailing())
            if p.lockScreen, p.lock.on {
                Panel {
                    Group {
                        if p.lock.mode != .stage { Toggle(isOn: $p.lock.big) { label("Large cover", "A click on the cover does the same on the Lock Screen") } }
                        if p.lock.mode == .photo || films {
                            Toggle(isOn: $p.lock.depth) { label("Depth", "Whoever or whatever stands out in the wallpaper or on the cover stands in front of the clock. Skipped when it would hide the time") }
                            HStack { Text("Clock").font(.system(size: 13)); Spacer(); ForEach(ClockFace.allCases) { f in
                                Button { p.lock.face = f } label: { Text("9:41").font(f.font(17)).frame(width: 66, height: 34).background(Color.primary.opacity(p.lock.face == f ? 0.14 : 0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(p.lock.face == f ? Theme.accentDeep : .clear, lineWidth: 1.5)).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(f.title).accessibilityAddTraits(p.lock.face == f ? .isSelected : [])
                            } }
                        }
                        Toggle(isOn: $p.lock.words) { label("Sing along", Tools.shared.has(.lyrics) ? "The words move with the song" : "Turn on Lyrics on the Music page first") }
                    }
                }.toggleStyle(Trailing())
                Panel { HStack { label("Glass", p.lock.glass == .frosted ? "A deep blur with a thin bright rim" : Lens.ready ? "Uses a kind of macOS glass that Apple hasn't opened to apps. If macOS drops it, plain clear glass takes over" : "Needs macOS 26 to bend at the edges"); Spacer(); Segments("Glass", $p.lock.glass, CardGlass.allCases.map { ($0, $0.title) }) } }
            }
        }
    }
}
/// A small drawing of one of the three scenes that follows every change.
struct LockSketch: View {
    let lock: LockPrefs, mode: LockMode
    private var art: some View { ZStack { LinearGradient(colors: [Color(white: 0.86), Color(white: 0.42)], startPoint: .topLeading, endPoint: .bottomTrailing); Circle().fill(.white.opacity(0.85)).scaleEffect(0.42).offset(x: 6, y: -6) } }
    private func cover(_ z: CGFloat) -> some View { art.frame(width: z, height: z).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)).shadow(color: .black.opacity(0.35), radius: 6, y: 3) }
    private func words(_ z: CGFloat, _ a: HorizontalAlignment) -> some View { VStack(alignment: a, spacing: z * 0.45) { ForEach([(1.0, 1.0), (0.45, 0.8), (0.3, 0.92)], id: \.0) { o, w in Capsule().fill(.white.opacity(o)).frame(width: 62 * w * z / 7, height: z * 0.62) } } }
    private var player: some View {
        VStack(spacing: 4) { Capsule().fill(.white.opacity(0.35)).frame(height: 2.5).overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 26) }; HStack(spacing: 9) { ForEach(["backward.fill", "pause.fill", "forward.fill"], id: \.self) { Image(systemName: $0) } }.font(.system(size: 7)) }
            .padding(7).frame(width: 78).background(.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 8, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.3), lineWidth: 0.6) }
    }
    var body: some View {
        ZStack(alignment: .top) {
            Color.clear.overlay { if mode == .photo { art.overlay(.black.opacity(0.3)) } else if mode == .stage { art.blur(radius: 22).scaleEffect(1.3).overlay(.black.opacity(0.32)) } else { PeakPhoto().overlay(.black.opacity(0.16)) } }
            Text("9:41").font(lock.face.font(20)).padding(.top, 12)
            if mode == .stage { HStack(spacing: 14) { VStack(spacing: 6) { cover(74); player }; if lock.words { words(9, .leading) } }.padding(.top, 44) }
            else { VStack(spacing: 7) { if lock.big { cover(lock.words ? 50 : 72) }; if lock.words { words(6, .center) }; player }.frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 14) }
        }.frame(height: 176).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).environment(\.colorScheme, .dark).accessibilityHidden(true)
    }
}

struct WeatherPage: View {
    @ObservedObject var t = Tools.shared
    @ObservedObject var w = Weather.shared
    var body: some View {
        Scroll {
            Head(t: "Weather")
            if !t.has(.weather) { Invite(f: .weather, title: "See the day ahead", lines: [("sun.horizon", "The sun's path, with sunrise and sunset"), ("clock", "Hour by hour, with rain and UV")]) }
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
        many(.appearance, .notch, [("Material", "glass gradient black moonlight finish skin"), ("Accent color", "tint colour"), ("Notch size", "width height shape round scale notch"), ("Line of light", "dawn glow edge"), ("Hang from the edge", "island external display pill"), ("Outline and shadow", "border edge glow"), ("Speed and bounce", "motion animation spring"), ("Trackpad taps", "haptic feedback")])
        + many(.appearance, .bar, [("Color the menu bar", "background layer"), ("Match the menu bar to my wallpaper", "automatic color taskbar"), ("Hide the menu bar", "autohide"), ("Space between menu bar icons", "spacing")])
        + many(.appearance, .dock, [("Dock size and position", "left right bottom magnify"), ("Hide the Dock", "autohide"), ("Layer behind the Dock", "background glass"), ("Match the Dock to my wallpaper", "automatic color taskbar")])
        + many(.appearance, .desktop, [("Snow, rain and other effects", "weather desktop wallpaper storm autumn leaves blossom petals fireflies bubbles confetti animation")])
        + many(.appearance, .window, [("Onset's window", "glass background")])
        + many(.wallpaper, nil, [("Live wallpaper", "moving video desktop background gallery"), ("Use your own video as wallpaper", "movie mp4 mov"), ("Text on your wallpaper", "words day time clock font style"), ("Depth on the wallpaper", "3d in front behind person character"), ("Text on the Lock Screen", "words style clock")])
        + many(.assistant, nil, [("Connect an AI", "gemini google ollama jarvis key agent"), ("Model for the assistant", "ai choose")])
        + many(.today, nil, [("Calendar and events", "agenda meetings"), ("Clipboard", "copied text"), ("Notifications", "inbox messages"), ("Volume of each app", "mixer sound"), ("Stopwatch", "timer clock")])
        + many(.music, nil, [("Which player to follow", "spotify apple music source"), ("Player style", "glass cover"), ("Waveform", "bars dots live visualizer"), ("Equalizer", "eq bass treble tone")])
        + many(.lock, nil, [("Lock Screen scene", "full screen cover album art"), ("Lock Screen clock", "font time face"), ("Lyrics on the Lock Screen", "sing along beside under"), ("Glass on the Lock Screen", "clear soft frosted player")])
        + many(.weather, nil, [("Town for the weather", "city location forecast")]) + many(.airdrop, nil, [("AirDrop at the edge", "share send swipe side drag"), ("Light when sending and receiving", "animation effect splash ripple receive arrive")])
        + many(.performance, nil, [("Fans", "cooling speed noise"), ("Quiet, Balanced and Full power", "mode turbo"), ("Graphics", "gpu switching")])
        + many(.launcher, nil, [("Launcher shortcut", "wheel grid shortcut")]) + many(.convert, nil, [("Conversion wheel", "shift drag formats")])
        + own(.island, [("Messages and notifications", "mail whatsapp previews text"), ("Notifications only in the notch", "hide mac banners alerts clean top right"), ("Charging and low battery", "power"), ("Remind me to unplug at 80%", "battery health"), ("Bluetooth devices", "headphones battery airpods"), ("Upcoming events", "calendar meeting"), ("Overheating alert", "temperature hot"), ("Keyboard language", "input source layout")])
        + own(.behavior, [("Clipboard history", "copy paste"), ("Open without a click", "hover click pointer swipe"), ("Show on every display", "monitor external"), ("Hide in full screen", "game video"), ("Fahrenheit", "celsius temperature units"), ("Open Onset at login", "startup launch")])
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
