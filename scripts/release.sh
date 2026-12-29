#!/bin/zsh
# Release Jaguars Team Hub: one build, installed on this Mac AND published on GitHub, with the same version.
#
#   scripts/release.sh 3.1.0 "What changed in this version"
#   scripts/release.sh --install-only      # put the latest GitHub release on this Mac
#
# Steps: bump version and build number, build a universal (Apple Silicon + Intel) Mac app and an
# iPhone/iPad app (.ipa), install the Mac zip to /Applications, commit, tag vX.Y.Z, push, create the
# GitHub release with both downloads, then delete the build and temp files. Steps that need the internet
# are tried up to 5 times. The release stays a hidden draft until both downloads are uploaded.
set -euo pipefail

REPO="mizterkewl/jaguars-hub"
APP_NAME="Jaguars Team Hub"
OLD_NAME="Jaguars Hub"   # its name up to 3.18.0
ROOT="${0:A:h:h}"
PBX="$ROOT/JaguarsHub.xcodeproj/project.pbxproj"
WORK="$(mktemp -d -t jaguarshub-release)"
trap 'rm -rf "$WORK"' EXIT

# --- publishing ---
retry() {   # retry <command...>: up to 5 tries, waiting a little longer after each failure
  local n
  for n in 1 2 3 4 5; do
    "$@" && return 0
    (( n < 5 )) || break
    echo "Try $n of 5 failed. Trying again in $(( n * 10 )) seconds."
    sleep $(( n * 10 ))
  done
  echo "Still failing after 5 tries: $1 $2 $3"
  return 1
}

create_draft() {   # create_draft <tag> <title> <notes>: does nothing if an earlier try already made it
  gh release view "$1" --repo "$REPO" >/dev/null 2>&1 ||
    gh release create "$1" --repo "$REPO" --verify-tag --draft --title "$2" --notes "$3"
}

publish_release() {   # publish_release <tag> <title> <notes> <file...>
  local tag="$1" title="$2" notes="$3" f
  shift 3
  retry create_draft "$tag" "$title" "$notes" || return 1
  for f in "$@"; do   # one at a time: a slow connection times out less often
    retry gh release upload "$tag" "$f" --repo "$REPO" --clobber || return 1
  done
  retry gh release edit "$tag" --repo "$REPO" --draft=false --latest || return 1
}
# --- end publishing ---

install_zip() {   # install_zip <zip>: replace the app in /Applications with the one in the zip
  ditto -x -k "$1" "$WORK/unzipped"
  codesign --verify "$WORK/unzipped/$APP_NAME.app"
  osascript -e 'quit app id "com.jaguarshq.teamhub"' >/dev/null 2>&1 || true
  sleep 1
  rm -rf "/Applications/$APP_NAME.app"
  ditto "$WORK/unzipped/$APP_NAME.app" "/Applications/$APP_NAME.app"
  rm -rf "/Applications/$OLD_NAME.app"   # don't leave a second copy under the old name
  # Replacing the app in place leaves macOS showing a stale (blank) cached icon; re-register it
  # and restart the Dock so Finder and the Dock pick up the icon of the new copy.
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f -R -trusted "/Applications/$APP_NAME.app" || true
  killall Dock >/dev/null 2>&1 || true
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

# 2. Universal Mac build and zip
xcodebuild -project JaguarsHub.xcodeproj -scheme JaguarsHub -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath "$WORK/dd" ONLY_ACTIVE_ARCH=NO ARCHS="arm64 x86_64" build -quiet
ZIP="$WORK/Jaguars-Team-Hub-$VERSION-mac.zip"
ditto -c -k --sequesterRsrc --keepParent "$WORK/dd/Build/Products/Release/$APP_NAME.app" "$ZIP"

# 2b. iPhone/iPad build, packed as an unsigned .ipa (a sideloading tool signs it with your Apple ID)
xcodebuild -project JaguarsHub.xcodeproj -scheme JaguarsHub -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$WORK/dd" CODE_SIGNING_ALLOWED=NO build -quiet
mkdir -p "$WORK/ipa/Payload"
ditto "$WORK/dd/Build/Products/Release-iphoneos/$APP_NAME.app" "$WORK/ipa/Payload/$APP_NAME.app"
IPA="$WORK/Jaguars-Team-Hub-$VERSION-ios.ipa"
(cd "$WORK/ipa" && zip -qry "$IPA" Payload)

# 3. This Mac gets the exact zip that goes on GitHub
install_zip "$ZIP"

# 4. Commit, tag, push, release
git add -A
git commit -q -m "Release $VERSION" -m "$NOTES"
git tag "v$VERSION"
RELEASE_NOTES="$NOTES

### Install on a Mac
Download **Jaguars-Team-Hub-$VERSION-mac.zip**, open it and drag **$APP_NAME.app** into **Applications**. The first time only, right-click the app, choose **Open**, then **Open** again.

### Install on iPhone or iPad
Download **Jaguars-Team-Hub-$VERSION-ios.ipa** and install it with a sideloading tool such as [Sideloadly](https://sideloadly.io) or [AltStore](https://altstore.io), signing in with your own Apple ID. With a free Apple ID the app must be refreshed every 7 days. Needs iOS/iPadOS 18 or later."

if ! { retry git push -q origin main "v$VERSION" && publish_release "v$VERSION" "$APP_NAME $VERSION" "$RELEASE_NOTES" "$ZIP" "$IPA"; }; then
  # Keep the two downloads so the release can be finished without building again.
  KEEP="$HOME/Downloads/Jaguars-Team-Hub-$VERSION-unpublished"
  mkdir -p "$KEEP" && cp "$ZIP" "$IPA" "$KEEP/"
  open "/Applications/$APP_NAME.app"
  echo "NOT PUBLISHED: $VERSION is on this Mac, but not released on GitHub. The downloads are in $KEEP"
  exit 1
fi

open "/Applications/$APP_NAME.app"
echo "Done: $VERSION is on this Mac and at https://github.com/$REPO/releases/tag/v$VERSION"
