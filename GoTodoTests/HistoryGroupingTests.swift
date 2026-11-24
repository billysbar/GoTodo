import Foundation
import Testing

struct HistoryGroupingTests {
    let calendar = Calendar.current

    private func date(daysAgo: Int, hour: Int, from now: Date) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: now)!
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
    }

    private func item(_ title: String, at date: Date) -> TodoItem {
        TodoItem(title: title, createdAt: date)
    }

    @Test func groupsConsecutiveSameDayItemsInOrder() {
        let now = Date()
        let items = [
            item("a", at: date(daysAgo: 0, hour: 15, from: now)),
            item("b", at: date(daysAgo: 0, hour: 9, from: now)),
            item("c", at: date(daysAgo: 1, hour: 20, from: now)),
            item("d", at: date(daysAgo: 3, hour: 8, from: now)),
            item("e", at: date(daysAgo: 3, hour: 7, from: now)),
        ]
        let groups = HistoryGrouping.byDay(items, calendar: calendar)
        #expect(groups.map { $0.items.map(\.title) } == [["a", "b"], ["c"], ["d", "e"]])
        #expect(groups.map(\.day) == [0, 1, 3].map { calendar.startOfDay(for: date(daysAgo: $0, hour: 12, from: now)) })
    }

    @Test func groupsByLatestEventNotCreation() {
        let now = Date()
        var task = item("x", at: date(daysAgo: 5, hour: 10, from: now))
        task.completedAt = date(daysAgo: 0, hour: 11, from: now)
        let groups = HistoryGrouping.byDay([task], calendar: calendar)
        #expect(groups.first?.day == calendar.startOfDay(for: now))
    }

    @Test func emptyInputGivesNoGroups() {
        #expect(HistoryGrouping.byDay([], calendar: calendar).isEmpty)
    }

    @Test func dayLabels() {
        let now = date(daysAgo: 0, hour: 12, from: Date())
        #expect(HistoryGrouping.dayLabel(calendar.startOfDay(for: now), now: now, calendar: calendar) == "Today")
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        #expect(HistoryGrouping.dayLabel(yesterday, now: now, calendar: calendar) == "Yesterday")

        let earlierThisYear = calendar.date(byAdding: .day, value: -3, to: now)!
        let label = HistoryGrouping.dayLabel(earlierThisYear, now: now, calendar: calendar)
        #expect(label != "Today" && label != "Yesterday" && !label.isEmpty)

        // Other years include the year; this year doesn't.
        let lastYear = calendar.date(byAdding: .year, value: -1, to: now)!
        let year = String(calendar.component(.year, from: lastYear))
        #expect(HistoryGrouping.dayLabel(lastYear, now: now, calendar: calendar).contains(year))
        if calendar.isDate(earlierThisYear, equalTo: now, toGranularity: .year) {
            #expect(!label.contains(String(calendar.component(.year, from: now))))
        }
    }
}
