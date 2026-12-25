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
    /// The song on the Lock Screen: the time, the cover, the player and the words. Nothing else goes there.
    var on = true, face = ClockFace.wide, words = true
    /// The cover itself behind everything, and its subject in front of the clock.
    var fill = false, depth = true
    /// What the player is made of, and whether the cover is large above it.
    var glass = CardGlass.clear, big = true
    /// The words between the cover and the player, not beside them.
    var under = false
}
/// Clear glass with wide edges that bend what is behind them, the same with a light blur, or a deep blur with a thin rim.
enum CardGlass: String, Codable, CaseIterable, Identifiable {
    case clear, soft, frosted
    var id: String { rawValue }
    var title: String { ["clear": "Clear", "soft": "Soft", "frosted": "Frosted"][rawValue]! }
    /// A kind this version doesn't know becomes clear, and the other settings stay.
    init(from d: Decoder) throws { self = CardGlass(rawValue: try d.singleValueContainer().decode(String.self)) ?? .clear }
}
struct MediaButton: View {
    let s: String, z: CGFloat, t: String; var tint = Theme.ink; let a: () -> Void
    var body: some View { Button(action: a) { Image(systemName: s).font(.system(size: z)).foregroundStyle(tint).frame(width: 30, height: 28).contentShape(Rectangle()).morphs() }.buttonStyle(.plain).help(t).accessibilityLabel(t) }
}
