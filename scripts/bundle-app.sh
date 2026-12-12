#!/usr/bin/env bash
# Builds MeetApp and wraps it in build/Earshot.app, signed so macOS keeps its permissions across rebuilds.
# Override the signing identity with SIGN_IDENTITY="..."; falls back to ad-hoc ("-") if none is found.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product MeetApp
BIN_DIR="$(swift build -c release --show-bin-path)"

APP="build/Earshot.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/MeetApp" "$APP/Contents/MacOS/Meet"
cp Support/Info.plist "$APP/Contents/Info.plist"
cp Support/Brand/Earshot.icns "$APP/Contents/Resources/Earshot.icns"
cp Support/Brand/EarshotMenuBarTemplate.png Support/Brand/EarshotMenuBarTemplate@2x.png "$APP/Contents/Resources/"
# FluidAudio's only resource bundle is for text-to-speech, which Earshot doesn't use, so none are copied.

IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ { print $2; exit }')}"
codesign --force --sign "${IDENTITY:--}" "$APP"
codesign --verify --verbose=1 "$APP"

echo "Built $APP (signed with: ${IDENTITY:-ad-hoc})"
