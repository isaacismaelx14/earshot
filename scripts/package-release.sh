#!/usr/bin/env bash
# Packages build/Earshot.app and the meet CLI into dist/ for a GitHub release.
# Usage: VERSION=1.2.3 ./scripts/package-release.sh   (run after bundle-app.sh)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:?Set VERSION, e.g. VERSION=0.1.0}"
APP="build/Earshot.app"
DIST="dist"
rm -rf "$DIST"
mkdir -p "$DIST"

# Disk image with an Applications shortcut, for drag-to-install.
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Earshot $VERSION" -srcfolder "$STAGE" -ov -format UDZO \
  "$DIST/Earshot-$VERSION.dmg" >/dev/null
rm -rf "$STAGE"

# Zip of the app, for people who prefer it or for scripted installs.
ditto -c -k --keepParent "$APP" "$DIST/Earshot-$VERSION.zip"

# The command line tool on its own.
swift build -c release --product meet
BIN_DIR="$(swift build -c release --show-bin-path)"
CLI_STAGE="$(mktemp -d)"
cp "$BIN_DIR/meet" "$CLI_STAGE/meet"
codesign --force --sign "${SIGN_IDENTITY:--}" ${SIGN_KEYCHAIN:+--keychain "$SIGN_KEYCHAIN"} "$CLI_STAGE/meet"
tar -czf "$DIST/meet-$VERSION-macos-arm64.tar.gz" -C "$CLI_STAGE" meet
rm -rf "$CLI_STAGE"

(cd "$DIST" && shasum -a 256 Earshot-* meet-* > SHA256SUMS.txt)
ls -lh "$DIST"
