import Foundation

struct TodoItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var title: String
    /// Free-form, possibly multi-line. Empty means no note.
    var note: String
    var isCompleted: Bool
    var createdAt: Date
    /// When the task was last marked done; nil while active (and for items
    /// completed by versions that predate this field).
    var completedAt: Date?
    /// When the task was deleted (soft delete: it stays in History until
    /// erased). nil = not deleted.
    var deletedAt: Date?

    var isDeleted: Bool { deletedAt != nil }
    /// On the Todo list: neither completed nor deleted.
    var isActive: Bool { !isCompleted && !isDeleted }
    /// Most recent lifecycle event, used to order and group History.
    var lastEventAt: Date { deletedAt ?? completedAt ?? createdAt }
    /// Full title and lifecycle, one per line; the row tooltip.
    var lifecycleSummary: String {
        func stamp(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .shortened) }
        var parts = [title, "Added \(stamp(createdAt))"]
        if let completedAt { parts.append("Done \(stamp(completedAt))") }
        if let deletedAt { parts.append("Deleted \(stamp(deletedAt))") }
        return parts.joined(separator: "\n")
    }

    init(
        id: UUID = UUID(),
        title: String,
        note: String = "",
        isCompleted: Bool = false,
        createdAt: Date = Date(),
        completedAt: Date? = nil,
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.note = note
        self.isCompleted = isCompleted
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.deletedAt = deletedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, note, isCompleted, createdAt, completedAt, deletedAt
    }

    // Only `id` and `title` are required, so files written by older versions
    // keep decoding as fields are added.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        isCompleted = try container.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
        deletedAt = try container.decodeIfPresent(Date.self, forKey: .deletedAt)
    }
}
