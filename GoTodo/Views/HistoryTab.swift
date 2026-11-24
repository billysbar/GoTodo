import SwiftUI

/// Searchable record of finished and deleted tasks (and, under "All", open
/// ones too), grouped by the day of each task's latest event.
struct HistoryTab: View {
    let store: TodoStore
    /// Owned by the popover so it survives tab switches and so ⌘Z knows
    /// whether the search field has text.
    @Binding var query: String
    var searchFocused: FocusState<Bool>.Binding

    @State private var filter: HistoryFilter = .done

    var body: some View {
        let results = store.history(filter: filter, query: query)

        VStack(spacing: 8) {
            searchField
            HStack(spacing: 8) {
                Group {
                    if Theme.neutralTabBar {
                        NeutralSegmentedControl(
                            options: HistoryFilter.allCases, selection: $filter,
                            title: \.rawValue, compact: true
                        )
                    } else {
                        Picker("Show", selection: $filter) {
                            ForEach(HistoryFilter.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .controlSize(.small)
                    }
                }
                .frame(maxWidth: 170)
                Spacer()
                bulkAction
            }
            .padding(.horizontal, 16)

            Divider().padding(.horizontal, 16)

            Group {
                if results.isEmpty {
                    EmptyStateView(systemImage: emptyIcon, message: emptyMessage)
                        .frame(maxHeight: .infinity)
                } else {
                List {
                    ForEach(HistoryGrouping.byDay(results), id: \.day) { group in
                        // Day heading as an ordinary row, not a Section
                        // header: plain-list headers stay pinned and, with no
                        // background, overlap the next heading while scrolling.
                        Text(HistoryGrouping.dayLabel(group.day))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 6)
                            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(group.items) { item in
                            HistoryRowView(
                                item: item,
                                onRestore: { store.restoreToTodo(item.id) },
                                onDelete: { store.delete(item.id) },
                                onErase: { store.erase(item.id) }
                            )
                            .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                }
            }
            // Fixed, so typing a search doesn't make the popover jump.
            .frame(height: Self.resultsHeight)
        }
        .padding(.top, 8)
    }

    static let resultsHeight: CGFloat = 320

    // MARK: - Pieces

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search tasks and notes…", text: $query)
                .textFieldStyle(.plain)
                .focused(searchFocused)
                .onExitCommand { query = "" }
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Clear search")
                .accessibilityLabel("Clear search")
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
        .padding(.horizontal, 16)
    }

    /// "Clear done" on Done, "Empty" on Deleted; nothing on All.
    @ViewBuilder
    private var bulkAction: some View {
        switch filter {
        case .all:
            EmptyView()
        case .done:
            PillButton(title: "Clear Done", style: .neutral, disabled: store.completedItems.isEmpty) {
                store.clearCompleted()
            }
            .help("Move all done tasks to Deleted")
        case .deleted:
            PillButton(title: "Empty", style: Theme.coloredHistory ? .danger : .neutral, disabled: store.deletedItems.isEmpty) {
                store.emptyDeleted()
            }
            .help("Permanently erase all deleted tasks")
        }
    }

    private var emptyIcon: String {
        if !query.isEmpty { return "magnifyingglass" }
        return switch filter {
        case .all: "clock"
        case .done: "checkmark.circle"
        case .deleted: "trash"
        }
    }

    private var emptyMessage: String {
        if !query.isEmpty { return "No matches" }
        return switch filter {
        case .all: "No history yet"
        case .done: "No completed tasks"
        case .deleted: "Nothing deleted"
        }
    }

}

struct HistoryRowView: View {
    let item: TodoItem
    let onRestore: () -> Void
    let onDelete: () -> Void
    let onErase: () -> Void

    @State private var removeHovered = false
    @State private var rowHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            statusIcon
                .font(.system(size: 15))
                .frame(width: 18)
                .padding(.top, 1)
                .accessibilityLabel(statusLabel)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .strikethrough(item.isCompleted && !item.isDeleted)
                    .foregroundStyle(item.isActive ? .primary : .secondary)
                    .lineLimit(1)
                if !item.note.isEmpty {
                    NotePreview(note: item.note)
                }
                Text(eventLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(lifecycle)

            if !item.isActive {
                Button(action: onRestore) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.coloredHistory ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .help("Move back to Todo")
                .accessibilityLabel("Move “\(item.title)” back to Todo")
                .padding(.top, 2)
            }

            Button(action: item.isDeleted ? onErase : onDelete) {
                Image(systemName: item.isDeleted ? "xmark.bin" : "trash")
                    .font(.system(size: 13))
                    .dangerHover(removeHovered)
            }
            .buttonStyle(.plain)
            .onHover { removeHovered = $0 }
            .help(item.isDeleted ? "Erase permanently" : "Delete (moves to Deleted)")
            .accessibilityLabel(item.isDeleted ? "Erase “\(item.title)” permanently" : "Delete “\(item.title)”")
            .padding(.top, 2)
        }
        // Menu-style row: padded, with a soft highlight under the mouse.
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(rowHovered ? 0.07 : 0)))
        .contentShape(Rectangle())
        .onHover { rowHovered = $0 }
        .contextMenu {
            if !item.isActive {
                Button("Move Back to Todo", action: onRestore)
                Divider()
            }
            if item.isDeleted {
                Button("Erase Permanently", role: .destructive, action: onErase)
            } else {
                Button("Delete", role: .destructive, action: onDelete)
            }
        }
    }

    /// Status for VoiceOver (the icon itself is decorative).
    private var statusLabel: String {
        item.isDeleted ? "Deleted" : item.isCompleted ? "Done" : "Open"
    }

    @ViewBuilder
    private var statusIcon: some View {
        if item.isDeleted {
            Image(systemName: "trash.circle").foregroundStyle(.secondary)
        } else if item.isCompleted {
            if Theme.coloredHistory {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .green)
            } else {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.secondary)
            }
        } else {
            Image(systemName: "circle").foregroundStyle(.secondary)
        }
    }

    /// Latest event at a glance; the day is in the section header.
    private var eventLine: String {
        let time = item.lastEventAt.formatted(date: .omitted, time: .shortened)
        if item.isDeleted { return "Deleted \(time)" }
        if item.isCompleted { return "Done \(time)" }
        return "Added \(time)"
    }

    /// Full title and lifecycle, shown on hover.
    private var lifecycle: String {
        func stamp(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .shortened) }
        var parts = [item.title, "Added \(stamp(item.createdAt))"]
        if let done = item.completedAt { parts.append("Done \(stamp(done))") }
        if let deleted = item.deletedAt { parts.append("Deleted \(stamp(deleted))") }
        return parts.joined(separator: "\n")
    }
}

/// Small rounded, tinted text button (History bulk actions). Turns red on
/// hover, like the trash icons, since both actions remove tasks.
struct PillButton: View {
    enum Style {
        /// Normal text colour until hovered.
        case neutral
        /// Red even when not hovered.
        case danger
    }

    let title: String
    let style: Style
    let disabled: Bool
    let action: () -> Void

    @State private var hovered = false

    private var color: Color {
        if hovered && !disabled { return Theme.dangerRed }
        switch style {
        case .neutral: return .primary
        case .danger: return Theme.dangerRed
        }
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .fixedSize()  // never truncate the label; the filter beside it gives way
                .foregroundStyle(color)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(color.opacity(hovered && !disabled ? Theme.dangerFillOpacity : 0.10)))
                .animation(.easeOut(duration: 0.12), value: hovered)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
    }
}
