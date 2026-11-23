# gotodo: a small macOS menu bar to-do app

## Context
Hyggetodo keeps crashing and freezing. Memo (github.com/LaluIman/Memo) is close to what's wanted but has too many features. The goal is a small, stable app that lives in the menu bar, using Memo's architecture and a trimmed feature set.

**App type:** a native macOS app built with SwiftUI's `MenuBarExtra`. It is not a web app, because a web app can't put an item in the OS menu bar. gonogo is a Chrome extension, so its popup only lives in the Chrome toolbar. None of its code carries over. Only its working habits do: logic covered by unit tests, a CLAUDE.md for the repo, and keeping features out of scope until they're needed.

Toolchain: Xcode 27.1, Swift 6.4, macOS 27.0.1, XcodeGen 2.48.0.

## Scope for v1
- A menu bar icon (SF Symbol `checklist`) that opens a popover window (`.menuBarExtraStyle(.window)`).
- No Dock icon (`LSUIElement = YES`).
- **Add:** a text field where Enter adds the task and keeps focus in the field. Whitespace is trimmed, and an empty title is rejected.
- **Tick** a task done or not done with a checkbox.
- **Delete** a task with a ✕ button (shown on hover) or the right-click menu. **Clear completed** is a footer button.
- **Inline edit:** double-click a title to rename it. Enter saves, Esc cancels, and an empty title is rejected. Clicking away cancels.
- **Reorder** by dragging (`List` + `.onMove`).
- **Undo (⌘Z)** for every change to the list: add, toggle, rename, move, delete and clear completed. It keeps snapshots of the whole list, up to 20.
- **Launch at login** (`SMAppService.mainApp`) and **Quit**, both in a ⚙︎ menu in the footer.
- Tasks are saved locally and come back after restarting.

Footer: `Undo` · `Clear completed` · spacer · `⚙︎` (Launch at login ✓, Quit).

**Known limitation:** the popover closes when you click outside it. Any unsubmitted add text or unfinished edit is lost. That's acceptable for v1.

Left out on purpose (all available in Memo if wanted later): priorities, due dates, menu bar counter, sounds, icon styles, Sparkle auto-update, feedback/Firebase, and a Settings window.

## Architecture
```
gotodo/
  project.yml                   # XcodeGen spec; generates GoTodo.xcodeproj and GoTodo/Info.plist (both gitignored)
  GoTodo/
    GoTodoApp.swift             # @main; @State store + loginItem; MenuBarExtra scene
    LoginItem.swift             # @MainActor @Observable wrapper over SMAppService.mainApp
    Model/                      # pure logic, also compiled into the test target
      TodoItem.swift
      TodoPersistence.swift
      TodoStore.swift
    Views/
      TodoListView.swift        # add field, List, footer
      TodoRowView.swift         # checkbox, title / inline editor, delete
  GoTodoTests/                  # Swift Testing, no host app
    TodoPersistenceTests.swift
    TodoStoreTests.swift
  CLAUDE.md
```

### Model
- **`TodoItem`:** `Identifiable, Codable, Equatable` with fields `id`, `title`, `isCompleted` and `createdAt`. Its custom `init(from:)` uses `decodeIfPresent` for every field except `id` and `title`, so older saved files still load when fields are added later (Memo's pattern).
- **`TodoPersistence`:** reads and writes `~/Library/Application Support/GoTodo/todos.json`. The location is passed in when it's created, so tests can use a temp directory.
  - `load()` returns one of four results:
    - `.loaded([TodoItem])`
    - `.missing` → empty list, saving stays on. This is the normal first launch.
    - `.quarantined(URL)` → the file couldn't be decoded, so it's renamed `todos.corrupt-<timestamp>.json` and the app starts empty with saving on.
    - `.unreadable(String)` → the file exists but can't be read, for example because of permissions. The app starts empty **with saving turned off**, so it can't overwrite data it couldn't read.
  - `save(_:)`: ISO-8601 dates, pretty-printed with sorted keys, written with `Data.write(options: .atomic)`. It creates the folder if needed.
- **`TodoStore`:** `@MainActor @Observable`. It holds `items` (`private(set)`) and offers `add`, `toggle`, `rename`, `delete`, `move`, `clearCompleted` and `undo`, plus `canUndo`.
  - Every change goes through one private `mutate { }` helper. It snapshots the list for undo (capped at 20), applies the change, then **saves immediately and synchronously**, with no debounce. Changes only happen on discrete events (Enter, a click, a drop), and writing a few KB atomically is trivial.
  - If nothing actually changed (a no-op), no undo entry or save is made, for example a rename to the same title or a move to the same position.
  - `notice: String?` shows a load or save problem in the footer, so a failure can't go unnoticed. Item titles never go into logs.

### Keyboard (⌘Z ownership)
- While a text field has focus (the add field or an inline edit), ⌘Z, ⌘C, ⌘V and ⌘A belong to the text field.
- Otherwise, ⌘Z means store undo. In practice the Undo button's `.keyboardShortcut("z")` is disabled while a text field is focused. Focus is tracked with `@FocusState`.
- These shortcuts usually reach the text field through the app's main menu. An `LSUIElement` app has none visible, so step 1 checks that they work. If they don't, the fallback is to install a hidden Edit menu (`NSApp.mainMenu` with Undo/Cut/Copy/Paste/Select All key equivalents).

### Signing and login items
- Sign with your free Apple ID personal team by setting `DEVELOPMENT_TEAM` in `project.yml`. Ad-hoc signing changes the code signature on every rebuild, which can leave stale or duplicate login items.
- Test launch at login only from a copy in `/Applications`, not from DerivedData.
- `LoginItem` reads its state from `SMAppService.mainApp.status` every time instead of caching it. If the status is `.requiresApproval`, it links to System Settings via `SMAppService.openSystemSettingsLoginItems()`.

## Steps
1. **Spike the risky UI first.** Generate the project and build a `MenuBarExtra` window with the add field and one hard-coded `List` of rows. Check:
   - no Dock icon
   - the add field gets focus when the popover opens (if `@FocusState` doesn't work there, use an `onAppear` + `DispatchQueue.main.async` focus nudge)
   - the List has an explicit height and the popover sizes properly
   - ⌘C/⌘V/⌘A/⌘Z work in the text field (or add the hidden Edit menu)
   - double-click to edit, the hover ✕ and drag to reorder don't interfere on the same row
2. **`TodoItem` and `TodoPersistence` with tests:** a save/load round trip, a missing file giving `.missing` and an empty list, a corrupt file being quarantined, an unreadable file turning saving off, and an old file without `createdAt` still decoding.
3. **`TodoStore` with tests:** add/trim/reject empty, toggle, rename (including no-op and empty), move, clearCompleted, undo after each change, the undo depth cap, and no save while saving is off. The test suite is `@MainActor`.
4. **Real views:** connect the spike to the store, add the footer, and wire up the keyboard rules.
5. **`LoginItem`:** set the team ID, then test by hand from `/Applications`.
6. **CLAUDE.md:** build/test commands, the architecture notes above, and the out-of-scope list.

(Per your global rules, git add/commit stays with you.)

## Verification
- `xcodebuild -scheme GoTodo -destination 'platform=macOS' test` passes.
- In the running app: the menu bar icon appears and there's no Dock icon. Add, tick, rename (Enter saves, Esc cancels), reorder, delete and clear completed all work, and ⌘Z undoes each one. ⌘Z inside the add field undoes typing, not the list.
- Quit and relaunch: the list is restored, and `todos.json` is valid JSON.
- Corrupt the JSON by hand and relaunch: the app starts empty and the `.corrupt-*` file exists. `chmod 000` the file and relaunch: the footer shows a warning and the file is left untouched.
- Copy the app to `/Applications` and turn on Launch at login: GoTodo appears in System Settings → Login Items once (no duplicates) and starts after logging out and back in.
