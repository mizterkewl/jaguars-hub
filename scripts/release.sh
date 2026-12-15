#!/bin/zsh
# Release Jaguars Hub: one build, installed on this Mac AND published on GitHub, with the same version.
#
#   scripts/release.sh 3.1.0 "What changed in this version"
#   scripts/release.sh --install-only      # put the latest GitHub release on this Mac
#
# Steps: bump version and build number, build a universal (Apple Silicon + Intel) app, zip it,
# install that same zip to /Applications, commit, tag vX.Y.Z, push, create the GitHub release,
# then delete the build and temp files.
set -euo pipefail

REPO="mizterkewl/jaguars-hub"
APP_NAME="Jaguars Hub"
ROOT="${0:A:h:h}"
PBX="$ROOT/JaguarsHub.xcodeproj/project.pbxproj"
WORK="$(mktemp -d -t jaguarshub-release)"
trap 'rm -rf "$WORK"' EXIT

install_zip() {   # install_zip <zip>: replace the app in /Applications with the one in the zip
  ditto -x -k "$1" "$WORK/unzipped"
  codesign --verify "$WORK/unzipped/$APP_NAME.app"
  osascript -e "quit app \"$APP_NAME\"" >/dev/null 2>&1 || true
  sleep 1
  rm -rf "/Applications/$APP_NAME.app"
  ditto "$WORK/unzipped/$APP_NAME.app" "/Applications/$APP_NAME.app"
  echo "Installed $(defaults read "/Applications/$APP_NAME.app/Contents/Info.plist" CFBundleShortVersionString) in /Applications"
}

if [[ "${1:-}" == "--install-only" ]]; then
  gh release download --repo "$REPO" --pattern '*.zip' --dir "$WORK"
  install_zip "$WORK"/*.zip
  open "/Applications/$APP_NAME.app"
  exit 0
fi

VERSION="${1:?Usage: scripts/release.sh <version, e.g. 3.1.0> \"<release notes>\"}"
NOTES="${2:?Add release notes in quotes}"
[[ "$VERSION" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || { echo "Version must look like 3.1.0"; exit 1; }
cd "$ROOT"
git diff --quiet HEAD -- . ':!JaguarsHub.xcodeproj/project.pbxproj' || { echo "Commit your changes first (git status)."; exit 1; }
git rev-parse "v$VERSION" >/dev/null 2>&1 && { echo "v$VERSION already exists. Pick a higher version."; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "Sign in first: gh auth login"; exit 1; }

# 1. Version and build number
BUILD=$(( $(grep -m1 -o 'CURRENT_PROJECT_VERSION = [0-9]*' "$PBX" | grep -o '[0-9]*$') + 1 ))
sed -i '' -E "s/MARKETING_VERSION = [0-9.]+;/MARKETING_VERSION = $VERSION;/g; s/CURRENT_PROJECT_VERSION = [0-9]+;/CURRENT_PROJECT_VERSION = $BUILD;/g" "$PBX"
echo "Version $VERSION (build $BUILD)"

# 2. Universal build and zip
xcodebuild -project JaguarsHub.xcodeproj -scheme JaguarsHub -configuration Release \
  -derivedDataPath "$WORK/dd" ONLY_ACTIVE_ARCH=NO ARCHS="arm64 x86_64" build -quiet
ZIP="$WORK/Jaguars-Hub-$VERSION-mac.zip"
ditto -c -k --sequesterRsrc --keepParent "$WORK/dd/Build/Products/Release/$APP_NAME.app" "$ZIP"

# 3. This Mac gets the exact zip that goes on GitHub
install_zip "$ZIP"

# 4. Commit, tag, push, release
git add -A
git commit -q -m "Release $VERSION" -m "$NOTES"
git tag "v$VERSION"
git push -q origin main "v$VERSION"
gh release create "v$VERSION" "$ZIP" --repo "$REPO" --title "$APP_NAME $VERSION" --notes "$NOTES

### Install
Download the zip below, open it and drag **$APP_NAME.app** into **Applications**. The first time only, right-click the app, choose **Open**, then **Open** again."

open "/Applications/$APP_NAME.app"
echo "Done: $VERSION is on this Mac and at https://github.com/$REPO/releases/tag/v$VERSION"
