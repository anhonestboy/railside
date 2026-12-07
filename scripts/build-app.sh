#!/usr/bin/env bash
# Builds Railside.app (+ the `railside` CLI inside it) and a zip ready for a GitHub release.
#
#   scripts/build-app.sh                  # local build, ad-hoc signed, host arch
#   UNIVERSAL=1 scripts/build-app.sh      # arm64 + x86_64
#   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" \
#   NOTARY_PROFILE=railside scripts/build-app.sh   # signed + notarized (release)
#   SWIFTPM_FLAGS=--disable-sandbox NO_ZIP=1 scripts/build-app.sh   # used by the Homebrew formula
#
# NOTARY_PROFILE is a keychain profile created once with:
#   xcrun notarytool store-credentials railside --apple-id … --team-id … --password <app-specific>
set -euo pipefail

cd "$(dirname "$0")/.."
VERSION="${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}"
VERSION="${VERSION:-0.1.0}"
BUILD="${BUILD:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
DIST="dist"
APP="$DIST/Railside.app"

ARCH_FLAGS=()
if [[ "${UNIVERSAL:-0}" == "1" ]]; then ARCH_FLAGS=(--arch arm64 --arch x86_64); fi
# Extra SwiftPM flags, e.g. --disable-sandbox inside Homebrew's own build sandbox.
read -r -a EXTRA_FLAGS <<< "${SWIFTPM_FLAGS:-}"
ARCH_FLAGS+=(${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"})

echo "▸ Building Railside $VERSION ($BUILD)"
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --product Railside
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --product railside-cli
BIN_DIR="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources"
cp "$BIN_DIR/Railside" "$APP/Contents/MacOS/Railside"
# Helpers/, not MacOS/: APFS is case-insensitive and "railside" would overwrite "Railside".
cp "$BIN_DIR/railside-cli" "$APP/Contents/Helpers/railside"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "$APP/Contents/Info.plist"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
# Sparkle (in-app updates of the DMG/zip build). Absent in Homebrew builds (RAILSIDE_NO_SPARKLE=1).
if [[ -d "$BIN_DIR/Sparkle.framework" ]]; then
  mkdir -p "$APP/Contents/Frameworks"
  ditto "$BIN_DIR/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
fi
# Translations (English is the source language and needs no .lproj).
for lproj in Resources/*.lproj; do
  [[ -d "$lproj" ]] && cp -R "$lproj" "$APP/Contents/Resources/"
done

IDENTITY="${SIGN_IDENTITY:--}"
echo "▸ Signing with: $IDENTITY"
SIGN_ARGS=(--force --timestamp --options runtime --sign "$IDENTITY")
[[ "$IDENTITY" == "-" ]] && SIGN_ARGS=(--force --sign -)
codesign "${SIGN_ARGS[@]}" "$APP/Contents/Helpers/railside"
if [[ -d "$APP/Contents/Frameworks/Sparkle.framework" ]]; then
  # Nested helpers first (XPC services, Autoupdate, Updater.app), then the framework.
  find "$APP/Contents/Frameworks/Sparkle.framework/Versions/B" \( -name "*.xpc" -o -name "*.app" -o -name "Autoupdate" \) -prune -print0 |
    while IFS= read -r -d '' nested; do codesign "${SIGN_ARGS[@]}" "$nested"; done
  codesign "${SIGN_ARGS[@]}" "$APP/Contents/Frameworks/Sparkle.framework"
fi
codesign "${SIGN_ARGS[@]}" "$APP"

if [[ "${NO_ZIP:-0}" == "1" ]]; then
  echo "▸ Done: $APP"
  exit 0
fi

ZIP="$DIST/Railside-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

if [[ -n "${NOTARY_PROFILE:-}" && "$IDENTITY" != "-" ]]; then
  echo "▸ Notarizing"
  xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm -f "$ZIP" && ditto -c -k --keepParent "$APP" "$ZIP"
fi

# Drag-to-install disk image: the app + a link to /Applications.
DMG="$DIST/Railside-$VERSION.dmg"
STAGE="$(mktemp -d)/Railside"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname "Railside $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
rm -rf "$(dirname "$STAGE")"
if [[ "$IDENTITY" != "-" ]]; then
  codesign --force --timestamp --sign "$IDENTITY" "$DMG"
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
  fi
fi

echo "▸ Done: $APP"
echo "  zip:    $ZIP"
echo "  sha256: $(shasum -a 256 "$ZIP" | cut -d' ' -f1)"
echo "  dmg:    $DMG"
echo "  sha256: $(shasum -a 256 "$DMG" | cut -d' ' -f1)"
