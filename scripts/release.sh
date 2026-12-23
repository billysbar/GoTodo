#!/usr/bin/env bash
# Build an ad-hoc signed, universal GoTodo release zip in dist/, plus the
# Homebrew cask (dist/gotodo.rb) that installs it.
#
# Usage: scripts/release.sh [--skip-tests]
#
# Requires a clean tracked tree with HEAD tagged v<MARKETING_VERSION>.
# This does not publish anything; it prints the commands to publish the
# release once you've tested the zip, then to update the Homebrew tap.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

RUN_TESTS=1
for arg in "$@"; do
  case "$arg" in
    --skip-tests) RUN_TESTS=0 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

die() { echo "error: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }

command -v xcodebuild >/dev/null || die "xcodebuild not found (install Xcode)."
command -v xcodegen  >/dev/null || die "xcodegen not found (brew install xcodegen)."

VERSION="$(sed -n 's/^ *MARKETING_VERSION: *"\(.*\)"/\1/p' project.yml | head -1)"
[[ -n "$VERSION" ]] || die "couldn't read MARKETING_VERSION from project.yml."
TAG="v$VERSION"

git diff --quiet HEAD || die "tracked files have uncommitted changes; commit first."
[[ "$(git rev-parse -q --verify "refs/tags/$TAG^{commit}" || true)" == "$(git rev-parse HEAD)" ]] \
  || die "HEAD isn't tagged $TAG. Run: git tag $TAG"

BUILT="$REPO_ROOT/build/Build/Products/Release/GoTodo.app"
ZIP="$REPO_ROOT/dist/GoTodo-$VERSION.zip"
CASK="$REPO_ROOT/dist/gotodo.rb"

step "Generating Xcode project"
xcodegen generate --quiet

if [[ $RUN_TESTS -eq 1 ]]; then
  step "Running tests"
  xcodebuild -scheme GoTodo -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build test -quiet \
    || die "tests failed; nothing built."
fi

step "Building Release (arm64 + x86_64, ad-hoc signed)"
rm -rf "$BUILT"
xcodebuild -scheme GoTodo -configuration Release -destination "generic/platform=macOS" \
  -derivedDataPath build ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build -quiet
[[ -d "$BUILT" ]] || die "build product not found at $BUILT"

step "Verifying"
codesign --verify --deep --strict "$BUILT" || die "built app failed signature verification."
archs="$(lipo -archs "$BUILT/Contents/MacOS/GoTodo")"
[[ "$archs" == *arm64* && "$archs" == *x86_64* ]] || die "expected a universal binary, got: $archs"
built_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$BUILT/Contents/Info.plist")"
[[ "$built_version" == "$VERSION" ]] || die "app reports version $built_version, expected $VERSION."
echo "Version $built_version, architectures: $archs"

step "Packaging"
mkdir -p dist
rm -f "$ZIP" "$ZIP.sha256" "$CASK"
ditto -c -k --keepParent "$BUILT" "$ZIP"
(cd dist && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")
cat "$ZIP.sha256"
SHA256="$(cut -d' ' -f1 "$ZIP.sha256")"
[[ "$SHA256" =~ ^[0-9a-f]{64}$ ]] || die "couldn't read the SHA-256 from $ZIP.sha256."

step "Writing Homebrew cask"
# #{version} and {{appdir}} are expanded by Homebrew, not by this script.
cat > "$CASK" <<CASK
cask "gotodo" do
  version "$VERSION"
  sha256 "$SHA256"

  url "https://github.com/billysbar/GoTodo/releases/download/v#{version}/GoTodo-#{version}.zip"
  name "GoTodo"
  desc "Small to-do list for the menu bar"
  homepage "https://github.com/billysbar/GoTodo"

  depends_on macos: :sequoia

  app "GoTodo.app"

  # The app is ad-hoc signed and not notarised, so macOS would block it.
  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{appdir}}/GoTodo.app"]
  end

  uninstall quit: "dev.gotodo.GoTodo"

  zap trash: "~/Library/Application Support/GoTodo"
end
CASK
echo "$CASK"

cat <<MSG

Built $ZIP
and   $CASK

Before publishing, test it as a user would: copy the zip to another Mac (or
download it from a draft release), unzip, move to /Applications, and follow
the README's install steps. A downloaded file carries the quarantine flag; a
locally built one doesn't.

Then publish (after pushing the tag):
  git push origin $TAG
  gh release create $TAG "$ZIP" "$ZIP.sha256" --title "GoTodo $VERSION" --notes-file <notes.md> --draft

Then publish the draft on GitHub. Only after that, update the Homebrew tap
(the cask's download link doesn't work while the release is a draft):

  # 1. Check the published zip is this one. This must print "OK".
  curl -fsSL "https://github.com/billysbar/GoTodo/releases/download/$TAG/GoTodo-$VERSION.zip" \\
    | shasum -a 256 -c <(echo "$SHA256  -")

  # 2. Copy the cask into a clone of github.com/billysbar/homebrew-tap.
  cd <your homebrew-tap clone>
  git pull --ff-only
  cp "$CASK" Casks/gotodo.rb
  brew style Casks/gotodo.rb

  # 3. Commit and push. The tap is public, so use the noreply address.
  git config user.email 6805060+billysbar@users.noreply.github.com
  git add Casks/gotodo.rb
  git commit -m "Update GoTodo to $VERSION"
  git push origin main

Don't re-run this script after uploading: a rebuilt zip has a different
SHA-256, so the cask would no longer match the published one.
MSG
