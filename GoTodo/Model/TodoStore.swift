import Foundation
import Observation
import os

/// What a destructive action did, so the UI can say exactly what Undo will
/// bring back.
enum RemovalKind: Equatable, Sendable {
    /// Soft delete: moved to History → Deleted.
    case deleted(title: String)
    case clearedCompleted(count: Int)
    case clearedAll(count: Int)
    /// Hard delete: removed from disk.
    case erased(title: String)
    case emptiedDeleted(count: Int)
}

/// A one-shot undo for the most recent destructive action. Only offered
/// right after one; any other change discards it.
struct PendingUndo: Equatable, Sendable {
    let id: UUID
    let kind: RemovalKind
    fileprivate let snapshot: [TodoItem]
}

/// A load/save problem to show the user. Never contains task titles.
enum StoreNotice: Equatable, Sendable {
    /// Saved file was corrupt and was moved aside; starting empty is fine.
    case quarantined(fileName: String)
    /// Saved file exists but can't be read; saving is off until restart.
    case unreadable(reason: String)
    /// The last save failed; cleared automatically by the next good save.
    case saveFailed(reason: String)

    var message: String {
        switch self {
        case .quarantined(let fileName):
            "Saved list was unreadable and was moved to \(fileName)."
        case .unreadable(let reason):
            "Can't read the saved list, so changes won't be saved. (\(reason))"
        case .saveFailed(let reason):
            "Couldn't save changes: \(reason)"
        }
    }

    /// `unreadable` stays up: it explains why nothing is being saved.
    var isDismissible: Bool {
        if case .unreadable = self { return false }
        return true
    }
}

/// History tab filter.
enum HistoryFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case done = "Done"
    case deleted = "Deleted"

    var id: Self { self }
}

@MainActor
@Observable
final class TodoStore {
    /// Every task kept, including soft-deleted ones. Views should use the
    /// filtered accessors below.
    private(set) var items: [TodoItem] = []
    /// A load or save problem the user should see.
    private(set) var notice: StoreNotice?
    /// Set right after a destructive action; nil otherwise.
    private(set) var pendingUndo: PendingUndo?

    /// Todo list, in the user's order.
    var activeItems: [TodoItem] { items.filter(\.isActive) }
    /// Completed and not deleted, most recently completed first.
    var completedItems: [TodoItem] {
        items.filter { $0.isCompleted && !$0.isDeleted }.sorted {
            ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast)
        }
    }
    /// Soft-deleted, most recently deleted first.
    var deletedItems: [TodoItem] {
        items.filter(\.isDeleted).sorted { $0.lastEventAt > $1.lastEventAt }
    }

    @ObservationIgnored private let persistence: TodoPersistence
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var savingEnabled = true
    @ObservationIgnored private let logger = Logger(subsystem: "dev.gotodo.GoTodo", category: "store")

    init(
        persistence: TodoPersistence = TodoPersistence(fileURL: TodoPersistence.defaultFileURL),
        now: @escaping () -> Date = Date.init
    ) {
        self.persistence = persistence
        self.now = now
        switch persistence.load() {
        case .loaded(let loaded):
            items = loaded
        case .missing:
            items = []
        case .quarantined(let url):
            items = []
            notice = .quarantined(fileName: url.lastPathComponent)
            logger.error("Quarantined corrupt task file to \(url.lastPathComponent, privacy: .public)")
        case .unreadable(let reason):
            items = []
            savingEnabled = false
            notice = .unreadable(reason: reason)
            logger.error("Task file unreadable; saving disabled: \(reason, privacy: .public)")
        }
    }

    // MARK: - History

    /// Tasks for the History tab: filtered, searched (title and note; case-
    /// and diacritic-insensitive), newest event first.
    func history(filter: HistoryFilter, query: String) -> [TodoItem] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return items
            .filter { item in
                switch filter {
                case .all: true
                case .done: item.isCompleted && !item.isDeleted
                case .deleted: item.isDeleted
                }
            }
            .filter { item in
                needle.isEmpty
                    || item.title.localizedStandardContains(needle)
                    || item.note.localizedStandardContains(needle)
            }
            .sorted { $0.lastEventAt > $1.lastEventAt }
    }

    // MARK: - Editing

    @discardableResult
    func add(_ rawTitle: String) -> Bool {
        let title = Self.clean(rawTitle)
        guard !title.isEmpty else { return false }
        let created = now()
        mutate { $0.append(TodoItem(title: title, createdAt: created)) }
        return true
    }

    /// Done ⇄ not done. Ignored for deleted tasks (restore them first).
    func toggle(_ id: UUID) {
        let stamp = now()
        mutate { items in
            guard let index = items.firstIndex(where: { $0.id == id }), !items[index].isDeleted else { return }
            items[index].isCompleted.toggle()
            items[index].completedAt = items[index].isCompleted ? stamp : nil
        }
    }

    /// Puts a done or deleted task back on the Todo list.
    func restoreToTodo(_ id: UUID) {
        mutate { items in
            guard let index = items.firstIndex(where: { $0.id == id }) else { return }
            items[index].isCompleted = false
            items[index].completedAt = nil
            items[index].deletedAt = nil
        }
    }

    /// Returns false (and changes nothing) if the cleaned title is empty.
    @discardableResult
    func rename(_ id: UUID, to rawTitle: String) -> Bool {
        let title = Self.clean(rawTitle)
        guard !title.isEmpty else { return false }
        mutate { items in
            guard let index = items.firstIndex(where: { $0.id == id }) else { return }
            items[index].title = title
        }
        return true
    }

    /// Sets or clears (empty string) a task's note. Leading/trailing
    /// whitespace is trimmed; inner newlines are kept.
    func setNote(_ id: UUID, to rawNote: String) {
        let note = rawNote.trimmingCharacters(in: .whitespacesAndNewlines)
        mutate { items in
            guard let index = items.firstIndex(where: { $0.id == id }) else { return }
            items[index].note = note
        }
    }

    /// Reorders the Todo list. Offsets are positions within `activeItems`
    /// (what `.onMove` reports); other items keep their slots, so a
    /// restored task returns to where it was.
    func moveActive(fromOffsets source: IndexSet, toOffset destination: Int) {
        mutate { items in
            var active = items.filter(\.isActive)
            active.moveElements(fromOffsets: source, toOffset: destination)
            var reordered = active.makeIterator()
            for index in items.indices where items[index].isActive {
                if let next = reordered.next() { items[index] = next }
            }
        }
    }

    // MARK: - Removing (soft)

    /// Moves a task to History → Deleted.
    func delete(_ id: UUID) {
        guard let item = items.first(where: { $0.id == id }), !item.isDeleted else { return }
        let stamp = now()
        mutate(offeringUndo: .deleted(title: item.title)) { items in
            guard let index = items.firstIndex(where: { $0.id == id }) else { return }
            items[index].deletedAt = stamp
        }
    }

    /// Moves every completed task to History → Deleted.
    func clearCompleted() {
        let count = completedItems.count
        let stamp = now()
        mutate(offeringUndo: .clearedCompleted(count: count)) { items in
            for index in items.indices where items[index].isCompleted && !items[index].isDeleted {
                items[index].deletedAt = stamp
            }
        }
    }

    /// Moves every task that isn't already deleted to History → Deleted.
    func clearAll() {
        let count = items.filter { !$0.isDeleted }.count
        let stamp = now()
        mutate(offeringUndo: .clearedAll(count: count)) { items in
            for index in items.indices where !items[index].isDeleted {
                items[index].deletedAt = stamp
            }
        }
    }

    // MARK: - Erasing (hard)

    /// Permanently removes a task from disk. Only allowed once it's deleted,
    /// so nothing is erased in one click from the Todo list.
    func erase(_ id: UUID) {
        guard let item = items.first(where: { $0.id == id }), item.isDeleted else { return }
        mutate(offeringUndo: .erased(title: item.title)) { $0.removeAll { $0.id == id } }
    }

    /// Permanently removes every deleted task from disk.
    func emptyDeleted() {
        let count = deletedItems.count
        mutate(offeringUndo: .emptiedDeleted(count: count)) { $0.removeAll(where: \.isDeleted) }
    }

    // MARK: - Undo

    /// Restores the list to exactly how it was before the last destructive
    /// action. Safe because any other change in between discards
    /// `pendingUndo`. (After an erase, the snapshot lives only in memory
    /// until this runs or the offer is dismissed; it is never written.)
    func undoRemoval() {
        guard let pending = pendingUndo else { return }
        items = pending.snapshot
        pendingUndo = nil
        save()
    }

    /// Hides the current notice if it's dismissible.
    func dismissNotice() {
        if notice?.isDismissible == true { notice = nil }
    }

    /// Hides the undo offer, unless a newer one has replaced it (so an old
    /// timer can't dismiss a fresh offer).
    func dismissUndo(id: UUID) {
        if pendingUndo?.id == id { pendingUndo = nil }
    }

    // MARK: - Internals

    /// Applies a change and saves immediately; a no-op does nothing at all.
    /// Destructive changes pass `offeringUndo`, which replaces any pending
    /// undo; every other real change discards it.
    private func mutate(offeringUndo kind: RemovalKind? = nil, _ change: (inout [TodoItem]) -> Void) {
        var updated = items
        change(&updated)
        guard updated != items else { return }
        pendingUndo = kind.map { PendingUndo(id: UUID(), kind: $0, snapshot: items) }
        items = updated
        save()
    }

    private func save() {
        guard savingEnabled else { return }
        do {
            try persistence.save(items)
            if case .saveFailed = notice { notice = nil }
        } catch {
            notice = .saveFailed(reason: error.localizedDescription)
            logger.error("Save failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Trims whitespace and collapses newlines so a pasted multi-line string
    /// becomes a single-line title.
    private static func clean(_ title: String) -> String {
        title.components(separatedBy: .newlines)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private extension Array {
    /// Same semantics as SwiftUI's `move(fromOffsets:toOffset:)` (the offsets
    /// `.onMove` hands us), without importing SwiftUI into the model layer.
    mutating func moveElements(fromOffsets source: IndexSet, toOffset destination: Int) {
        let valid = IndexSet(source.filter { indices.contains($0) })
        guard !valid.isEmpty else { return }
        let target = Swift.min(Swift.max(destination, 0), count)
        let moving = valid.map { self[$0] }
        let insertAt = target - valid.count(in: 0..<target)
        for index in valid.reversed() { remove(at: index) }
        insert(contentsOf: moving, at: insertAt)
    }
}
