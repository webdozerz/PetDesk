#!/bin/bash
# Installs the latest PetDesk release into /Applications:
#   curl -fsSL https://raw.githubusercontent.com/webdozerz/PetDesk/main/install.sh | bash
#
# A file curl downloads carries no quarantine mark, so macOS opens the app without the Gatekeeper
# warning a browser download gets. Later versions come through the app's own updater.
set -euo pipefail

REPO="webdozerz/PetDesk"
APP="/Applications/PetDesk.app"

fail() { echo "PetDesk: $*" >&2; exit 1; }

[ "$(uname -s)" = Darwin ] || fail "macOS only."
[ "$(uname -m)" = arm64 ] || fail "needs a Mac with Apple silicon."
major=$(sw_vers -productVersion | cut -d. -f1)
[ "$major" -ge 14 ] || fail "needs macOS 14 Sonoma or later."
[ -w /Applications ] || fail "cannot write to /Applications: sign in as an administrator."

url=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
    | grep -o '"browser_download_url": *"[^"]*\.dmg"' | head -1 | sed 's/.*"\(https[^"]*\)"/\1/')
[ -n "$url" ] || fail "found no DMG in the latest release of $REPO."

work=$(mktemp -d)
mount="$work/mnt"
cleanup() {
    hdiutil detach "$mount" -quiet 2> /dev/null || true
    rm -rf "$work"
}
trap cleanup EXIT

echo "Downloading $(basename "$url")…"
curl -fL --progress-bar "$url" -o "$work/PetDesk.dmg"
hdiutil attach "$work/PetDesk.dmg" -nobrowse -readonly -mountpoint "$mount" -quiet
[ -d "$mount/PetDesk.app" ] || fail "the DMG holds no PetDesk.app."

if pgrep -xq PetDesk; then
    echo "Quitting the running PetDesk…"
    osascript -e 'quit app id "app.petdesk.mvp"' 2> /dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -xq PetDesk || break; sleep 0.5; done
fi

echo "Installing into /Applications…"
rm -rf "$APP"
ditto "$mount/PetDesk.app" "$APP"

echo "Done. Opening PetDesk."
open "$APP"
