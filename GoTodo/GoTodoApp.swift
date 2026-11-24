import SwiftUI

@main
struct GoTodoApp: App {
    @State private var store = TodoStore()
    @State private var loginItem = LoginItem()

    init() {
        // AppKit's default tooltip delay (~1.5 s) made full titles on hover
        // feel missing. Registered (not persisted) and app-local, so it only
        // affects GoTodo.
        UserDefaults.standard.register(defaults: ["NSInitialToolTipDelay": Theme.tooltipDelayMilliseconds])
    }

    var body: some Scene {
        MenuBarExtra("GoTodo", systemImage: "checklist") {
            PopoverView(store: store, loginItem: loginItem)
        }
        .menuBarExtraStyle(.window)
    }
}
