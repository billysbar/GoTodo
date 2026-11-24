#!/usr/bin/env bash
# Build GoTodo (Release) and install it to /Applications, replacing any
# previous copy. Safe to re-run; this is also how you update.
#
# Usage: scripts/install.sh [--skip-tests]
set -euo pipefail

BUNDLE_ID="dev.gotodo.GoTodo"
DEST="/Applications/GoTodo.app"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILT="$REPO_ROOT/build/Build/Products/Release/GoTodo.app"
STAGED="/Applications/.GoTodo.app.installing"

RUN_TESTS=1
for arg in "$@"; do
  case "$arg" in
    --skip-tests) RUN_TESTS=0 ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

die() { echo "error: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }

command -v xcodebuild >/dev/null || die "xcodebuild not found (install Xcode)."
command -v xcodegen  >/dev/null || die "xcodegen not found (brew install xcodegen)."

cd "$REPO_ROOT"

step "Generating Xcode project"
xcodegen generate --quiet

if [[ $RUN_TESTS -eq 1 ]]; then
  step "Running tests"
  xcodebuild -scheme GoTodo -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build test -quiet \
    || die "tests failed; nothing installed."
fi

step "Building Release"
xcodebuild -scheme GoTodo -configuration Release -destination "platform=macOS,arch=$(uname -m)" \
  -derivedDataPath build build -quiet
[[ -d "$BUILT" ]] || die "build product not found at $BUILT"
codesign --verify --deep --strict "$BUILT" || die "built app failed signature verification."

# Refuse to replace anything at $DEST that isn't GoTodo.
if [[ -e "$DEST" ]]; then
  existing_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$DEST/Contents/Info.plist" 2>/dev/null || true)"
  [[ "$existing_id" == "$BUNDLE_ID" ]] || die "$DEST exists but isn't GoTodo (bundle id: '${existing_id:-unknown}'); not touching it."
fi

step "Quitting running GoTodo (if any)"
osascript -e "quit app id \"$BUNDLE_ID\"" >/dev/null 2>&1 || true
for _ in {1..20}; do pgrep -x GoTodo >/dev/null || break; sleep 0.25; done
pgrep -x GoTodo >/dev/null && die "GoTodo is still running; quit it and re-run."

step "Installing to $DEST"
# Stage next to the destination, then swap, so a failed copy never leaves
# you without an app.
rm -rf "$STAGED"
ditto "$BUILT" "$STAGED"
codesign --verify --deep --strict "$STAGED" || { rm -rf "$STAGED"; die "copied app failed verification."; }
rm -rf "$DEST"
mv "$STAGED" "$DEST"

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$DEST/Contents/Info.plist")"
step "Launching GoTodo $version"
# Launch Services can briefly refuse (error -600) right after the old
# copy quits; retry for a few seconds.
for attempt in {1..10}; do
  open "$DEST" 2>/dev/null && break
  [[ $attempt -eq 10 ]] && die "installed, but couldn't launch; open $DEST manually."
  sleep 0.5
done
echo "Installed $DEST ($version). Look for the checklist icon in the menu bar."
