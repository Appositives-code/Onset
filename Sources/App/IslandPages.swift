import AppKit
import SwiftUI

// The pages of the open island, all drawn for its one width.

/// A tile inside the island. Its corner is the island's own, less the space between them.
struct Tile: ViewModifier {
    var on = false, corner = Island.inner
    func body(content: Content) -> some View { content.background(on ? Theme.accent : Theme.faint, in: RoundedRectangle(cornerRadius: corner, style: .continuous)).contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous)) }
}
extension View { func tile(_ on: Bool = false, corner: CGFloat = 14) -> some View { modifier(Tile(on: on, corner: corner)) } }

/// A page's name, with its small actions on the right.
struct PageHead<C: View>: View {
    let t: String; @ViewBuilder var more: C
    init(_ t: String, @ViewBuilder more: () -> C) { self.t = t; self.more = more() }
    var body: some View { HStack(spacing: 14) { Text(t).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle); Spacer(minLength: 8); more }.frame(height: 18) }
}
extension PageHead where C == EmptyView { init(_ t: String) { self.init(t) { EmptyView() } } }
struct Word: View { let t: String, a: () -> Void; init(_ t: String, _ a: @escaping () -> Void) { self.t = t; self.a = a }
    var body: some View { Button(t, action: a).buttonStyle(.plain).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.accent) } }
/// Says why a page is empty, and what to do about it.
struct Hollow: View {
    let symbol: String, t: String, d: String; var act: (String, () -> Void)?
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: symbol).font(.system(size: 19)).foregroundStyle(Theme.accent).frame(height: 24)
            Text(t).font(.system(size: 14, weight: .semibold)); Text(d).font(.system(size: 12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            if let a = act { Button(a.0, action: a.1).buttonStyle(Pill()).padding(.top, 3) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
/// A round button with one symbol.
struct Dot: View {
    let s: String, t: String; var z: CGFloat = 13, size: CGFloat = 34, main = false; let a: () -> Void
    var body: some View {
        Button(action: a) { Image(systemName: s).font(.system(size: z, weight: .semibold)).foregroundStyle(main ? Theme.paper : Theme.ink).morphs().frame(width: size, height: size).background(main ? Theme.accent : Theme.ink.opacity(0.13), in: Circle()).contentShape(Circle()) }
            .buttonStyle(.plain).help(t).accessibilityLabel(t)
    }
}

struct NowTab: View {
    @ObservedObject var tools = Tools.shared
    @ObservedObject var words = Lyrics.shared
    @ObservedObject var next = UpNext.shared
    @ObservedObject var m = Media.shared
    var space: Namespace.ID?, lead = true
    var body: some View {
        if let t = m.track {
            VStack(spacing: 11) {
                HStack(spacing: 13) {
                    Button { m.openPlayer() } label: {
                        Artwork(size: 58, space: space, lead: lead).overlay { if tools.has(.movingCovers) { CoverAlive(size: 58) } }.overlay(alignment: .bottomTrailing) { if m.art != nil, let i = m.appIcon { Image(nsImage: i).resizable().frame(width: 20, height: 20).offset(x: 6, y: 5) } }
                    }.buttonStyle(.plain).help("Open the player").accessibilityLabel("Open the player")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                        Text(t.artist.isEmpty ? t.album : t.artist).font(.system(size: 12.5)).foregroundStyle(Theme.dim).lineLimit(1)
                    }
                    Spacer(minLength: 4); Wave(on: m.playing, tint: Theme.tone(m.tint)).padding(.trailing, 3)
                }.frame(height: 58)
                if next.open { UpNextView().frame(height: 83) } else if !words.lines.isEmpty { LyricsView().frame(height: 83).mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.24), .init(color: .black, location: 0.76), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)) }
                Scrubber(inline: true)
                HStack(spacing: 0) {
                    small("shuffle", "Shuffle") { m.send(.shuffle) }; Spacer(minLength: 0)
                    big("backward.fill", 17, "Previous track") { m.send(.previous) }; Spacer(minLength: 0)
                    big(m.playing ? "pause.fill" : "play.fill", 27, m.playing ? "Pause" : "Play") { m.send(.toggle) }; Spacer(minLength: 0)
                    big("forward.fill", 17, "Next track") { m.send(.next) }; Spacer(minLength: 0)
                    if UpNext.can(t.bundle) { MediaButton(s: "list.bullet", z: 13, t: next.open ? "Hide what's next" : "What's next", tint: next.open ? Theme.accent : Theme.dim) { next.toggle() }; Spacer(minLength: 0) }
                    OutputMenu().foregroundStyle(Theme.dim).contextMenu { Button("Repeat") { m.send(.repeats) } }
                }.frame(height: 40)
            }
        } else { DayGlance() }
    }
    private func small(_ s: String, _ t: String, _ a: @escaping () -> Void) -> some View { MediaButton(s: s, z: 13, t: t, tint: Theme.dim, a: a) }
    private func big(_ s: String, _ z: CGFloat, _ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Image(systemName: s).font(.system(size: z)).frame(width: 48, height: 40).contentShape(Rectangle()).morphs() }.buttonStyle(.plain).accessibilityLabel(t) }
}
/// Shown when nothing plays: the date, and what is next.
struct DayGlance: View {
    @ObservedObject var cal = CalendarStore.shared
    @ObservedObject var bat = Battery.shared
    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            TimelineView(.everyMinute) { t in
                VStack(alignment: .leading, spacing: 0) {
                    Text(t.date, format: .dateTime.weekday(.wide)).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.accent)
                    Text(t.date, format: .dateTime.day()).font(.system(size: 46, weight: .medium)).monospacedDigit().frame(height: 52)
                    Text(t.date, format: .dateTime.month(.wide)).font(.system(size: 12.5)).foregroundStyle(Theme.dim)
                    Spacer(minLength: 0)
                    if bat.present { HStack(spacing: 4) { Image(systemName: bat.symbol).foregroundStyle(bat.charging ? Theme.accent : bat.percent <= 20 ? Theme.flare : Theme.dim); Text("\(bat.percent)%") }.font(.system(size: 11.5)).foregroundStyle(Theme.dim).monospacedDigit().help(bat.status) }
                }
            }.frame(width: 92, alignment: .leading)
            VStack(alignment: .leading, spacing: 8) {
                if !cal.authorized { Text("See what's next").font(.system(size: 13, weight: .semibold)); Text("Your events and their Join buttons can sit here.").font(.system(size: 12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true); Button("Connect Calendar") { cal.ask() }.buttonStyle(Pill()) }
                else if cal.items.isEmpty { Text("Nothing planned").font(.system(size: 13, weight: .semibold)); Text("Today and tomorrow are clear. Play something and it shows up here.").font(.system(size: 12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
                else { ForEach(cal.items.prefix(3)) { EventRow(i: $0, day: true) } }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 1)
        }.frame(maxHeight: .infinity, alignment: .top)
    }
}

struct CalendarTab: View {
    @ObservedObject var cal = CalendarStore.shared
    @State private var day = Calendar.current.startOfDay(for: Date())
    private let c = Calendar.current
    private var week: [Date] { let s = c.dateInterval(of: .weekOfYear, for: day)?.start ?? day; return (0..<7).compactMap { c.date(byAdding: .day, value: $0, to: s) } }
    var body: some View {
        if !cal.authorized { Hollow(symbol: "calendar", t: "Your day, in the island", d: "Allow Calendar access to see events and join calls.", act: ("Connect Calendar", { cal.ask() })) }
        else { VStack(spacing: 9) {
            PageHead(day.formatted(.dateTime.month(.wide).year())) {
                arrow("chevron.left", "Previous week", -7); if !c.isDateInToday(day) { Word("Today") { day = c.startOfDay(for: Date()) } }; arrow("chevron.right", "Next week", 7)
            }
            HStack(spacing: 0) { ForEach(week, id: \.self) { d in
                let on = c.isDate(d, inSameDayAs: day), today = c.isDateInToday(d)
                Button { day = c.startOfDay(for: d) } label: {
                    VStack(spacing: 2) {
                        Text(d, format: .dateTime.weekday(.narrow)).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.dim)
                        Text("\(c.component(.day, from: d))").font(.system(size: 14, weight: today || on ? .semibold : .regular)).monospacedDigit().foregroundStyle(on ? Theme.paper : today ? Theme.accent : Theme.ink).frame(width: 30, height: 30).background(on ? Theme.accent : .clear, in: Circle())
                        Circle().fill(cal.busy.contains(d) ? Theme.accent : .clear).frame(width: 3.5, height: 3.5)
                    }.frame(maxWidth: .infinity).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(d.formatted(date: .complete, time: .omitted)).accessibilityAddTraits(on ? .isSelected : [])
            } }.frame(height: 52)
            if cal.agenda.isEmpty { Text(c.isDateInToday(day) ? "Nothing planned today." : "Nothing planned.").font(.system(size: 12.5)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity, maxHeight: .infinity) }
            else { ScrollView(showsIndicators: false) { VStack(spacing: 8) { ForEach(cal.agenda) { EventRow(i: $0) } } }.id(day) }
        }.onAppear { load() }.onChange(of: day) { _, _ in load() }.onChange(of: cal.items) { _, _ in load() } }
    }
    private func load() { cal.load(day: day, month: day) }
    private func arrow(_ s: String, _ t: String, _ n: Int) -> some View { Button { day = c.date(byAdding: .day, value: n, to: day) ?? day } label: { Image(systemName: s).font(.system(size: 11, weight: .semibold)).frame(width: 22, height: 18).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(Theme.dim).help(t).accessibilityLabel(t) }
}

struct InboxTab: View {
    @ObservedObject var i = Inbox.shared
    @ObservedObject var p = Prefs.shared
    var body: some View {
        Group {
            if !KeyTap.trusted { Hollow(symbol: "bell", t: "Notifications in one place", d: "Onset needs Accessibility access to read banners as they appear.", act: ("Allow access", { KeyTap.ask() })) }
            else if i.notes.isEmpty && i.badges.isEmpty { Hollow(symbol: "bell", t: "Nothing new", d: "Notifications from every app gather here as they arrive.") }
            else { VStack(spacing: 9) {
                PageHead(i.notes.isEmpty ? "Unread" : "Notifications") { if !i.notes.isEmpty { Word("Clear") { i.notes = [] } } }
                if !i.badges.isEmpty { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(i.badges) { b in
                    Button { if let x = b.path { NSWorkspace.shared.open(URL(fileURLWithPath: x)) } } label: { HStack(spacing: 6) { AppIcon(bundle: nil, path: b.path, size: 20); Text(b.label).font(.system(size: 12, weight: .semibold)).monospacedDigit() }.padding(.leading, 6).padding(.trailing, 10).frame(height: 30).tile(corner: 15) }.buttonStyle(.plain).help(b.name).accessibilityLabel("\(b.name), \(b.label) unread")
                } } }.frame(height: 30) }
                if i.notes.isEmpty { Spacer(minLength: 0) } else { ScrollView(showsIndicators: false) { LazyVStack(spacing: 6) { ForEach(i.notes) { n in
                    Button { i.open(n) } label: { HStack(spacing: 10) {
                        AppIcon(bundle: n.bundle, size: 28)
                        VStack(alignment: .leading, spacing: 0) { Text(p.messagePreviews ? n.title : n.app).font(.system(size: 12.5, weight: .medium)); Text(p.messagePreviews ? n.body : "New notification").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }.lineLimit(1)
                        Spacer(minLength: 4); Text(n.date, style: .time).font(.system(size: 10.5)).foregroundStyle(Theme.dim)
                    }.frame(height: 34).contentShape(Rectangle()) }.buttonStyle(.plain).contextMenu { Button("Mute \(n.app) in Onset") { p.mutedApps.append(n.app); i.notes.removeAll { $0.app == n.app } } }
                } } } }
            } }
        }.onAppear { i.unseen = 0 }.onDisappear { i.unseen = 0 }
    }
}

struct ShelfTab: View {
    @ObservedObject var s = Shelf.shared
    @ObservedObject var c = Clipboard.shared
    @ObservedObject var p = Prefs.shared
    @ObservedObject var tools = Tools.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PageHead("Shelf") {
                if s.files.isEmpty { Word("Add files") { s.choose() } }
                else { Word("AirDrop") { s.airDrop() }; if tools.has(.phone) { Word("To phone") { PhoneLink.shared.offer(s.files); NotchManager.shared.open(.phone) } }; if tools.has(.links) { LinkWord() }; Word(s.zipping ? "Zipping…" : "Zip") { s.zip() }; Word("Clear") { s.clear() } }
            }
            if s.files.isEmpty { DropArea(symbol: "tray.and.arrow.down", t: "Drop files here to keep them handy").frame(height: 86) }
            else { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(s.files, id: \.self) { f in
                VStack(spacing: 3) { Image(nsImage: NSWorkspace.shared.icon(forFile: f.path)).resizable().frame(width: 46, height: 46); Text(f.lastPathComponent).font(.system(size: 10.5)).lineLimit(1).truncationMode(.middle) }
                    .padding(.horizontal, 6).frame(width: 82, height: 86).tile()
                    .onDrag { NSItemProvider(contentsOf: f) ?? NSItemProvider() }.onTapGesture(count: 2) { NSWorkspace.shared.open(f) }
                    .contextMenu { Button("Open") { NSWorkspace.shared.open(f) }; Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([f]) }; Button("Remove from Shelf") { s.remove(f) } }
            } } }.frame(height: 86) }
            PageHead("Clipboard") { if p.clipboardOn, !c.clips.isEmpty { Word("Clear") { c.clear() } } }.padding(.top, 4)
            if !p.clipboardOn { HStack(alignment: .top, spacing: 12) { Text("Keep the last 20 things you copy. Passwords are skipped and nothing is saved to disk.").font(.system(size: 12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0); Button("Turn on") { p.clipboardOn = true }.buttonStyle(Pill()).fixedSize() } }
            else if c.clips.isEmpty { Text("Copy something and it shows up here.").font(.system(size: 12)).foregroundStyle(Theme.dim) }
            else { ScrollView(showsIndicators: false) { LazyVStack(spacing: 5) { ForEach(c.clips) { x in
                Button { c.copy(x) } label: { Label(x.kind == .files ? x.files.map(\.lastPathComponent).joined(separator: ", ") : x.kind == .picture ? "Picture" : x.line, systemImage: x.kind == .files ? "doc" : x.kind == .picture ? "photo" : "text.alignleft").labelStyle(ClipLabel(plain: x.kind == .text)).font(.system(size: 12)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 11).frame(height: 28).tile(corner: 10) }.buttonStyle(.plain).help("Copy again")
            } } } }
            Spacer(minLength: 0)
        }
    }
}
struct ClipLabel: LabelStyle { let plain: Bool; func makeBody(configuration c: Configuration) -> some View { HStack(spacing: 5) { if !plain { c.icon.foregroundStyle(Theme.accent) }; c.title } } }
struct DropArea: View {
    let symbol: String, t: String; var d: String?
    var body: some View {
        VStack(spacing: 4) { Image(systemName: symbol).font(.system(size: 19)).foregroundStyle(Theme.accent); Text(t).font(.system(size: 12)).foregroundStyle(Theme.ink.opacity(0.8)); if let d { Text(d).font(.system(size: 11)).foregroundStyle(Theme.dim) } }.multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(RoundedRectangle(cornerRadius: Island.inner, style: .continuous).strokeBorder(Theme.ink.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
    }
}

/// Two words side by side, one of them chosen.
struct Halves: View {
    let a: String, b: String; @Binding var second: Bool
    var body: some View { HStack(spacing: 2) { half(a, false); half(b, true) }.padding(2).background(Theme.faint, in: Capsule()) }
    private func half(_ t: String, _ v: Bool) -> some View { Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { second = v } } label: { Text(t).font(.system(size: 12, weight: .medium)).foregroundStyle(second == v ? Theme.ink : Theme.dim).padding(.horizontal, 12).frame(height: 24).background { if second == v { Capsule().fill(Theme.ink.opacity(0.16)) } }.contentShape(Capsule()) }.buttonStyle(.plain).accessibilityAddTraits(second == v ? .isSelected : []) }
}
struct TimerTab: View {
    @ObservedObject var t = Countdown.shared
    @ObservedObject var w = Stopwatch.shared
    @State private var up = Stopwatch.shared.active && !Countdown.shared.active
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Halves(a: "Timer", b: "Stopwatch", second: $up); Spacer(); if !up, !t.active { Word("Focus rounds") { t.startRounds() }.help("Focus and break stretches, one after another") } }.frame(height: 28)
            if up { StopwatchView() } else if t.active { running } else {
                HStack(spacing: 8) { ForEach(Array(Tools.shared.tools.timers.prefix(5).enumerated()), id: \.offset) { _, m in
                    Button { t.start(Double(m) * 60) } label: { VStack(spacing: 0) { Text("\(m)").font(.system(size: 23, weight: .medium)).monospacedDigit(); Text("min").font(.system(size: 11)).foregroundStyle(Theme.dim) }.frame(maxWidth: .infinity).frame(height: 78).tile(corner: Island.inner) }.buttonStyle(.plain).accessibilityLabel("\(m) minutes")
                } }
            }
        }
    }
    private var running: some View {
        HStack(spacing: 18) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Ring(value: 1 - t.progress, tint: Theme.ember, line: 6) { Text(Countdown.clock(t.left)).font(.system(size: 17, weight: .medium)).monospacedDigit() }.frame(width: 76, height: 76).padding(3)
            }
            VStack(alignment: .leading, spacing: 9) {
                Text(t.paused != nil ? "Paused" : t.stage ?? "Counting down").font(.system(size: 14, weight: .semibold))
                HStack(spacing: 8) { Dot(s: t.paused == nil ? "pause.fill" : "play.fill", t: t.paused == nil ? "Pause" : "Resume", main: true) { t.toggle() }; Dot(s: "goforward.plus", t: "One more minute") { t.add(60) }; if t.stage != nil { Dot(s: "forward.end.fill", t: "Skip to the next stretch") { t.skip() } }; Dot(s: "xmark", t: "Stop") { t.cancel() } }
            }
            Spacer(minLength: 0)
        }
    }
}
struct StopwatchView: View {
    @ObservedObject var w = Stopwatch.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TimelineView(.periodic(from: .now, by: w.running ? 0.1 : 60)) { _ in Text(Stopwatch.clock(w.time(), tenths: true)).font(.system(size: 40, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6) }
                Spacer(minLength: 4)
                if w.active { Dot(s: "arrow.counterclockwise", t: "Reset", size: 38) { w.reset() } }; if w.running { Dot(s: "flag.fill", t: "Lap", size: 38) { w.lap() } }
                Dot(s: w.running ? "pause.fill" : "play.fill", t: w.running ? "Pause" : "Start", z: 15, size: 38, main: true) { w.toggle() }
            }.frame(height: 78)
            if !w.laps.isEmpty { ScrollView(showsIndicators: false) { VStack(spacing: 6) { ForEach(Array(w.laps.enumerated()), id: \.offset) { i, t in HStack { Text("Lap \(w.laps.count - i)").foregroundStyle(Theme.dim); Spacer(); Text(Stopwatch.clock(t, tenths: true)).monospacedDigit() }.font(.system(size: 12)) } } } }
        }
    }
}

struct ActivityTab: View {
    @ObservedObject var s = Stats.shared
    @ObservedObject var p = Prefs.shared
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("CPU temperature").font(.system(size: 11.5)).foregroundStyle(Theme.dim)
                    Text(s.cpuTemp.map { p.temp($0) } ?? "n/a").font(.system(size: 34, weight: .medium)).monospacedDigit()
                    HStack(spacing: 4) { Text("GPU").foregroundStyle(Theme.dim); Text(s.gpuTemp.map { p.temp($0) } ?? "n/a") }.font(.system(size: 11.5)).monospacedDigit()
                }.fixedSize()
                Spark(values: s.tempHistory, range: 30...105, tint: Theme.heat(s.cpuTemp ?? 0)).frame(height: 62)
            }.frame(height: 76)
            VStack(spacing: 11) {
                row("CPU", s.cpu, "\(Int((s.cpu * 100).rounded()))%"); row("GPU", s.gpu ?? 0, s.gpu.map { "\(Int(($0 * 100).rounded()))%" } ?? "n/a"); row("Memory", s.memPressure, "\(Int((s.memPressure * 100).rounded()))%")
            }
            HStack(spacing: 0) {
                note("arrow.down", rate(s.netIn)); Spacer(minLength: 4); note("arrow.up", rate(s.netOut))
                if let w = s.watts { Spacer(minLength: 4); note("bolt", String(format: "%.0f W", w)) }
                if let f = s.fans.first { Spacer(minLength: 4); note("fan", "\(Int(f.rpm))") }
            }.padding(.top, 2)
            Spacer(minLength: 0)
        }
    }
    private func note(_ i: String, _ t: String) -> some View { HStack(spacing: 4) { Image(systemName: i).font(.system(size: 10, weight: .semibold)); Text(t) }.font(.system(size: 11.5)).foregroundStyle(Theme.dim).monospacedDigit().lineLimit(1) }
    private func row(_ n: String, _ v: Double, _ t: String) -> some View { HStack(spacing: 10) { Text(n).foregroundStyle(Theme.dim).frame(width: 54, alignment: .leading); Meter(value: v, tint: Theme.accent); Text(t).monospacedDigit().frame(width: 38, alignment: .trailing) }.font(.system(size: 12)) }
}

struct PowerTab: View {
    @ObservedObject var p = Power.shared
    @ObservedObject var bat = Battery.shared
    @ObservedObject var stay = Awake.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            EarModeRow()
            if !bat.devices.isEmpty { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 16) { ForEach(bat.devices) { GadgetTag(g: $0, name: true) } } }.font(.system(size: 11.5, weight: .medium)).frame(height: 18) }
            HStack(spacing: 8) { ForEach(Power.Profile.allCases) { x in
                let on = p.installed && p.profile == x
                Button { p.apply(x) } label: { VStack(spacing: 7) { Image(systemName: x.symbol).font(.system(size: 18)).foregroundStyle(on ? Theme.paper : Theme.accent).frame(height: 22); Text(x.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8) }.foregroundStyle(on ? Theme.paper : Theme.ink).frame(maxWidth: .infinity).frame(height: 76).tile(on, corner: Island.inner) }
                    .buttonStyle(.plain).disabled(!p.installed || p.busy).help(x.blurb).accessibilityAddTraits(on ? .isSelected : [])
            } }
            Group {
                if !p.installed { HStack { Text("Choosing how hard your Mac works needs a one-time setup.").foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 6); Button("Set up") { p.install() }.buttonStyle(Pill()).fixedSize() } }
                else { Text(p.message ?? p.profile?.blurb ?? "").foregroundStyle(p.message == nil ? Theme.dim : Theme.ember).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
            }.font(.system(size: 11.5)).frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 8) { Image(systemName: "cup.and.saucer").foregroundStyle(p.awake ? Theme.accent : Theme.dim); Text("Keep awake").font(.system(size: 12.5)); AwakeMenu(); Spacer(); if p.busy { ProgressView().controlSize(.small) }; Toggle("Keep awake", isOn: Binding(get: { p.awake }, set: { p.setAwake($0) })).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(Theme.accent) }.frame(height: 22)
        }.onAppear { EarModes.shared.refresh() }
    }
}

/// How long the Mac stays awake, and how much of it is left.
struct AwakeMenu: View {
    @ObservedObject var a = Awake.shared
    @ObservedObject var p = Power.shared
    var body: some View {
        Menu { ForEach([30, 60, 120, 300], id: \.self) { m in Button(m < 60 ? "\(m) minutes" : m == 60 ? "1 hour" : "\(m / 60) hours") { a.start(minutes: m) } }; Divider(); Button("Until I turn it off") { a.start(minutes: 0) } } label: {
            TimelineView(.periodic(from: .now, by: 20)) { _ in Text(a.until.map { Awake.left($0) + " left" } ?? (p.awake ? "No limit" : "For a while…")).font(.system(size: 11.5)).foregroundStyle(a.until == nil ? Theme.dim : Theme.accent).monospacedDigit() }
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("How long to keep awake")
    }
}

struct ToolsTab: View {
    let close: () -> Void
    @ObservedObject var s = Switches.shared
    @ObservedObject var p = Power.shared
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                quick("Dark mode", "moon.fill", s.dark) { s.setDark(!s.dark) }; quick("Mute mic", "mic.slash.fill", s.micMuted) { s.toggleMic() }
                quick("Awake", "cup.and.saucer.fill", p.awake) { p.setAwake(!p.awake) }; quick("Capture", "camera.viewfinder", false) { close(); s.screenshot() }
            }
            HStack(spacing: 8) {
                quick("Display off", "display", false) { s.displayOff() }; quick("Lock", "lock.fill", false) { close(); onset_lock_screen() }
                quick("Desktop", "menubar.dock.rectangle", false) { ToolList.all.first { $0.id == "desktop" }?.run() }.help("Show or hide the icons on the desktop"); quick("Launcher", "square.grid.3x3.fill", false) { close(); Launcher.shared.show() }
            }
            HStack(spacing: 8) { go("Clean", "sparkles", .cleaner); go("Uninstall", "xmark.bin", .uninstaller); go("Settings", "slider.horizontal.3", .settings) }
        }.onAppear { s.refresh() }
    }
    private func quick(_ t: String, _ i: String, _ on: Bool, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { VStack(spacing: 5) { Image(systemName: i).font(.system(size: 17)).frame(height: 21); Text(t).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.8) }.foregroundStyle(on ? Theme.paper : Theme.ink).frame(maxWidth: .infinity).frame(height: 66).tile(on, corner: Island.inner) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func go(_ t: String, _ i: String, _ g: Page) -> some View {
        Button { close(); MainWindow.shared.show(g) } label: { HStack(spacing: 6) { Image(systemName: i).foregroundStyle(Theme.accent); Text(t).lineLimit(1).minimumScaleFactor(0.8) }.font(.system(size: 12, weight: .medium)).frame(maxWidth: .infinity).frame(height: 38).tile(corner: 19) }.buttonStyle(.plain)
    }
}

/// Each app's own volume.
struct MixerTab: View {
    @ObservedObject var m = Mixer.shared
    @ObservedObject var cast = AppCast.shared
    var body: some View {
        if m.quiet, cast.app == nil { Hollow(symbol: "slider.vertical.3", t: "Nothing is playing", d: Mixer.supported ? "Apps show up here when they make a sound, each with its own volume." : "Volumes for each app need macOS 14.2 or later.") }
        else { VStack(spacing: 10) { PageHead("App volumes"); EarModeRow(); ScrollView(showsIndicators: false) { VStack(spacing: 9) { MixerList(tight: true); MicRow(tight: true) } } }.onAppear { EarModes.shared.refresh() } }
    }
}

struct AgentsView: View {
    @ObservedObject var a = Agents.shared
    var body: some View {
        if a.bots.isEmpty { Hollow(symbol: "brain", t: "Nothing at work", d: "Claude Code, Codex, Gemini, Copilot and OpenCode show up here while they run on this Mac.") }
        else { ScrollView(showsIndicators: false) { VStack(spacing: 7) { ForEach(a.bots) { b in
            HStack(spacing: 10) {
                Image(systemName: b.needs ? "hand.raised.fill" : b.symbol).foregroundStyle(b.needs ? Theme.ember : b.working ? Theme.accent : Theme.dim).frame(width: 20)
                VStack(alignment: .leading, spacing: 1) { Text(b.name).font(.system(size: 12.5, weight: .semibold)); Text(b.needs ? "Waiting for you in \(b.folder.isEmpty ? "a project" : b.folder)" : b.working ? "Working in \(b.folder.isEmpty ? "a project" : b.folder)" : b.total > 0 ? "Idle" : "Open").font(.system(size: 11)).foregroundStyle(Theme.dim) }.lineLimit(1); Spacer(minLength: 4)
                if let l = b.limit { Ring(value: l / 100, tint: l > 85 ? Theme.flare : Theme.accent) { Text("\(Int(l))").font(.system(size: 9.5, weight: .semibold)) }.frame(width: 28, height: 28).help("\(Int(l))% of your plan used").accessibilityLabel("\(Int(l)) percent of your plan used") }
                if b.total > 0 { VStack(alignment: .trailing, spacing: 1) { Text(AgentLine.short(b.total)).font(.system(size: 14, weight: .semibold)); Text("today").font(.system(size: 10)).foregroundStyle(Theme.dim) }.help("\(b.input) in, \(b.output) out, \(b.cached) more read from cache") }
            }.monospacedDigit().padding(.horizontal, 12).frame(height: 46).tile()
        } } } }
    }
}

struct WeatherTab: View {
    @ObservedObject var w = Weather.shared
    var body: some View {
        if let r = w.report, let p = w.place {
            let full = w.detail && !r.days.isEmpty
            VStack(spacing: 10) {
                Button { withAnimation(Theme.spring) { w.detail.toggle() } } label: { HStack(spacing: 12) {
                    Image(systemName: Weather.symbol(r.code, day: r.day)).symbolRenderingMode(.multicolor).font(.system(size: 28)).frame(width: 38)
                    Text(Weather.temp(r.celsius)).font(.system(size: 38, weight: .medium)).monospacedDigit()
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 1) { Text(p.name).font(.system(size: 13, weight: .semibold)); Text(Weather.words(r.code)).font(.system(size: 11.5)).foregroundStyle(Theme.dim); Text("\(Weather.temp(r.low)) to \(Weather.temp(r.high))").font(.system(size: 11.5)).foregroundStyle(Theme.dim).monospacedDigit() }.lineLimit(1)
                }.frame(height: 48).contentShape(Rectangle()) }.buttonStyle(.plain).help(w.detail ? "Show less" : "Show UV, rain, wind and the days ahead").accessibilityHint(w.detail ? "Shows less" : "Shows more")
                if full { facts(r).transition(.opacity) } else { SunPath(report: r).frame(height: 70).transition(.opacity) }
                HStack(spacing: 0) { ForEach(r.hours.prefix(7)) { h in
                    VStack(spacing: 4) {
                        Text(h.at, format: .dateTime.hour()).font(.system(size: 10)).foregroundStyle(Theme.dim).lineLimit(1).fixedSize()
                        Image(systemName: Weather.symbol(h.code, day: h.day)).symbolRenderingMode(.multicolor).font(.system(size: 14)).frame(height: 17)
                        Text(Weather.temp(h.celsius)).font(.system(size: 12, weight: .semibold))
                    }.monospacedDigit().frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                } }
                if full { days(r).transition(.opacity) }
            }
        } else if w.place == nil { Hollow(symbol: "cloud.sun", t: "Where should the forecast be for?", d: "Pick a town, or use where your Mac is.", act: ("Choose a place", { MainWindow.shared.show(.weather) })) }
        else { Hollow(symbol: "cloud.sun", t: w.problem == nil ? "Getting the forecast…" : "No forecast yet", d: w.problem ?? "This takes a moment.") }
    }
    private func facts(_ r: Weather.Report) -> some View {
        HStack(spacing: 7) {
            if let v = r.feels { fact("Feels", Weather.temp(v)) }; if let v = r.uv { fact("UV", "\(Int(v.rounded()))", Weather.sun(v), v >= 6 ? Theme.ember : Theme.ink) }
            if let v = r.rain { fact("Rain", "\(v)%") }; if let v = r.wind { fact("Wind", Weather.speed(v)) }
        }.frame(height: 42)
    }
    private func fact(_ n: String, _ v: String, _ more: String? = nil, _ c: Color = Theme.ink) -> some View { VStack(spacing: 1) { Text(v).font(.system(size: 14, weight: .semibold)).foregroundStyle(c); Text(more ?? n).font(.system(size: 10.5)).foregroundStyle(Theme.dim) }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, maxHeight: .infinity).tile(corner: 12).accessibilityElement(children: .ignore).accessibilityLabel("\(n) \(v) \(more ?? "")") }
    private func days(_ r: Weather.Report) -> some View {
        HStack(spacing: 0) { ForEach(r.days.dropFirst().prefix(5)) { d in HStack(spacing: 4) { Image(systemName: Weather.symbol(d.code, day: true)).symbolRenderingMode(.multicolor).font(.system(size: 12)); VStack(alignment: .leading, spacing: 0) { Text(d.at, format: .dateTime.weekday(.abbreviated)).font(.system(size: 10)).foregroundStyle(Theme.dim); Text(Weather.temp(d.high)).font(.system(size: 11.5, weight: .semibold)) } }.monospacedDigit().frame(maxWidth: .infinity).accessibilityElement(children: .combine) } }.frame(height: 30)
    }
}

struct PhoneTab: View {
    @ObservedObject var p = PhoneLink.shared
    var body: some View {
        Group {
            if let c = p.code { VStack(spacing: 12) {
                HStack(alignment: .top, spacing: 16) {
                    Image(nsImage: c).interpolation(.none).resizable().frame(width: 104, height: 104).padding(7).background(.white, in: RoundedRectangle(cornerRadius: Island.inner, style: .continuous)).accessibilityLabel("Code to scan with your phone")
                    VStack(alignment: .leading, spacing: 5) {
                        Text(p.visited ? "Your phone is connected" : "Point your phone's camera here").font(.system(size: 14, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                        if let x = p.coming { Text(x.name).font(.system(size: 12)).foregroundStyle(Theme.dim).lineLimit(1).truncationMode(.middle); Meter(value: x.share, tint: Theme.ember) }
                        else { Text(p.visited ? "Pick photos, files or a link on the page it opened." : "It opens a page for sending things here. The key is in the code, so nobody else on your Wi-Fi can read them.").font(.system(size: 12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
                        Spacer(minLength: 0); Word("Stop") { p.close() }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 118)
                if p.offers.isEmpty { DropArea(symbol: "arrow.up.forward.app", t: "Drop files here to send them to your phone") }
                else { ScrollView(showsIndicators: false) { VStack(spacing: 6) { ForEach(p.offers) { o in
                    HStack(spacing: 8) { Image(nsImage: NSWorkspace.shared.icon(forFile: o.url.path)).resizable().frame(width: 20, height: 20); Text(o.name).lineLimit(1).truncationMode(.middle); Spacer(minLength: 4); Button { p.withdraw(o) } label: { Image(systemName: "xmark").font(.system(size: 9.5, weight: .bold)).frame(width: 22, height: 22).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(Theme.dim).accessibilityLabel("Stop sharing \(o.name)") }.font(.system(size: 12))
                } } } }
            } } else { Hollow(symbol: "iphone", t: p.problem ?? "Send from your phone", d: "Photos, files and links, straight over your own Wi-Fi.", act: (p.problem == nil ? "Show the code" : "Try again", { p.open() })) }
        }.onAppear { p.open() }
    }
}
