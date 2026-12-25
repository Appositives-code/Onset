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
struct EventRow: View {
    let i: CalendarStore.Item
    /// Say which day it is on, for lists that run into tomorrow.
    var day = false
    var body: some View {
        HStack(spacing: 8) {
            Capsule().fill(i.color).frame(width: 3, height: 26)
            VStack(alignment: .leading, spacing: 0) { Text(i.title).font(.system(size: 12, weight: .medium)); Text(day ? (Calendar.current.isDateInToday(i.start) ? "" : "Tomorrow ") + i.start.formatted(date: .omitted, time: .shortened) : i.allDay ? "All day" : i.start.formatted(date: .omitted, time: .shortened) + " to " + i.end.formatted(date: .omitted, time: .shortened) + (i.place.isEmpty ? "" : ", " + i.place)).font(.system(size: 10.5)).foregroundStyle(Theme.dim) }.lineLimit(1)
            Spacer(minLength: 4); if let u = i.link { Button("Join") { NSWorkspace.shared.open(u) }.buttonStyle(Pill()) }
        }.opacity(i.end < Date() ? 0.5 : 1)
    }
}

// MARK: Lock Screen

struct LockPrefs: Codable, Equatable {
    var on = true, media = true, battery = true, calendar = false, clock = false, skin = Skin(.frosted, RGB(hex: 0x05070b), RGB(hex: 0x16407f), tint: 0.25), height = 0.2
    /// The full scene with a big clock and the cover, shown while music plays.
    var scene = true, face = ClockFace.wide, words = true, weather = true
    /// The cover itself behind everything, and its subject in front of the clock.
    var full = false, depth = true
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
                if p.lock.battery, let g = b.devices.first { card { HStack { Image(systemName: g.symbol); Text("\(g.percent)%").font(.system(size: 14, weight: .semibold)).monospacedDigit() }.lineLimit(1) } }
                if p.lock.calendar, let i = cal.items.first { card { VStack(alignment: .leading, spacing: 0) { Text(i.title).font(.system(size: 12.5, weight: .semibold)); Text(i.start.formatted(date: .omitted, time: .shortened)).font(.system(size: 11)).foregroundStyle(Theme.dim) }.lineLimit(1) } }
            }
        }.frame(width: 360).frame(maxHeight: .infinity).padding(.horizontal, 10).foregroundStyle(.white).environment(\.colorScheme, .dark)
    }
    private func card<C: View>(@ViewBuilder _ c: () -> C) -> some View { let s = RoundedRectangle(cornerRadius: 20, style: .continuous); return c().padding(14).frame(maxWidth: .infinity).background { SkinFill(skin: p.lock.skin, corner: 20).clipShape(s) }.overlay(s.strokeBorder(.white.opacity(0.14), lineWidth: 1)) }
}
struct MediaButton: View {
    let s: String, z: CGFloat, t: String; var tint = Theme.ink; let a: () -> Void
    var body: some View { Button(action: a) { Image(systemName: s).font(.system(size: z)).foregroundStyle(tint).frame(width: 30, height: 28).contentShape(Rectangle()).morphs() }.buttonStyle(.plain).help(t).accessibilityLabel(t) }
}
