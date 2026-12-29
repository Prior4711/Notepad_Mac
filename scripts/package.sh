#!/bin/zsh
# Phase 3 release packaging for Notepad++.
# Builds the app, signs it, optionally notarizes it, and creates ZIP + DMG + SHA256.
#
# Environment variables:
#   CODESIGN_IDENTITY   Developer ID Application identity for real signing.
#                       If unset, the app is ad-hoc signed (local use only).
#   NOTARY_PROFILE      Keychain profile created with `xcrun notarytool store-credentials`.
#                       Requires CODESIGN_IDENTITY. Submits, waits and staples the ticket.
#   SKIP_BUILD=1        Reuse the existing build/Notepad++.app.
set -euo pipefail

ROOT="${0:A:h:h}"
BUILD="$ROOT/build"
APP="$BUILD/Notepad++.app"
APP_NAME="Notepad++.app"
INFO="$ROOT/app/Info.plist"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$INFO")
DIST="$ROOT/dist"

if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
  "$ROOT/scripts/build.sh"
fi

rm -rf "$DIST"
mkdir -p "$DIST"
STAGE="$DIST/.stage"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/$APP_NAME"

echo "==> Signing $VERSION"
if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
  codesign --force --deep --options runtime --timestamp \
    --sign "$CODESIGN_IDENTITY" "$STAGE/$APP_NAME"
else
  codesign --force --deep --sign - "$STAGE/$APP_NAME" >/dev/null 2>&1
fi

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  if [[ -z "${CODESIGN_IDENTITY:-}" ]]; then
    echo "NOTARY_PROFILE requires CODESIGN_IDENTITY (Developer ID Application)." >&2
    exit 1
  fi
  echo "==> Notarizing"
  NOTARY_ZIP="$DIST/.notarize.zip"
  ditto -c -k --keepParent "$STAGE/$APP_NAME" "$NOTARY_ZIP"
  xcrun notarytool submit "$NOTARY_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$STAGE/$APP_NAME"
  xcrun stapler validate "$STAGE/$APP_NAME"
  rm -f "$NOTARY_ZIP"
fi

ZIP="$DIST/Notepad++-$VERSION.zip"
echo "==> Creating $(basename "$ZIP")"
ditto -c -k --keepParent "$STAGE/$APP_NAME" "$ZIP"

DMG="$DIST/Notepad++-$VERSION.dmg"
echo "==> Creating $(basename "$DMG")"
DMG_STAGE="$DIST/.dmg-stage"
mkdir -p "$DMG_STAGE"
cp -R "$STAGE/$APP_NAME" "$DMG_STAGE/$APP_NAME"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create -volname "Notepad++ $VERSION" -srcfolder "$DMG_STAGE" \
  -ov -format UDZO "$DMG" >/dev/null
rm -rf "$DMG_STAGE" "$STAGE"

( cd "$DIST" && shasum -a 256 "Notepad++-$VERSION.zip" "Notepad++-$VERSION.dmg" > SHA256SUMS.txt )

echo "PACKAGED Notepad++-$VERSION ($ZIP, $DMG)"
