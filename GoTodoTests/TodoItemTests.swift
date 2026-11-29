import Foundation
import Testing

struct TodoItemTests {
    private let added = Date(timeIntervalSince1970: 1_000_000)

    @Test func summaryOfActiveItemIsTitleAndAddedDate() {
        let lines = TodoItem(title: "Coats", createdAt: added).lifecycleSummary
            .components(separatedBy: "\n")
        #expect(lines.count == 2)
        #expect(lines.first == "Coats")
        #expect(lines.last?.hasPrefix("Added ") == true)
    }

    @Test func summaryListsDoneThenDeleted() {
        let item = TodoItem(
            title: "Coats", isCompleted: true, createdAt: added,
            completedAt: added.addingTimeInterval(60),
            deletedAt: added.addingTimeInterval(120))
        let prefixes = item.lifecycleSummary.components(separatedBy: "\n")
            .map { $0.prefix { $0 != " " } }
        #expect(prefixes == ["Coats", "Added", "Done", "Deleted"])
    }
}
