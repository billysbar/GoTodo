import AppKit
import SwiftUI

struct SettingsTab: View {
    let store: TodoStore
    let loginItem: LoginItem

    var body: some View {
        let active = store.activeItems.count
        let completed = store.completedItems.count
        let deleted = store.deletedItems.count

        VStack(alignment: .leading, spacing: 16) {
            section("Statistics") {
                statRow(color: Theme.coloredStatDots ? .blue : .secondary, label: "Active", value: active)
                statRow(color: Theme.coloredStatDots ? .green : .secondary, label: "Completed", value: completed)
                statRow(color: .secondary, label: "Deleted", value: deleted)
                Divider()
                statRow(color: .secondary, label: "Total", value: active + completed + deleted, bold: true)
            }

            section("Actions") {
                VStack(spacing: 0) {
                    ActionRow(icon: "checkmark.circle", title: "Clear Completed", count: completed) {
                        store.clearCompleted()
                    }
                    ActionRow(icon: "tray", title: "Clear All Tasks", count: active + completed) {
                        store.clearAll()
                    }
                    ActionRow(icon: "xmark.bin", title: "Empty Deleted", count: deleted) {
                        store.emptyDeleted()
                    }
                }
                // Rows carry their own 8pt padding (for the hover highlight);
                // pull them out so their text aligns with the headings.
                .padding(.horizontal, -8)
                Text("Clearing moves tasks to History → Deleted. Emptying Deleted erases them permanently.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)  // wrap, never truncate
                Divider()
                    .padding(.top, 4)
            }

            section("General") {
                Toggle("Launch at login", isOn: Binding(
                    get: { loginItem.isEnabled },
                    set: { loginItem.setEnabled($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                if loginItem.needsApproval {
                    Button("Approve in System Settings…") { loginItem.openSystemSettings() }
                        .buttonStyle(.link)
                        .font(.caption)
                }
            }

            VStack(spacing: 4) {
                Text("GoTodo").font(.system(size: 13, weight: .semibold))
                Text("Version \(Self.version)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Quit GoTodo") { NSApp.terminate(nil) }
                    .buttonStyle(.link)
                    .font(.caption)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Building blocks

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            content()
        }
    }

    private func statRow(color: Color, label: String, value: Int, bold: Bool = false) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
            Spacer()
            Text("\(value)").monospacedDigit()
        }
        .fontWeight(bold ? .semibold : .regular)
    }


    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }
}

/// A menu-item-style action: grey icon, title, count; soft highlight on
/// hover; greyed out when there's nothing to act on. No alarm colours:
/// everything here can be undone from the bottom bar.
private struct ActionRow: View {
    let icon: String
    let title: String
    let count: Int
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                Text(title)
                Spacer()
                Text("\(count)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(hovered && count > 0 ? 0.07 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .disabled(count == 0)
        .opacity(count == 0 ? 0.4 : 1)
    }
}
