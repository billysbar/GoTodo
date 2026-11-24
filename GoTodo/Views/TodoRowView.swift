import SwiftUI

/// Which inline editor (if any) is open in the Todo tab. Only one at a time.
enum RowEditing: Equatable {
    case title(UUID)
    case note(UUID)

    var itemID: UUID {
        switch self {
        case .title(let id), .note(let id): id
        }
    }
}

/// A row in the Todo tab: toggle, title (inline-renamable), note preview or
/// note editor, note button, delete.
struct TodoRowView: View {
    let item: TodoItem
    let editing: RowEditing?
    /// Rename draft; owned by the popover so any exit path can save it.
    @Binding var titleDraft: String
    /// Draft for the note editor; owned by the popover so it survives tab
    /// switches.
    @Binding var noteDraft: String
    let onToggle: () -> Void
    let onBeginTitleEdit: () -> Void
    /// Return false to keep the editor open (e.g. empty title rejected).
    let onCommitTitle: (String) -> Bool
    let onBeginNoteEdit: () -> Void
    let onCommitNote: (String) -> Void
    let onCancelEdit: () -> Void
    let onDelete: () -> Void
    /// Saves and closes an open rename (click-away, focus moving elsewhere).
    let onFinishTitleEdit: () -> Void
    /// Any click on this row (used to save a rename open on another row).
    let onRowTapped: () -> Void

    @State private var deleteHovered = false
    @State private var rowHovered = false
    // Per-row focus, so starting an edit on another row can't be mistaken
    // for "clicked away" on this one.
    @FocusState private var titleFocused: Bool

    private var isEditingTitle: Bool { editing == .title(item.id) }
    private var isEditingNote: Bool { editing == .note(item.id) }
    private var hasNote: Bool { !item.note.isEmpty }
    private var showActions: Bool { !Theme.todoActionsOnHover || rowHovered }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: "circle")
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Mark as done")
            .accessibilityLabel("Mark “\(item.title)” as done")

            VStack(alignment: .leading, spacing: 3) {
                titleView
                if isEditingNote {
                    NoteEditorView(
                        draft: $noteDraft,
                        onSave: onCommitNote,
                        onCancel: onCancelEdit
                    )
                    .padding(.top, 3)
                } else if hasNote {
                    NotePreview(note: item.note)
                        .onTapGesture(count: 2, perform: onBeginNoteEdit)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 1)

            // Trailing actions take space only while visible: on hover (💬 +
            // 🗑), or just 💬 when the task has a note. Otherwise the title
            // gets the full width. On hover only the truncation point moves.
            if !isEditingTitle && !isEditingNote && (showActions || hasNote) {
                Button(action: onBeginNoteEdit) {
                    Image(systemName: hasNote ? "text.bubble.fill" : "text.bubble")
                        .font(.system(size: 14))
                        .foregroundStyle(hasNote ? Color.accentColor.opacity(Theme.noteIconOpacity) : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(hasNote ? "Edit note" : "Add note")
                .accessibilityLabel(hasNote ? "Edit note" : "Add note")
                .padding(.top, 2)
            }
            if !isEditingTitle && !isEditingNote && showActions {

                // Neutral like the note button; red only on hover. Delete is
                // recoverable (History → Deleted), so it shouldn't shout.
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 14))
                        .dangerHover(deleteHovered)
                }
                .buttonStyle(.plain)
                .onHover { deleteHovered = $0 }
                .help("Delete (moves to History → Deleted)")
                .accessibilityLabel("Delete “\(item.title)”")
                .padding(.top, 2)
            }
        }
        // Menu-style row: padded, with a soft highlight under the mouse.
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        // Drag affordance, drawn in the row's left padding so it takes no
        // layout space. The whole row is draggable (List .onMove); the grip
        // just makes that discoverable. Its tooltip is the only place the
        // hint appears, so it never mixes with the title's full-title tooltip.
        .overlay(alignment: .leading) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(.tertiary)
                .frame(width: 8, height: 22)
                .contentShape(Rectangle())
                .pointerStyle(.grabIdle)
                .help("Drag to reorder · double-click a title to rename")
                .accessibilityHidden(true)  // reorder is a pointer gesture
                .opacity(showActions && !isEditingTitle && !isEditingNote ? 1 : 0)
                .allowsHitTesting(showActions)
                .padding(.top, 3)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(rowHovered ? 0.07 : 0)))
        .contentShape(Rectangle())
        .onHover { rowHovered = $0 }
        // Clicking any row ends a rename open on a *different* row (clicks
        // don't move keyboard focus, so focus loss alone can't catch this).
        .simultaneousGesture(TapGesture().onEnded { if !isEditingTitle { onRowTapped() } })
        .contextMenu {
            Button("Rename", action: onBeginTitleEdit)
            Button(hasNote ? "Edit Note" : "Add Note", action: onBeginNoteEdit)
            Button("Mark as Done", action: onToggle)
            Divider()
            Button("Delete", role: .destructive, action: onDelete)
        }
    }

    private func commitTitle() {
        if !onCommitTitle(titleDraft) { titleFocused = true }
    }

    @ViewBuilder
    private var titleView: some View {
        if isEditingTitle {
            // Inline rename: visibly an editor, with explicit save / cancel
            // so it's obvious how to get out (↩ and esc also work).
            HStack(spacing: 6) {
                TextField("Task", text: $titleDraft)
                    .textFieldStyle(.plain)
                    .focused($titleFocused)
                    .onSubmit(commitTitle)
                    .onExitCommand(perform: onCancelEdit)
                Button(action: commitTitle) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .help("Save (↩)")
                .accessibilityLabel("Save title")
                Button(action: onCancelEdit) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Cancel (esc)")
                .accessibilityLabel("Cancel rename")
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.accentColor.opacity(0.55), lineWidth: 1))
            .padding(.horizontal, -6)  // keep the text aligned with other titles
            .onAppear { titleFocused = true }
            .onChange(of: titleFocused) { _, focused in
                // Focus moved to another field (e.g. the add field): save,
                // like a Finder rename. Only Esc / ✕ cancel.
                if !focused { onFinishTitleEdit() }
            }
        } else {
            Text(item.title)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(item.title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(count: 2, perform: onBeginTitleEdit)
        }
    }
}

/// One-line preview of a note, shown under the title.
struct NotePreview: View {
    let note: String

    var body: some View {
        Text(note.replacingOccurrences(of: "\n", with: " "))
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
            .help(note)
    }
}

/// Inline multi-line note editor. Return inserts a newline; ⌘↩ saves; Esc
/// cancels. It stays open until saved or cancelled, and its draft is owned
/// by the popover, so a half-written note survives the popover closing and
/// switching tabs.
struct NoteEditorView: View {
    @Binding var draft: String
    let onSave: (String) -> Void
    let onCancel: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            TextEditor(text: $draft)
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .padding(4)
                .frame(height: 72)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor.opacity(focused ? 0.6 : 0), lineWidth: 1))
                .focused($focused)
                .onExitCommand(perform: onCancel)

            HStack(spacing: 8) {
                Text("⌘↩ to save")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer()
                // Shortcuts apply only while the editor has focus; keyboard
                // shortcuts are window-wide, so otherwise Esc / ⌘↩ in the add
                // field would cancel / save this note.
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(focused ? .cancelAction : nil)
                Button("Save") { onSave(draft) }
                    .keyboardShortcut(focused ? KeyboardShortcut(.return, modifiers: .command) : nil)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .onAppear { focused = true }
    }
}
