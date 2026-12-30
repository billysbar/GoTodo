# GoTodo

A small, fast to-do list that lives in the macOS menu bar. Click the checklist icon, type a task, press Enter. There's no Dock icon and no window to manage.

GoTodo is a native SwiftUI app. It was built as a stable, minimal alternative to heavier menu bar to-do apps.

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/todo.png" width="300" alt="Todo tab: open tasks with note previews; hovering a truncated title shows it in full"><br><b>Todo</b> · full title and added date on hover</td>
    <td align="center"><img src="docs/screenshots/todo-reorder.png" width="300" alt="Todo tab: hover grip with the hint Drag to reorder, double-click a title to rename"><br><b>Todo</b> · drag to reorder</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/history.png" width="300" alt="History tab: search, All/Done/Deleted filter, grouped by day; hovering a task shows when it was added and done"><br><b>History</b> · timeline on hover</td>
    <td align="center"><img src="docs/screenshots/settings.png" width="300" alt="Settings tab: statistics, clear actions, launch at login"><br><b>Settings</b></td>
  </tr>
</table>

## Features

- **Todo:** add a task with Enter or **+**. Tick it off, double-click to rename, and drag any row to reorder (the ≡ grip that appears at the left of a row on hover is the hint). Hover a title to see it in full, with when it was added.
- **Notes:** add a free-form note to any task with 💬. The first line shows under the title. In the editor, ⌘↩ saves and Esc cancels.
- **History:** search finished and deleted tasks (titles and notes), filter by All / Done / Deleted, grouped by day. Hover a row to see when it was added, completed and deleted. ↶ moves a task back to Todo.
- **Safe deletes:** deleting or clearing moves tasks to History → Deleted. For a few seconds afterwards, the bottom bar offers **Undo** (also ⌘Z).
- **Erasing:** only **Erase** (on a deleted task) and **Empty Deleted** remove data permanently.
- **Settings:** statistics, the clear and empty actions, and Launch at login.

## Requirements

- macOS 15 or later
- To build it: Xcode (tested with 27.1) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

## Install

### With Homebrew

```sh
brew install --cask billysbar/tap/gotodo
```

Then open GoTodo from `/Applications`. GoTodo isn't signed with a paid Apple Developer ID, so macOS would normally block it. The [cask](https://github.com/billysbar/homebrew-tap/blob/main/Casks/gotodo.rb) checks the download's SHA-256, then clears the quarantine flag from GoTodo.app (and nothing else) so that it opens.

**Already installed GoTodo another way?** Homebrew won't replace that copy. Quit GoTodo, move `/Applications/GoTodo.app` to the Trash, then install. Your list is stored separately and isn't affected.

**Update:**

```sh
brew update
brew upgrade --cask gotodo
```

After an update you may need to switch **Launch at login** off and on in GoTodo → Settings, because the app's signature changes with each version.

**Uninstall:** switch off **Launch at login** first, then:

```sh
brew uninstall --cask gotodo         # quits and removes the app, keeps your list
brew uninstall --zap --cask gotodo   # also moves your list and history to the Trash
```

### Manually

Download `GoTodo-<version>.zip` from the [latest release](https://github.com/billysbar/GoTodo/releases/latest), and check it against the `.sha256` file if you like (`shasum -a 256 -c GoTodo-<version>.zip.sha256`). Safari unzips downloads automatically and moves the zip to the Trash, so the check needs the zip: restore it from the Trash, or turn off Safari → Settings → General → "Open 'safe' files after downloading" before downloading. Unzip it and drag **GoTodo** into `/Applications`.

GoTodo isn't signed with a paid Apple Developer ID, so macOS blocks it the first time. Either:

- Open it once (double-click, or right-click → Open). When macOS refuses, go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**; or
- run `xattr -dr com.apple.quarantine /Applications/GoTodo.app` in Terminal, then open it.

Because the signature is ad-hoc, it changes with each version. After an update you may need to switch **Launch at login** off and on. The app has no network access, and the source here is what's built. GoTodo doesn't update itself; to update a manual install, quit GoTodo, download the new release and replace the app. To uninstall, switch off **Launch at login**, quit GoTodo and move it to the Trash; your list stays in `~/Library/Application Support/GoTodo` until you delete that folder. Prefer to build it yourself? Use the section below.

## Install or update (from source)

```sh
scripts/install.sh            # test, build Release, install to /Applications, launch
scripts/install.sh --skip-tests
```

Use this or Homebrew, not both: they install to the same place. Re-run the script to update. It quits the running copy and replaces `/Applications/GoTodo.app` safely: it stages the new copy and only swaps once it has verified it. It refuses to touch anything at that path that isn't GoTodo.

**Launch at login:** turn it on in GoTodo → Settings, from the `/Applications` copy. Don't turn it on from a development build in `build/`; that registers a path that changes on every rebuild.

If `xcodebuild` fails with *"A required plugin failed to load"*, run `sudo xcodebuild -runFirstLaunch` once in Terminal.

## Releasing

`scripts/release.sh` builds the universal, ad-hoc signed `dist/GoTodo-<version>.zip` and its SHA-256, and writes the matching Homebrew cask to `dist/gotodo.rb`. It needs a clean tree and HEAD tagged `v<MARKETING_VERSION>`. It publishes nothing: it prints the `gh release create` command (as a draft), then the steps to copy the cask to [billysbar/homebrew-tap](https://github.com/billysbar/homebrew-tap) once the release is published.

## Development

```sh
xcodegen generate                       # creates GoTodo.xcodeproj (gitignored)
open GoTodo.xcodeproj                   # then ⌘R to run, ⌘U to test
# or from the command line:
xcodebuild -scheme GoTodo -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build test
```

Edit `project.yml`, never the generated `.xcodeproj` or `GoTodo/Info.plist`.

```
GoTodo/
  GoTodoApp.swift        app entry: MenuBarExtra
  LoginItem.swift        launch at login (SMAppService)
  Model/                 TodoItem, TodoPersistence, TodoStore (pure logic, no SwiftUI)
  Views/                 popover, Todo / History / Settings tabs, Theme
GoTodoTests/             Swift Testing; compiles Model/ directly, no app host
scripts/install.sh       build + install
scripts/release.sh       universal ad-hoc signed zip, SHA-256 and Homebrew cask in dist/
scripts/make-icon.swift  draws the app icon (original artwork, no SF Symbols)
```

The app icon lives in `GoTodo/Assets.xcassets/AppIcon.appiconset` and is generated by script. To change it, edit the colours or shapes in `scripts/make-icon.swift`, run `swift scripts/make-icon.swift`, then `scripts/install.sh`.

### Tweaking the look

`GoTodo/Views/Theme.swift` holds the style switches and values:
- whether the stat dots and History icons are coloured or grey
- the selected-tab colour
- the **+** button green
- the note-icon strength
- the hover red for remove actions
- whether Todo row actions only appear on hover

Change a value and rebuild.

## Data and privacy

- Tasks are stored locally in `~/Library/Application Support/GoTodo/todos.json`. Nothing leaves your Mac: there's no network access, sync or analytics.
- Debug builds (run from Xcode) use `todos-debug.json` in the same folder, so a development build can't touch your real list.
- Writes are atomic. If the file is ever corrupt, it's moved aside as `todos.corrupt-<timestamp>.json` and GoTodo starts empty rather than overwriting it. If the file exists but can't be read, GoTodo won't save at all until that's fixed.
- **Deleted is not erased.** Deleted tasks stay in the file until you Erase them or Empty Deleted. Even after erasing, older copies can survive in Time Machine or other backups. Avoid putting secrets in tasks or notes.

### Start fresh

To wipe everything (open, done and deleted tasks), quit GoTodo first so it can't write the list back, then delete the file and relaunch:

```sh
osascript -e 'quit app id "dev.gotodo.GoTodo"'
rm ~/Library/Application\ Support/GoTodo/todos.json
open /Applications/GoTodo.app
```

GoTodo starts with an empty list when the file is missing. If `open` fails with error -600, GoTodo was still quitting; wait a second and run it again. To keep a copy, move the file somewhere else instead of deleting it.

## License

[MIT](LICENSE) © 2026 Alan Dodson.

---

<h3 align="center">More apps by the same developer</h3>

<div align="center">

| App | What it is |
| :-- | :-- |
| ✅ **GoTodo** *(this app)* | A fast to-do list in the macOS menu bar · open source |
| 🔔 [**GoMeet**](https://github.com/billysbar/GoMeet) | Today's meetings in the menu bar, with alerts before each one · open source |
| 📸 [**GoPhotoSort**](https://github.com/billysbar/GoPhotoSort) | A command-line tool that sorts photos and videos into folders by location and date · open source |
| 🔖 [**GoLLuM**](https://github.com/billysbar/GoLLuM) | A terminal tool that shows which Claude Code and Copilot CLI sessions need you, and where you were in each · open source |
| 🚦 [**GoNoGo**](https://usegonogo.com/) | A free Chrome and Edge extension that flags hotel listings that allow pets · closed source |

</div>
