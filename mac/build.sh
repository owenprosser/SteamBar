#!/bin/zsh
# Builds SteamBar with xcodebuild and wraps it in build/SteamBar.app (no sandbox, LSUIElement=YES).
#
#   ./build.sh           build build/SteamBar.app (Release)
#   ./build.sh Debug     build a Debug build instead
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

CONFIG="${1:-Release}"
mkdir -p build
LOG=build/xcodebuild.log
if ! xcodebuild -scheme SteamBar -configuration "$CONFIG" -destination 'platform=macOS,arch=arm64' \
     -derivedDataPath build/DerivedData build > "$LOG" 2>&1; then
  grep -E '\.swift:[0-9]+:[0-9]+: error' "$LOG" | sort -u || true
  echo "BUILD FAILED (full log: $LOG)"; exit 1
fi
# Always show warnings; never hide them behind a truncated tail.
grep -E '\.swift:[0-9]+:[0-9]+: warning' "$LOG" | sort -u || true
echo "BUILD SUCCEEDED"

BIN="build/DerivedData/Build/Products/$CONFIG/SteamBar"
APP="build/SteamBar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/SteamBar"
# SwiftPM stamps the binary with its deployment target's SDK, which makes macOS use the legacy
# look. Re-stamp with the real SDK; the deployment target (minos) stays 14.0.
SDKVER="$(xcrun --sdk macosx --show-sdk-version)"
xcrun vtool -set-build-version macos 14.0 "$SDKVER" -replace \
  -output "$APP/Contents/MacOS/SteamBar" "$APP/Contents/MacOS/SteamBar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Sign with NO entitlements file => App Sandbox stays off. Ad-hoc by default; set SIGN_IDENTITY to a
# code-signing certificate's name to keep the same signature across rebuilds, so Keychain
# "Always Allow" sticks instead of prompting after every build.
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Built $APP"
