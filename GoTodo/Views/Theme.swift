import SwiftUI

/// Look-and-feel switches. Each is a single flag so a style experiment can be
/// reverted by flipping it back.
enum Theme {
    /// `false`: all Statistics dots are grey.
    /// `true`: Active blue, Completed green, Deleted/Total grey.
    static let coloredStatDots = true

    /// `true`: custom tab bars (main tabs and History filter) whose selected
    /// segment uses `selectedTabColor`.
    /// `false`: the system segmented control (full-strength blue selection).
    static let neutralTabBar = true

    /// Selected tab fill for the custom tab bars. A softened blue; for the
    /// earlier dark-grey look use `Color.primary.opacity(0.7)`.
    static let selectedTabColor = Color.accentColor.opacity(0.7)

    /// `false`: History is all greys (done ticks, restore arrows, Empty).
    /// `true`: green done ticks, blue restore arrows, red Empty button.
    static let coloredHistory = false

    /// Strength of the blue "has a note" icon on the Todo tab
    /// (1.0 = full accent blue; lower = softer).
    static let noteIconOpacity = 0.55

    /// `true`: on the Todo tab, the 💬 and 🗑 buttons appear only when the
    /// row is hovered (💬 stays visible on tasks that have a note).
    /// `false`: both always visible.
    static let todoActionsOnHover = true

    /// Hover colour for remove actions (trash icons, Clear Done, Empty): a
    /// muted red rather than full system red.
    static let dangerRed = Color(red: 0.78, green: 0.32, blue: 0.29)
    /// Strength of the faint red backing shown behind them on hover.
    static let dangerFillOpacity = 0.12

    /// Opacity of the window-colour layer behind the popover's content.
    /// The glass alone takes on the colour of whatever is behind it (mid-grey
    /// over dark apps), which made text faint. 0 = pure glass; 1 = opaque.
    static let popoverBackingOpacity = 0.55

    /// How long the pointer must rest before a tooltip (e.g. a full task
    /// title) appears. AppKit's default is about 1500.
    static let tooltipDelayMilliseconds = 350

    /// Fill of the round + (add task) button: a deep, saturated green.
    static let addButtonColor = Color(red: 0.10, green: 0.62, blue: 0.26)
    /// How faded the + is while the field is empty (1.0 = not faded).
    static let addButtonIdleOpacity = 0.8

    /// Strength of the "Add a new task…" placeholder (system default is
    /// fainter than this).
    static let addPlaceholderOpacity = 0.6
}

/// Segmented tabs whose selected segment is `Theme.selectedTabColor` with
/// white text. Used when `Theme.neutralTabBar` is on.
struct NeutralSegmentedControl<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    var compact = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let selected = option == selection
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.system(size: compact ? 11 : 13, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.8))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, compact ? 2 : 4)
                        .background(
                            RoundedRectangle(cornerRadius: compact ? 5 : 6)
                                .fill(selected ? Theme.selectedTabColor : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: compact ? 7 : 8).fill(Color.primary.opacity(0.07)))
        .animation(.easeOut(duration: 0.15), value: selection)
    }
}

extension View {
    /// Hover treatment for remove actions: `Theme.dangerRed` icon/text on a
    /// faint red rounded backing. The backing extends `inset` beyond the
    /// content without changing layout.
    func dangerHover(_ hovered: Bool, idle: Color = .secondary, inset: CGFloat = 3) -> some View {
        foregroundStyle(hovered ? Theme.dangerRed : idle)
            .padding(inset)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(Theme.dangerRed.opacity(hovered ? Theme.dangerFillOpacity : 0))
            )
            .padding(-inset)
            .animation(.easeOut(duration: 0.12), value: hovered)
    }
}
