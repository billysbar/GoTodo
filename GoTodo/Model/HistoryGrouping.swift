import Foundation

/// A day's worth of History rows.
struct DayGroup: Equatable, Sendable {
    let day: Date
    var items: [TodoItem]
}

/// Day grouping and labels for the History tab. Lives in the model (pure
/// Foundation) so it can be unit-tested.
enum HistoryGrouping {
    /// Groups items (already sorted newest-first) by the calendar day of
    /// their latest event, preserving order. Linear time.
    static func byDay(_ items: [TodoItem], calendar: Calendar = .current) -> [DayGroup] {
        var groups: [DayGroup] = []
        for item in items {
            let day = calendar.startOfDay(for: item.lastEventAt)
            if let last = groups.indices.last, groups[last].day == day {
                groups[last].items.append(item)
            } else {
                groups.append(DayGroup(day: day, items: [item]))
            }
        }
        return groups
    }

    /// "Today", "Yesterday", "Mon 23 Nov", or "23 Nov 2025" for other years.
    static func dayLabel(_ day: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(day, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        var style = Date.FormatStyle.dateTime
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return calendar.isDate(day, equalTo: now, toGranularity: .year)
            ? day.formatted(style.weekday(.abbreviated).day().month(.abbreviated))
            : day.formatted(style.day().month(.abbreviated).year())
    }
}
