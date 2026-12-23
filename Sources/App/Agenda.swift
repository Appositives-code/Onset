import AppKit
import EventKit
import SwiftUI

/// Finds the link that joins a video meeting.
enum Meeting {
    private static let hosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "whereby.com", "facetime.apple.com", "meet.jit.si", "chime.aws", "gotomeeting.com", "discord.gg"]
    static func link(_ texts: [String?]) -> URL? {
        guard let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for t in texts.compactMap({ $0 }) { for m in d.matches(in: t, range: NSRange(t.startIndex..., in: t)) {
            if let u = m.url, u.scheme == "https", let h = u.host?.lowercased(), hosts.contains(where: { h == $0 || h.hasSuffix("." + $0) }) { return u } } }
        return nil
    }
}
enum Month {
    /// Six weeks of days covering the month, starting on the first day of the week in this region.
    static func days(_ d: Date, _ c: Calendar = .current) -> [Date] {
        let first = c.date(from: c.dateComponents([.year, .month], from: d))!, back = (c.component(.weekday, from: first) - c.firstWeekday + 7) % 7
        return (0..<42).compactMap { c.date(byAdding: .day, value: $0 - back, to: first) }
    }
    /// Every day an event touches between two dates. One that ends at midnight does not touch the next day.
    static func covered(_ start: Date, _ end: Date, _ from: Date, _ to: Date, _ c: Calendar = .current) -> Set<Date> {
        var out = Set<Date>(), d = c.startOfDay(for: max(start, from)); let stop = min(end, to)
        repeat { if d >= from, d < to { out.insert(d) }; guard let n = c.date(byAdding: .day, value: 1, to: d) else { break }; d = n } while d < stop
        return out
    }
    static func initials(_ c: Calendar = .current) -> [String] { let s = c.veryShortStandaloneWeekdaySymbols; return (0..<7).map { s[($0 + c.firstWeekday - 1) % 7] } }
}
struct CalendarTab: View {
    @ObservedObject var cal = CalendarStore.shared
    @State private var month = Date()
    @State private var day = Calendar.current.startOfDay(for: Date())
    private let c = Calendar.current
    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(spacing: 3) {
                HStack(spacing: 4) {
                    Text(month, format: .dateTime.month(.wide).year()).font(.system(size: 12, weight: .semibold)); Spacer()
                    arrow("chevron.left", "Previous month", -1); Button { month = Date(); day = c.startOfDay(for: Date()) } label: { Circle().fill(Theme.accent).frame(width: 6, height: 6).frame(width: 18, height: 16).contentShape(Rectangle()) }.buttonStyle(.plain).help("Today").accessibilityLabel("Today"); arrow("chevron.right", "Next month", 1)
                }.frame(height: 15)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                    ForEach(Array(Month.initials(c).enumerated()), id: \.offset) { _, s in Text(s).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.dim).frame(height: 12) }
                    ForEach(Month.days(month, c), id: \.self) { d in
                        let on = c.isDate(d, inSameDayAs: day), today = c.isDateInToday(d), here = c.isDate(d, equalTo: month, toGranularity: .month)
                        Button { day = c.startOfDay(for: d) } label: {
                            Text("\(c.component(.day, from: d))").font(.system(size: 10, weight: today ? .bold : .regular)).monospacedDigit().foregroundStyle(on ? .black : today ? Theme.accent : here ? .white : Theme.dim.opacity(0.55)).frame(width: 24, height: 15.5).background(on ? Theme.accent : .clear, in: Capsule())
                                .overlay(alignment: .bottom) { if !on, cal.busy.contains(c.startOfDay(for: d)) { Circle().fill(Theme.accent).frame(width: 2.5, height: 2.5).offset(y: 0.5) } }.contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel(d.formatted(date: .complete, time: .omitted))
                    }
                }
            }.frame(width: 210)
            VStack(alignment: .leading, spacing: 6) {
                Text(c.isDateInToday(day) ? "Today" : c.isDateInTomorrow(day) ? "Tomorrow" : day.formatted(.dateTime.weekday(.wide).day().month())).font(.system(size: 12, weight: .semibold))
                if !cal.authorized { Text("Allow Calendar access to see your events here.").font(.system(size: 11.5)).foregroundStyle(Theme.dim); Button("Connect Calendar") { cal.ask() }.buttonStyle(Pill()) }
                else if cal.agenda.isEmpty { Text("Nothing planned.").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }
                else { ScrollView(showsIndicators: false) { VStack(spacing: 5) { ForEach(cal.agenda) { EventRow(i: $0) } } } }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.onAppear { cal.load(day: day, month: month) }.onChange(of: day) { _, d in cal.load(day: d, month: month) }.onChange(of: month) { _, m in cal.load(day: day, month: m) }.onChange(of: cal.items) { _, _ in cal.load(day: day, month: month) }
    }
    private func arrow(_ s: String, _ t: String, _ n: Int) -> some View { Button { month = c.date(byAdding: .month, value: n, to: month) ?? month } label: { Image(systemName: s).font(.system(size: 9, weight: .bold)).frame(width: 18, height: 16).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(Theme.dim).help(t).accessibilityLabel(t) }
}
struct EventRow: View {
    let i: CalendarStore.Item
    var body: some View {
        HStack(spacing: 8) {
            Capsule().fill(i.color).frame(width: 3, height: 26)
            VStack(alignment: .leading, spacing: 0) { Text(i.title).font(.system(size: 12, weight: .medium)); Text(i.allDay ? "All day" : i.start.formatted(date: .omitted, time: .shortened) + " to " + i.end.formatted(date: .omitted, time: .shortened) + (i.place.isEmpty ? "" : ", " + i.place)).font(.system(size: 10.5)).foregroundStyle(Theme.dim) }.lineLimit(1)
            Spacer(minLength: 4); if let u = i.link { Button("Join") { NSWorkspace.shared.open(u) }.buttonStyle(Pill()) }
        }.opacity(i.end < Date() ? 0.5 : 1)
    }
}

// MARK: Lock Screen

struct LockPrefs: Codable, Equatable { var on = true, media = true, battery = true, calendar = false, clock = false, skin = Skin(.frosted, RGB(hex: 0x05070b), RGB(hex: 0x16407f), tint: 0.25), height = 0.2 }

/// Cards shown on the Lock Screen. Event names stay hidden unless chosen in Settings.
final class LockCards {
    static let shared = LockCards()
    private var panel: NSPanel?
    var window: NSWindow? { panel }
    func show() {
        hide(); let l = Prefs.shared.lock; guard Prefs.shared.lockScreen, l.on, l.media || l.battery || l.calendar || l.clock, let s = NSScreen.main else { return }
        let z = NSSize(width: 380, height: 260), f = s.frame, w = NotchPanel(contentRect: NSRect(x: f.midX - z.width / 2, y: f.minY + f.height * CGFloat(min(0.6, max(0.05, l.height))), width: z.width, height: z.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]; w.contentView = NotchHost(rootView: LockView()); w.orderFrontRegardless()
        guard onset_raise_above_lock(Int32(w.windowNumber)) || NotchController.showEverywhere else { w.close(); return }
        panel = w
    }
    func hide() { panel?.orderOut(nil); panel?.close(); panel = nil }
}
struct LockView: View {
    @ObservedObject var m = Media.shared
    @ObservedObject var b = Battery.shared
    @ObservedObject var cal = CalendarStore.shared
    @ObservedObject var p = Prefs.shared
    var body: some View {
        VStack(spacing: 10) {
            Spacer(minLength: 0)
            if p.lock.media, let t = m.track { card { VStack(spacing: 10) {
                HStack(spacing: 12) { Artwork(size: 54); VStack(alignment: .leading, spacing: 2) { Text(t.title).font(.system(size: 14, weight: .semibold)); Text(t.artist.isEmpty ? t.album : t.artist).font(.system(size: 12)).foregroundStyle(Theme.dim) }.lineLimit(1); Spacer(minLength: 0); if m.playing { Wave(on: true, tint: m.tint) } }
                Scrubber()
                HStack(spacing: 30) { MediaButton(s: "backward.fill", z: 16, t: "Previous track") { m.send(.previous) }; MediaButton(s: m.playing ? "pause.fill" : "play.fill", z: 23, t: m.playing ? "Pause" : "Play") { m.send(.toggle) }; MediaButton(s: "forward.fill", z: 16, t: "Next track") { m.send(.next) } }
            } } }
            HStack(spacing: 10) {
                if p.lock.clock { card { TimelineView(.everyMinute) { t in Text(t.date, format: .dateTime.hour().minute()).font(.system(size: 17, weight: .semibold)).monospacedDigit() } } }
                if p.lock.battery, b.present { card { HStack { Image(systemName: b.symbol).foregroundStyle(b.tint); Text("\(b.percent)%").font(.system(size: 14, weight: .semibold)).monospacedDigit(); if !p.lock.calendar { Text(b.status).font(.system(size: 12)).foregroundStyle(Theme.dim) } }.lineLimit(1) } }
                if p.lock.calendar, let i = cal.items.first { card { VStack(alignment: .leading, spacing: 0) { Text(i.title).font(.system(size: 12.5, weight: .semibold)); Text(i.start.formatted(date: .omitted, time: .shortened)).font(.system(size: 11)).foregroundStyle(Theme.dim) }.lineLimit(1) } }
            }
        }.frame(width: 360).frame(maxHeight: .infinity).padding(.horizontal, 10).foregroundStyle(.white).environment(\.colorScheme, .dark)
    }
    private func card<C: View>(@ViewBuilder _ c: () -> C) -> some View { let s = RoundedRectangle(cornerRadius: 20, style: .continuous); return c().padding(14).frame(maxWidth: .infinity).background { SkinFill(skin: p.lock.skin, corner: 20).clipShape(s) }.overlay(s.strokeBorder(.white.opacity(0.14), lineWidth: 1)) }
}
struct MediaButton: View {
    let s: String, z: CGFloat, t: String; var tint: Color = .white; let a: () -> Void
    var body: some View { Button(action: a) { Image(systemName: s).font(.system(size: z)).foregroundStyle(tint).frame(width: 30, height: 28).contentShape(Rectangle()).morphs() }.buttonStyle(.plain).help(t).accessibilityLabel(t) }
}
