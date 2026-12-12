#!/bin/bash
# Builds dist/PetDesk-<version>.dmg.
# With a "Developer ID Application" certificate in the keychain the app and the DMG are signed with it
# and notarized; that needs a notarytool profile:
#   xcrun notarytool store-credentials petdesk-notary --apple-id <apple-id> --team-id <team-id>
# Without one the app is signed ad-hoc and not notarized: Gatekeeper warns on first launch,
# and macOS asks for Input Monitoring again after every update.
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
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R build/PetDesk.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir -p dist
rm -f "$DMG"
hdiutil create -quiet -volname PetDesk -srcfolder "$STAGE" -format UDZO "$DMG"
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
