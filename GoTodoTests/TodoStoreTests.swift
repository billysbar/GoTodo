import Foundation
import Observation
import Testing

@MainActor
struct TodoStoreTests {
    let fileURL: URL

    init() {
        fileURL = FileManager.default.temporaryDirectory
            .appending(path: "GoTodoTests-\(UUID().uuidString)", directoryHint: .isDirectory)
            .appending(path: "todos.json")
    }

    private func makeStore(now: @escaping () -> Date = Date.init) -> TodoStore {
        TodoStore(persistence: TodoPersistence(fileURL: fileURL), now: now)
    }

    /// Todo-list titles as saved on disk, read back through a fresh store.
    private func reloadedActive() -> [String] {
        makeStore().activeItems.map(\.title)
    }

    /// Every title saved on disk, deleted ones included.
    private func reloadedAll() -> [String] {
        makeStore().items.map(\.title)
    }

    private func id(_ store: TodoStore, _ title: String) -> UUID {
        store.items.first { $0.title == title }!.id
    }

    /// A store whose last action was deleting "x", used to prove that no-ops
    /// leave the undo offer alone while real changes discard it. Uses its own
    /// file, so callers can build several in one test.
    private func storeWithPendingUndo(_ titles: [String]) -> TodoStore {
        let ownFile = FileManager.default.temporaryDirectory
            .appending(path: "GoTodoTests-\(UUID().uuidString)/todos.json")
        let store = TodoStore(persistence: TodoPersistence(fileURL: ownFile))
        (titles + ["x"]).forEach { store.add($0) }
        store.delete(id(store, "x"))
        #expect(store.pendingUndo != nil)
        return store
    }

    // MARK: add

    @Test func addTrimsAndPersists() {
        let store = makeStore()
        #expect(store.add("  buy milk \n"))
        #expect(store.activeItems.map(\.title) == ["buy milk"])
        #expect(reloadedActive() == ["buy milk"])
    }

    @Test func addCollapsesNewlines() {
        let store = makeStore()
        store.add("line one\nline two")
        #expect(store.items.map(\.title) == ["line one line two"])
    }

    @Test func addRejectsEmpty() {
        let store = makeStore()
        #expect(!store.add("   \n "))
        #expect(store.items.isEmpty)
    }

    // MARK: toggle / restore / rename / note / move

    @Test func toggleStampsAndClearsCompletedAt() {
        var clock = Date(timeIntervalSince1970: 1_000)
        let store = makeStore(now: { clock })
        store.add("a")
        let a = id(store, "a")
        clock = Date(timeIntervalSince1970: 2_000)
        store.toggle(a)
        #expect(store.completedItems.first?.completedAt == Date(timeIntervalSince1970: 2_000))
        store.toggle(a)
        #expect(store.activeItems.first?.completedAt == nil)
        #expect(makeStore().items[0].completedAt == nil)
    }

    @Test func toggleIgnoresDeletedTasks() {
        let store = makeStore()
        store.add("a")
        store.delete(id(store, "a"))
        store.toggle(id(store, "a"))
        #expect(!store.items[0].isCompleted)
        #expect(store.items[0].isDeleted)
    }

    @Test func restoreToTodoFromDoneAndFromDeleted() {
        let store = makeStore()
        ["a", "b"].forEach { store.add($0) }
        store.toggle(id(store, "a"))
        store.toggle(id(store, "b"))
        store.delete(id(store, "b"))  // b: done, then deleted

        store.restoreToTodo(id(store, "a"))
        store.restoreToTodo(id(store, "b"))
        #expect(store.activeItems.map(\.title) == ["a", "b"])
        #expect(store.items.allSatisfy { $0.completedAt == nil && $0.deletedAt == nil })
        #expect(reloadedActive() == ["a", "b"])
    }

    @Test func renameUpdatesTitle() {
        let store = makeStore()
        store.add("a")
        #expect(store.rename(id(store, "a"), to: " b "))
        #expect(store.items[0].title == "b")
        #expect(reloadedActive() == ["b"])
    }

    @Test func renameRejectsEmpty() {
        let store = makeStore()
        store.add("a")
        #expect(!store.rename(id(store, "a"), to: "  "))
        #expect(store.items[0].title == "a")
    }

    @Test func setNoteTrimsKeepsNewlinesAndPersists() {
        let store = makeStore()
        store.add("a")
        store.setNote(id(store, "a"), to: "  line one\nline two \n\n")
        #expect(store.items[0].note == "line one\nline two")
        #expect(makeStore().items[0].note == "line one\nline two")
    }

    @Test func setNoteBlankClears() {
        let store = makeStore()
        store.add("a")
        store.setNote(id(store, "a"), to: "remember")
        store.setNote(id(store, "a"), to: "   ")
        #expect(store.items[0].note.isEmpty)
    }

    @Test func moveReorders() {
        let store = makeStore()
        ["a", "b", "c"].forEach { store.add($0) }
        store.moveActive(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        #expect(store.activeItems.map(\.title) == ["b", "c", "a"])
        #expect(reloadedActive() == ["b", "c", "a"])
    }

    @Test func moveActiveSkipsDoneAndDeletedSlots() {
        let store = makeStore()
        ["a", "b", "c", "d", "e"].forEach { store.add($0) }
        store.toggle(id(store, "b"))  // done
        store.delete(id(store, "d"))  // deleted; active = a, c, e
        store.moveActive(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        #expect(store.activeItems.map(\.title) == ["c", "e", "a"])
        #expect(store.items.map(\.title) == ["c", "b", "e", "d", "a"])  // b, d keep their slots
    }

    @Test func moveActiveIgnoresOutOfRangeOffsets() {
        let store = makeStore()
        store.add("a")
        store.moveActive(fromOffsets: IndexSet(integer: 5), toOffset: 9)
        store.moveActive(fromOffsets: IndexSet(integer: 0), toOffset: 9)
        #expect(store.items.map(\.title) == ["a"])
    }

    @Test func activeCompletedDeletedSplitAndOrder() {
        var clock = Date(timeIntervalSince1970: 1_000)
        let store = makeStore(now: { clock })
        ["a", "b", "c", "d", "e"].forEach { store.add($0) }
        store.toggle(id(store, "a"))  // done at 1000
        clock = Date(timeIntervalSince1970: 3_000)
        store.toggle(id(store, "c"))  // done at 3000
        store.delete(id(store, "e"))  // deleted at 3000
        #expect(store.activeItems.map(\.title) == ["b", "d"])
        #expect(store.completedItems.map(\.title) == ["c", "a"])  // newest first
        #expect(store.deletedItems.map(\.title) == ["e"])
    }

    // MARK: soft delete / clear

    @Test func deleteIsSoftAndOffersUndo() {
        let store = makeStore()
        ["a", "b", "c"].forEach { store.add($0) }
        store.delete(id(store, "b"))
        #expect(store.activeItems.map(\.title) == ["a", "c"])
        #expect(store.deletedItems.map(\.title) == ["b"])
        #expect(store.pendingUndo?.kind == .deleted(title: "b"))
        #expect(reloadedAll() == ["a", "b", "c"])  // still on disk
        #expect(reloadedActive() == ["a", "c"])

        store.undoRemoval()
        #expect(store.activeItems.map(\.title) == ["a", "b", "c"])
        #expect(store.pendingUndo == nil)
        #expect(reloadedActive() == ["a", "b", "c"])
    }

    @Test func deletingAlreadyDeletedIsNoOp() {
        let store = makeStore()
        store.add("a")
        store.delete(id(store, "a"))
        let stamp = store.items[0].deletedAt
        let pending = store.pendingUndo
        store.delete(id(store, "a"))
        #expect(store.items[0].deletedAt == stamp)
        #expect(store.pendingUndo == pending)
    }

    @Test func clearCompletedMovesDoneToDeleted() {
        let store = makeStore()
        ["a", "b", "c"].forEach { store.add($0) }
        store.toggle(id(store, "a"))
        store.toggle(id(store, "c"))
        store.clearCompleted()
        #expect(store.activeItems.map(\.title) == ["b"])
        #expect(store.completedItems.isEmpty)
        #expect(Set(store.deletedItems.map(\.title)) == ["a", "c"])
        #expect(store.pendingUndo?.kind == .clearedCompleted(count: 2))

        store.undoRemoval()
        #expect(store.completedItems.count == 2)
        #expect(store.deletedItems.isEmpty)
    }

    @Test func clearAllKeepsEarlierDeletionTimes() {
        var clock = Date(timeIntervalSince1970: 1_000)
        let store = makeStore(now: { clock })
        ["a", "b", "c"].forEach { store.add($0) }
        store.delete(id(store, "a"))  // deleted at 1000
        clock = Date(timeIntervalSince1970: 2_000)
        store.toggle(id(store, "b"))
        store.clearAll()
        #expect(store.activeItems.isEmpty)
        #expect(store.deletedItems.count == 3)
        #expect(store.pendingUndo?.kind == .clearedAll(count: 2))  // a was already deleted
        #expect(store.items.first { $0.title == "a" }?.deletedAt == Date(timeIntervalSince1970: 1_000))

        store.undoRemoval()
        #expect(store.activeItems.map(\.title) == ["c"])
        #expect(store.completedItems.map(\.title) == ["b"])
        #expect(store.deletedItems.map(\.title) == ["a"])
    }

    // MARK: erase (hard delete)

    @Test func eraseOnlyWorksOnDeletedTasks() {
        let store = makeStore()
        store.add("a")
        store.erase(id(store, "a"))  // not deleted yet: refused
        #expect(store.items.count == 1)
    }

    @Test func eraseRemovesFromDisk() throws {
        let store = makeStore()
        ["keep", "secret-token-123"].forEach { store.add($0) }
        store.setNote(id(store, "keep"), to: "fine")
        store.delete(id(store, "secret-token-123"))
        store.erase(id(store, "secret-token-123"))
        #expect(store.items.map(\.title) == ["keep"])
        #expect(store.pendingUndo?.kind == .erased(title: "secret-token-123"))

        let onDisk = try String(contentsOf: fileURL, encoding: .utf8)
        #expect(!onDisk.contains("secret-token-123"))
        #expect(onDisk.contains("keep"))
    }

    @Test func emptyDeletedErasesOnlyDeleted() throws {
        let store = makeStore()
        ["a", "b", "c"].forEach { store.add($0) }
        store.toggle(id(store, "b"))
        store.delete(id(store, "a"))
        store.delete(id(store, "c"))
        store.emptyDeleted()
        #expect(store.items.map(\.title) == ["b"])
        #expect(store.pendingUndo?.kind == .emptiedDeleted(count: 2))
        #expect(reloadedAll() == ["b"])

        store.undoRemoval()
        #expect(store.deletedItems.count == 2)
        #expect(reloadedAll() == ["a", "b", "c"])
    }

    // MARK: history

    @Test func historyFiltersSearchesAndOrdersNewestFirst() {
        var clock = Date(timeIntervalSince1970: 1_000)
        let store = makeStore(now: { clock })
        store.add("Jira review")                       // created 1000
        clock = Date(timeIntervalSince1970: 2_000)
        store.add("Café booking")                      // created 2000
        store.add("renew token")
        store.setNote(id(store, "renew token"), to: "see JIRA-42")
        clock = Date(timeIntervalSince1970: 3_000)
        store.toggle(id(store, "Jira review"))         // done 3000
        clock = Date(timeIntervalSince1970: 4_000)
        store.delete(id(store, "Café booking"))        // deleted 4000

        #expect(store.history(filter: .all, query: "").map(\.title)
                == ["Café booking", "Jira review", "renew token"])
        #expect(store.history(filter: .done, query: "").map(\.title) == ["Jira review"])
        #expect(store.history(filter: .deleted, query: "").map(\.title) == ["Café booking"])

        // Case-insensitive, matches notes too.
        #expect(store.history(filter: .all, query: "  jira ").map(\.title) == ["Jira review", "renew token"])
        // Diacritic-insensitive.
        #expect(store.history(filter: .all, query: "cafe").map(\.title) == ["Café booking"])
        // Filter and query combine.
        #expect(store.history(filter: .done, query: "token").isEmpty)
    }

    // MARK: undo rules

    @Test func noOpsLeavePendingUndoAlone() {
        let store = storeWithPendingUndo(["a", "b"])
        let pending = store.pendingUndo
        let a = id(store, "a")

        store.rename(a, to: "a")                                          // same title
        store.setNote(a, to: "  ")                                        // already empty
        store.moveActive(fromOffsets: IndexSet(integer: 0), toOffset: 0)  // same spot
        store.clearCompleted()                                            // nothing completed
        store.delete(UUID())                                              // unknown id
        store.restoreToTodo(a)                                            // already on Todo
        store.erase(a)                                                    // not deleted: refused

        #expect(store.pendingUndo == pending)
        #expect(store.activeItems.map(\.title) == ["a", "b"])
    }

    @Test func anyOtherChangeDiscardsPendingUndo() {
        let changes: [(TodoStore) -> Void] = [
            { $0.add("new") },
            { $0.toggle($0.activeItems[0].id) },
            { $0.rename($0.activeItems[0].id, to: "renamed") },
            { $0.setNote($0.activeItems[0].id, to: "note") },
            { $0.moveActive(fromOffsets: IndexSet(integer: 0), toOffset: 2) },
            { $0.restoreToTodo($0.deletedItems[0].id) },
        ]
        for change in changes {
            let store = storeWithPendingUndo(["a", "b"])
            change(store)
            #expect(store.pendingUndo == nil)
        }
    }

    @Test func newerRemovalReplacesOlderUndo() {
        let store = makeStore()
        ["a", "b", "c"].forEach { store.add($0) }
        store.delete(id(store, "a"))
        store.delete(id(store, "b"))
        #expect(store.pendingUndo?.kind == .deleted(title: "b"))
        store.undoRemoval()
        #expect(store.activeItems.map(\.title) == ["b", "c"])  // only the last one is undoable
        store.undoRemoval()                                    // nothing pending: no-op
        #expect(store.activeItems.map(\.title) == ["b", "c"])
    }

    @Test func staleDismissDoesNotHideNewerUndo() {
        let store = makeStore()
        ["a", "b"].forEach { store.add($0) }
        store.delete(id(store, "a"))
        let first = store.pendingUndo!.id
        store.delete(id(store, "b"))
        store.dismissUndo(id: first)     // old offer's timer fires late
        #expect(store.pendingUndo != nil)
        store.dismissUndo(id: store.pendingUndo!.id)
        #expect(store.pendingUndo == nil)
    }

    /// The undo bar is driven by `pendingUndo`; it must be observable.
    @Test func pendingUndoIsObservable() {
        final class Flag: @unchecked Sendable { var fired = false }
        let store = makeStore()
        store.add("a")
        let flag = Flag()
        withObservationTracking { _ = store.pendingUndo } onChange: { flag.fired = true }
        store.delete(id(store, "a"))
        #expect(flag.fired)
    }

    // MARK: notices

    @Test func quarantineNoticeIsDismissible() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: fileURL)
        let store = makeStore()
        guard case .quarantined = store.notice else {
            Issue.record("expected .quarantined, got \(String(describing: store.notice))")
            return
        }
        store.dismissNotice()
        #expect(store.notice == nil)
    }

    @Test func unreadableNoticeCannotBeDismissed() throws {
        try TodoPersistence(fileURL: fileURL).save([TodoItem(title: "precious")])
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: fileURL.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: fileURL.path) }

        let store = makeStore()
        guard case .unreadable = store.notice else {
            Issue.record("expected .unreadable, got \(String(describing: store.notice))")
            return
        }
        store.dismissNotice()
        #expect(store.notice != nil)  // explains why nothing is saved; must stay
    }

    @Test func saveFailureNoticeClearsAfterNextGoodSave() throws {
        let store = makeStore()
        store.add("a")  // creates the directory and file
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path) }

        store.add("b")  // atomic write needs a temp file in the directory: fails
        guard case .saveFailed = store.notice else {
            Issue.record("expected .saveFailed, got \(String(describing: store.notice))")
            return
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        store.add("c")
        #expect(store.notice == nil)
        #expect(reloadedActive() == ["a", "b", "c"])
    }

    @Test func debugBuildsUseSeparateDataFile() {
        #if DEBUG
        #expect(TodoPersistence.defaultFileName == "todos-debug.json")
        #else
        #expect(TodoPersistence.defaultFileName == "todos.json")
        #endif
        #expect(TodoPersistence.defaultFileURL.lastPathComponent == TodoPersistence.defaultFileName)
    }

    // MARK: persistence failure modes

    @Test func corruptFileStartsEmptyWithNoticeAndKeepsSaving() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: fileURL)

        let store = makeStore()
        #expect(store.items.isEmpty)
        #expect(store.notice != nil)
        store.add("fresh")
        #expect(reloadedActive() == ["fresh"])
    }

    @Test func unreadableFileDisablesSaving() throws {
        try TodoPersistence(fileURL: fileURL).save([TodoItem(title: "precious")])
        let originalBytes = try Data(contentsOf: fileURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: fileURL.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: fileURL.path) }

        let store = makeStore()
        #expect(store.items.isEmpty)
        #expect(store.notice != nil)
        store.add("would overwrite")

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: fileURL.path)
        #expect(try Data(contentsOf: fileURL) == originalBytes)
    }
}

/// `.onMove` offsets: `destination` is an index in the ORIGINAL array, i.e.
/// "insert before the element currently at this index". Cases mirror
/// SwiftUI's `Array.move(fromOffsets:toOffset:)`.
@MainActor
struct TodoStoreMoveTests {
    @Test(arguments: [
        ([0], 3, ["b", "c", "a", "d"]),     // down, before d
        ([0], 4, ["b", "c", "d", "a"]),     // to end
        ([3], 0, ["d", "a", "b", "c"]),     // to start
        ([2], 1, ["a", "c", "b", "d"]),     // up one
        ([1, 3], 0, ["b", "d", "a", "c"]),  // multi, to start
        ([0, 2], 4, ["b", "d", "a", "c"]),  // multi, to end
        ([0, 3], 2, ["b", "a", "d", "c"]),  // multi, around destination
    ])
    func move(_ source: [Int], _ destination: Int, _ expected: [String]) {
        let fileURL = FileManager.default.temporaryDirectory
            .appending(path: "GoTodoTests-\(UUID().uuidString)/todos.json")
        let store = TodoStore(persistence: TodoPersistence(fileURL: fileURL))
        ["a", "b", "c", "d"].forEach { store.add($0) }
        store.moveActive(fromOffsets: IndexSet(source), toOffset: destination)
        #expect(store.activeItems.map(\.title) == expected)
    }
}
