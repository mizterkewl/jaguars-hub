#!/bin/zsh
# Build Jaguars Team Hub for the App Store and upload it to App Store Connect. Nothing goes live from here:
# the builds show up in App Store Connect, where you pick them and submit for review.
#
#   scripts/appstore.sh          # iPhone/iPad and Mac
#   scripts/appstore.sh ios      # iPhone/iPad only
#   scripts/appstore.sh mac      # Mac only
#
# Before the first run: Xcode > Settings > Accounts, sign in with the Apple ID on the developer account.
set -euo pipefail

TEAM="9SY2F4S2HX"
ROOT="${0:A:h:h}"
WORK="$(mktemp -d -t jaguarshub-appstore)"
trap 'rm -rf "$WORK"' EXIT
WHICH="${1:-both}"
[[ "$WHICH" == (both|ios|mac) ]] || { echo "Usage: scripts/appstore.sh [ios|mac]"; exit 1; }
cd "$ROOT"

cat > "$WORK/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>upload</string>
<key>teamID</key><string>$TEAM</string>
<key>signingStyle</key><string>automatic</string>
<key>manageAppVersionAndBuildNumber</key><true/>
</dict></plist>
PLIST

upload() {   # upload <name> <destination> [extra build settings...]
  local name="$1" dest="$2"; shift 2
  echo "Building for $name..."
  xcodebuild archive -project JaguarsHub.xcodeproj -scheme JaguarsHub -configuration Release \
    -destination "$dest" -archivePath "$WORK/$name.xcarchive" -derivedDataPath "$WORK/dd-$name" \
    -quiet DEVELOPMENT_TEAM="$TEAM" SKIP_INSTALL=NO "$@"
  echo "Uploading $name..."
  xcodebuild -exportArchive -archivePath "$WORK/$name.xcarchive" -exportOptionsPlist "$WORK/export.plist" \
    -exportPath "$WORK/$name" -allowProvisioningUpdates
}

# The archive isn't signed for the store yet: the export step does that. Signing it as a development build
# here would need a registered iPhone on the account.
[[ "$WHICH" == mac ]] || upload ios 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
[[ "$WHICH" == ios ]] || upload mac 'generic/platform=macOS' ONLY_ACTIVE_ARCH=NO ARCHS="arm64 x86_64" \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="-" \
  CODE_SIGN_ENTITLEMENTS=scripts/mac-app-store.entitlements ENABLE_HARDENED_RUNTIME=YES
echo "Uploaded. Apple takes a few minutes to process a build before it shows in App Store Connect."
