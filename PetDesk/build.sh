#!/bin/bash
# Builds build/PetDesk.app (sandboxed, signed).
# Signing: SIGN_ID env var, else the first "Apple Development" identity, else ad-hoc.
# SIGN_TIMESTAMP=1 adds a secure timestamp (required for notarization, see release.sh).
# SIGN_RUNTIME=0 leaves out the hardened runtime (for a self-signed certificate, see tools/make-signing-cert.sh).
# With ad-hoc signing macOS asks for Input Monitoring again after every rebuild.
set -euo pipefail
cd "$(dirname "$0")"

# Shortcuts actions (App Intents) need metadata that Xcode normally generates:
# the compiler records constant values of the intent types, then appintentsmetadataprocessor turns them
# into Metadata.appintents inside the app bundle.
INTENTS=.build/appintents
# Keep the const values between runs: a no-op `swift build` does not recompile and would not emit them again.
rm -rf "$INTENTS/out" && mkdir -p "$INTENTS"
cat > "$INTENTS/protocols.json" <<'JSON'
["AppIntent","EntityQuery","AppEntity","TransientEntity","AppEnum","AppShortcutProviding","AppShortcutsProvider","AnyResolverProviding","AppIntentsPackage","DynamicOptionsProvider","_IntentValueRepresentable","IntentValueQuery"]
JSON
# Missing const values (first run, or an older build without these flags): force the module to recompile.
[ -f "$INTENTS/PetDesk.swiftconstvalues" ] || touch Sources/PetDesk/main.swift
# The compiler also lists the localizable strings it sees (.stringsdata), the input for the string catalog.
STRINGS=.build/stringsdata
[ -d "$STRINGS" ] || touch Sources/PetDesk/main.swift
mkdir -p "$STRINGS"
swift build -c release \
    -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc "$PWD/$STRINGS" \
    -Xswiftc -emit-const-values-path -Xswiftc "$PWD/$INTENTS/PetDesk.swiftconstvalues" \
    -Xswiftc -Xfrontend -Xswiftc -const-gather-protocols-file -Xswiftc -Xfrontend -Xswiftc "$PWD/$INTENTS/protocols.json"
BIN="$(swift build -c release --show-bin-path)/PetDesk"
ls "$PWD"/Sources/PetDesk/*.swift > "$INTENTS/sources.txt"
echo "$PWD/$INTENTS/PetDesk.swiftconstvalues" > "$INTENTS/constvals.txt"
xcrun appintentsmetadataprocessor --quiet-warnings \
    --output "$INTENTS/out" \
    --toolchain-dir "$(dirname "$(dirname "$(dirname "$(xcrun --find swiftc)")")")" \
    --module-name PetDesk --sdk-root "$(xcrun --show-sdk-path)" \
    --xcode-version "$(xcodebuild -version | awk '/Build version/ {print $3}')" \
    --platform-family macOS --deployment-target 14.0 --target-triple arm64-apple-macos14.0 \
    --source-file-list "$INTENTS/sources.txt" --swift-const-vals-list "$INTENTS/constvals.txt" \
    --binary-file "$BIN" >/dev/null 2>&1

APP=build/PetDesk.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/PetDesk"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Rendered by `PetDesk --export-icon AppIcon.iconset`, then `iconutil -c icns AppIcon.iconset -o Resources/AppIcon.icns`.
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
[ -d Resources/Pets ] && cp -R Resources/Pets "$APP/Contents/Resources/Pets"
cp -R "$INTENTS/out/Metadata.appintents" "$APP/Contents/Resources/"

# Localization (Russian source strings, English translations), as Xcode does it with String Catalogs:
# new strings from the code land in Localizable.xcstrings (translate them there), then every catalog
# compiles to <lang>.lproj/*.strings and *.stringsdict inside the app.
xcrun xcstringstool sync Resources/Localizable.xcstrings --stringsdata "$STRINGS"/*.stringsdata
for catalog in Resources/*.xcstrings; do
    xcrun xcstringstool compile "$catalog" --output-directory "$APP/Contents/Resources"
done

ID="${SIGN_ID:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')}"
ID="${ID:--}"
TIMESTAMP=--timestamp=none
[ "${SIGN_TIMESTAMP:-0}" = 1 ] && TIMESTAMP=--timestamp
# Updates: Sparkle.framework goes into Contents/Frameworks (the binary looks there through its rpath).
# Its helpers are signed inside out with our identity, keeping the entitlements Sparkle gave Downloader.xpc:
# that service, not the sandboxed app, downloads the feed and the update.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
mkdir -p "$APP/Contents/Frameworks"
ditto "$(dirname "$BIN")/Sparkle.framework" "$SPARKLE"
# Hardened runtime (needed for notarization) turns on library validation, and that accepts a framework
# only from the app's own Apple team: an ad-hoc build, and one signed with a self-signed certificate
# (SIGN_RUNTIME=0, as CI does), are signed without it.
RUNTIME=(--options runtime)
{ [ "$ID" = - ] || [ "${SIGN_RUNTIME:-1}" = 0 ]; } && RUNTIME=()
SIGN=(codesign --force ${RUNTIME[@]+"${RUNTIME[@]}"} "$TIMESTAMP" --sign "$ID")
"${SIGN[@]}" "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
"${SIGN[@]}" --preserve-metadata=entitlements "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
"${SIGN[@]}" "$SPARKLE/Versions/B/Autoupdate"
"${SIGN[@]}" "$SPARKLE/Versions/B/Updater.app"
"${SIGN[@]}" "$SPARKLE"

"${SIGN[@]}" --entitlements Resources/PetDesk.entitlements "$APP"
echo "Built $APP"
