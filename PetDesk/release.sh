#!/bin/bash
# Builds dist/PetDesk-<version>.dmg.
# With a "Developer ID Application" certificate in the keychain the app and the DMG are signed with it
# and notarized; that needs a notarytool profile:
#   xcrun notarytool store-credentials petdesk-notary --apple-id <apple-id> --team-id <team-id>
# Without one the app is signed ad-hoc and not notarized: Gatekeeper warns on first launch,
# and macOS asks for Input Monitoring again after every update.
# The DMG window is laid out by dmgbuild (pip install dmgbuild, or run through uv's uvx).
# SIGN_ID picks another identity ("-" for ad-hoc), NOTARY_PROFILE another profile; SKIP_NOTARIZE=1 only signs.
set -euo pipefail
cd "$(dirname "$0")"

SIGN_ID="${SIGN_ID:-$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $2; exit}')}"
if [ -z "$SIGN_ID" ]; then
    echo "No \"Developer ID Application\" identity in the keychain: building an ad-hoc signed DMG, not notarized." >&2
    SIGN_ID=-
fi
PROFILE="${NOTARY_PROFILE:-petdesk-notary}"

SIGN_ID="$SIGN_ID" SIGN_TIMESTAMP=1 ./build.sh

VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)
DMG="dist/PetDesk-$VERSION.dmg"
mkdir -p dist
rm -f "$DMG"
# The window with a background that shows how to get past Gatekeeper is laid out by dmgbuild
# (tools/dmg-settings.py): it writes the window's .DS_Store itself, without scripting Finder.
# Without dmgbuild or uv the DMG is a plain folder with the app and an Applications link.
DMGBUILD=""
if command -v dmgbuild > /dev/null; then
    DMGBUILD=dmgbuild
elif command -v uvx > /dev/null; then
    DMGBUILD="uvx --from dmgbuild==2.0.0 dmgbuild"
fi
if [ -n "$DMGBUILD" ]; then
    $DMGBUILD -s tools/dmg-settings.py -D app=build/PetDesk.app -D icon=Resources/AppIcon.icns \
        -D background=Resources/dmg-background.tiff PetDesk "$DMG"
else
    echo "Neither dmgbuild nor uv is installed: building a DMG without the background." >&2
    STAGE=$(mktemp -d)
    trap 'rm -rf "$STAGE"' EXIT
    cp -R build/PetDesk.app "$STAGE/"
    ln -s /Applications "$STAGE/Applications"
    hdiutil create -quiet -volname PetDesk -srcfolder "$STAGE" -format UDZO "$DMG"
fi
if [ "$SIGN_ID" = - ]; then
    echo "Ad-hoc signed, not notarized: $DMG"
    shasum -a 256 "$DMG"
    exit 0
fi
codesign --force --timestamp --sign "$SIGN_ID" "$DMG"

if [ "${SKIP_NOTARIZE:-0}" = 1 ]; then
    echo "Signed, not notarized: $DMG"
else
    xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
    xcrun stapler staple "$DMG"
    spctl --assess --type open --context context:primary-signature --verbose "$DMG"
fi
shasum -a 256 "$DMG"
