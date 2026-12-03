import Foundation
import Testing

struct TodoPersistenceTests {
    let directory: URL
    let persistence: TodoPersistence

    init() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "GoTodoTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        // Deliberately not created: save() must create it.
        persistence = TodoPersistence(fileURL: directory.appending(path: "todos.json"))
    }

    @Test func missingFileLoadsAsMissing() {
        #expect(persistence.load() == .missing)
    }

    @Test func roundTrip() throws {
        let items = [
            TodoItem(title: "one"),
            TodoItem(
                title: "two", note: "a\nb", isCompleted: true,
                createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                completedAt: Date(timeIntervalSince1970: 1_700_000_500),
                deletedAt: Date(timeIntervalSince1970: 1_700_000_900)
            ),
        ]
        try persistence.save(items)
        guard case .loaded(let loaded) = persistence.load() else {
            Issue.record("expected .loaded")
            return
        }
        #expect(loaded.map(\.id) == items.map(\.id))
        #expect(loaded.map(\.title) == ["one", "two"])
        #expect(loaded.map(\.isCompleted) == [false, true])
        #expect(loaded[1].createdAt == items[1].createdAt)
        #expect(loaded[1].completedAt == items[1].completedAt)
        #expect(loaded[1].deletedAt == items[1].deletedAt)
        #expect(loaded[0].deletedAt == nil)
        #expect(loaded.map(\.note) == ["", "a\nb"])
    }

    @Test func quarantineKeepsSourceFileNameAndSurvivesSameSecondCollision() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let debug = TodoPersistence(fileURL: directory.appending(path: "todos-debug.json"))
        let now = Date(timeIntervalSince1970: 42)

        try Data("{ one".utf8).write(to: debug.fileURL)
        let first = debug.load(now: now)
        #expect(first == .quarantined(directory.appending(path: "todos-debug.corrupt-42.json")))

        try Data("{ two".utf8).write(to: debug.fileURL)
        guard case .quarantined(let second) = debug.load(now: now) else {
            Issue.record("a same-second collision must still quarantine, not become unreadable")
            return
        }
        #expect(second.lastPathComponent != "todos-debug.corrupt-42.json")
        #expect(second.lastPathComponent.hasPrefix("todos-debug.corrupt-42-"))
        #expect(try Data(contentsOf: second) == Data("{ two".utf8))
    }

    @Test func corruptFileIsQuarantined() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: persistence.fileURL)

        let result = persistence.load(now: Date(timeIntervalSince1970: 42))
        let expected = directory.appending(path: "todos.corrupt-42.json")
        #expect(result == .quarantined(expected))
        #expect(!FileManager.default.fileExists(atPath: persistence.fileURL.path))
        #expect(try Data(contentsOf: expected) == Data("{ not json".utf8))
    }

    @Test func unreadableFileReportsUnreadable() throws {
        try persistence.save([TodoItem(title: "keep me")])
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: persistence.fileURL.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: persistence.fileURL.path)
        }

        guard case .unreadable = persistence.load() else {
            Issue.record("expected .unreadable")
            return
        }
    }

    @Test func olderFileWithoutOptionalFieldsDecodes() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = UUID()
        try Data(#"[{"id":"\#(id.uuidString)","title":"legacy"}]"#.utf8).write(to: persistence.fileURL)

        guard case .loaded(let loaded) = persistence.load() else {
            Issue.record("expected .loaded")
            return
        }
        #expect(loaded.count == 1)
        #expect(loaded[0].id == id)
        #expect(loaded[0].title == "legacy")
        #expect(loaded[0].isCompleted == false)
        #expect(loaded[0].note.isEmpty)
        #expect(loaded[0].completedAt == nil)
        #expect(loaded[0].deletedAt == nil)
    }
}
