import SwiftUI

struct TodoTab: View {
    let store: TodoStore
    @Binding var editing: RowEditing?
    @Binding var newTitle: String
    @Binding var titleDraft: String
    @Binding var noteDraft: String
    var addFieldFocused: FocusState<Bool>.Binding
    /// Saves and closes an open rename (owned by the popover).
    let onFinishTitleEdit: () -> Void

    /// Saves the open note draft when it belongs to `id`, before the editor
    /// goes away (completing or deleting the task).
    private func saveOpenNote(of id: UUID) {
        guard case .note(id) = editing else { return }
        store.setNote(id, to: noteDraft)
    }

    /// Saves an open note draft on any row other than `id`, before another
    /// editor replaces it, so typed text is never silently dropped.
    private func saveOpenNote(exceptFor id: UUID) {
        guard case .note(let openID) = editing, openID != id else { return }
        store.setNote(openID, to: noteDraft)
    }

    private var canAdd: Bool {
        !newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            addRow
            Divider().padding(.horizontal, 16)

            if store.activeItems.isEmpty {
                EmptyStateView(
                    systemImage: "checkmark.circle",
                    message: store.completedItems.isEmpty ? "Nothing to do" : "All done"
                )
            } else {
                List {
                    ForEach(store.activeItems) { item in
                        TodoRowView(
                            item: item,
                            editing: editing,
                            titleDraft: $titleDraft,
                            noteDraft: $noteDraft,
                            onToggle: {
                                onFinishTitleEdit()  // keep a rename in progress
                                saveOpenNote(of: item.id)
                                if editing?.itemID == item.id { editing = nil }
                                store.toggle(item.id)
                            },
                            onBeginTitleEdit: {
                                onFinishTitleEdit()  // save any rename open on another row
                                saveOpenNote(exceptFor: item.id)
                                titleDraft = item.title
                                editing = .title(item.id)
                            },
                            onCommitTitle: { draft in
                                guard store.rename(item.id, to: draft) else { return false }
                                editing = nil
                                return true
                            },
                            onBeginNoteEdit: {
                                onFinishTitleEdit()  // keep a rename in progress
                                saveOpenNote(exceptFor: item.id)
                                noteDraft = item.note
                                editing = .note(item.id)
                            },
                            onCommitNote: { draft in
                                store.setNote(item.id, to: draft)
                                editing = nil
                            },
                            onCancelEdit: { if editing?.itemID == item.id { editing = nil } },
                            onDelete: {
                                saveOpenNote(of: item.id)
                                if editing?.itemID == item.id { editing = nil }
                                store.delete(item.id)
                            },
                            onFinishTitleEdit: onFinishTitleEdit,
                            onRowTapped: onFinishTitleEdit
                        )
                        .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                    .onMove { store.moveActive(fromOffsets: $0, toOffset: $1) }
                }
                .listStyle(.plain)
                // Let the popover's translucent material show through instead
                // of the List's own opaque background.
                .scrollContentBackground(.hidden)
                // List has no intrinsic height; size it to its rows (an
                // estimate; it scrolls if slightly short), capped.
                .frame(height: min(store.activeItems.reduce(8) { $0 + rowHeight(for: $1) }, Self.maxListHeight))
            }
        }
    }

    private var addRow: some View {
        HStack(spacing: 10) {
            TextField(
                "Add a new task",
                text: $newTitle,
                prompt: Text("Add a new task…").foregroundStyle(Color.primary.opacity(Theme.addPlaceholderOpacity))
            )
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused(addFieldFocused)
                .onSubmit(submit)

            Button(action: submit) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Theme.addButtonColor.opacity(canAdd ? 1 : Theme.addButtonIdleOpacity)))
            }
            .buttonStyle(.plain)
            .disabled(!canAdd)
            .help("Add task")
            .accessibilityLabel("Add task")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    static let maxListHeight: CGFloat = 340

    private func rowHeight(for item: TodoItem) -> CGFloat {
        var height: CGFloat = 28                     // one-line title + insets
        if editing == .note(item.id) {
            height += 112                            // note editor + buttons
        } else if !item.note.isEmpty {
            height += 17                             // note preview line
        }
        return height
    }

    private func submit() {
        if store.add(newTitle) { newTitle = "" }
        addFieldFocused.wrappedValue = true
    }
}
