import AppKit
import SwiftUI

enum PopoverTab: String, CaseIterable, Identifiable {
    case todo = "Todo"
    case history = "History"
    case settings = "Settings"

    var id: Self { self }
}

/// Root of the menu bar popover: segmented tabs, the selected tab, and a
/// bottom bar showing counts, or, briefly after a delete/clear, an undo
/// offer in their place (so it never covers a task).
struct PopoverView: View {
    let store: TodoStore
    let loginItem: LoginItem

    @State private var tab: PopoverTab = .todo
    @State private var editing: RowEditing?
    // Text state lives here (not in the tabs) so it survives tab switches and
    // so `isTyping` can see whether a focused field actually has text.
    @State private var newTitle = ""
    @State private var searchQuery = ""
    @State private var noteDraft = ""
    @State private var titleDraft = ""
    @FocusState private var addFieldFocused: Bool
    @FocusState private var searchFocused: Bool

    /// Menu-like proportions (cf. native status menus). Height follows the
    /// content of the selected tab.
    static let width: CGFloat = 300

    /// While the user is actually editing text, ⌘Z belongs to the text field
    /// (text undo), not to the undo bar. A focused but *empty* add/search
    /// field doesn't count: the add field is focused almost all the time on
    /// the Todo tab, and ⌘Z must still undo a delete there.
    private var isTyping: Bool {
        (addFieldFocused && !newTitle.isEmpty)
            || (searchFocused && !searchQuery.isEmpty)
            || (tab == .todo && editing != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if Theme.neutralTabBar {
                    NeutralSegmentedControl(options: PopoverTab.allCases, selection: $tab, title: \.rawValue)
                } else {
                    Picker("View", selection: $tab) {
                        ForEach(PopoverTab.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
            }
            .frame(width: 230)
            .padding(.top, 14)
            .padding(.bottom, 6)

            Group {
                switch tab {
                case .todo:
                    TodoTab(
                        store: store, editing: $editing, newTitle: $newTitle,
                        titleDraft: $titleDraft, noteDraft: $noteDraft,
                        addFieldFocused: $addFieldFocused,
                        onFinishTitleEdit: finishTitleEdit
                    )
                case .history:
                    HistoryTab(store: store, query: $searchQuery, searchFocused: $searchFocused)
                case .settings:
                    SettingsTab(store: store, loginItem: loginItem)
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)

            if let notice = store.notice {
                NoticeBanner(
                    message: notice.message,
                    onDismiss: notice.isDismissible ? { store.dismissNotice() } : nil
                )
            }
            if let message = loginItem.errorMessage {
                NoticeBanner(message: message, onDismiss: { loginItem.clearError() })
            }

            Divider()
            bottomBar
        }
        .frame(width: Self.width)
        // Steady contrast regardless of what's behind the glass (adapts to
        // light/dark mode via the window background colour).
        .background(Color(nsColor: .windowBackgroundColor).opacity(Theme.popoverBackingOpacity))
        // Native menu typography: system font at menu size, and soft
        // dark-grey text (like menu items on glass) rather than pure black.
        // `.secondary`/`.tertiary` derive from this, so the hierarchy holds.
        .font(.system(size: 13))
        .foregroundStyle(Color.primary.opacity(0.8))
        // No keyboard focus rings (like native menus). Without this, on tabs
        // with no text field macOS rings the first button, e.g. the Todo tab.
        .focusEffectDisabled()
        // MenuBarExtra keeps its window around, so onAppear fires only once.
        // Re-focus the add field (and re-read login state) each time the
        // popover is shown.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            loginItem.refresh()
            if tab == .todo, editing == nil {
                DispatchQueue.main.async { addFieldFocused = true }
            }
        }
        // Closing the popover saves an open rename (macOS convention: only
        // Esc / ✕ cancel). An open note editor is kept along with its draft.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            finishTitleEdit()
        }
        .onChange(of: tab) { _, newTab in
            // Leaving the tab saves an open rename. A note edit is kept (its
            // draft lives in `noteDraft`) and reopens when you come back.
            finishTitleEdit()
            if newTab == .todo, editing == nil {
                DispatchQueue.main.async { addFieldFocused = true }
            }
        }
        // If the task being edited leaves the Todo list (completed, deleted,
        // cleared from another tab), drop the stale editor state.
        .onChange(of: store.activeItems.map(\.id)) { _, activeIDs in
            if let id = editing?.itemID, !activeIDs.contains(id) { editing = nil }
        }
    }

    /// Ends an open rename by saving it (an empty title is rejected by the
    /// store, keeping the original). Reads `editing` at call time, so after
    /// Esc / ✕ has cancelled, a late focus-loss callback saves nothing.
    private func finishTitleEdit() {
        guard case .title(let id) = editing else { return }
        store.rename(id, to: titleDraft)
        editing = nil
    }

    private var bottomBar: some View {
        ZStack {
            if let pending = store.pendingUndo {
                UndoBar(pending: pending, shortcutEnabled: !isTyping) {
                    store.undoRemoval()
                }
                .transition(.opacity)
            } else {
                Text("\(store.activeItems.count) to do · \(store.completedItems.count) done")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .transition(.opacity)
            }
        }
        .font(.callout)
        .padding(.horizontal, 16)
        // Fixed height so swapping counts <-> undo never shifts the layout.
        .frame(maxWidth: .infinity, minHeight: 36, maxHeight: 36)
        .background(store.pendingUndo == nil ? Color.clear : Color.accentColor.opacity(0.08))
        .animation(.easeOut(duration: 0.2), value: store.pendingUndo?.id)
        // Auto-dismiss after a few seconds. Keyed on the undo's id, so a
        // newer delete restarts the clock; dismissUndo(id:) ignores stale
        // ids anyway.
        .task(id: store.pendingUndo?.id) {
            guard let id = store.pendingUndo?.id else { return }
            guard (try? await Task.sleep(for: UndoBar.lifetime)) != nil else { return }
            store.dismissUndo(id: id)
        }
    }
}

/// "Deleted “task 1”   Undo" — shown in the bottom bar for a few seconds
/// after a delete or clear.
struct UndoBar: View {
    static let lifetime: Duration = .seconds(6)

    let pending: PendingUndo
    let shortcutEnabled: Bool
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "trash")
                .foregroundStyle(.secondary)
            Text(Self.message(for: pending.kind))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Button("Undo", action: onUndo)
                .buttonStyle(.plain)
                .fontWeight(.semibold)
                .foregroundStyle(Color.accentColor)
                .keyboardShortcut(shortcutEnabled ? KeyboardShortcut("z", modifiers: .command) : nil)
                .help("Undo (⌘Z)")
        }
    }

    static func message(for kind: RemovalKind) -> String {
        switch kind {
        case .deleted(let title):
            "Deleted “\(title)”"
        case .clearedCompleted(let count):
            "Cleared \(count) completed \(count == 1 ? "task" : "tasks")"
        case .clearedAll(let count):
            "Cleared all \(count) \(count == 1 ? "task" : "tasks")"
        case .erased(let title):
            "Erased “\(title)”"
        case .emptiedDeleted(let count):
            "Erased \(count) deleted \(count == 1 ? "task" : "tasks")"
        }
    }
}

/// A load/save or login problem, with an optional ✕ to dismiss it.
struct NoticeBanner: View {
    let message: String
    let onDismiss: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .accessibilityHidden(true)
            Text(message)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .help("Dismiss")
                .accessibilityLabel("Dismiss")
            }
        }
        .font(.caption)
        .foregroundStyle(Theme.dangerRed)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
}

/// Centered icon + message for an empty tab.
struct EmptyStateView: View {
    let systemImage: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.tertiary)
            Text(message)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 110)
    }
}
