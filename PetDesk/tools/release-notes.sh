#!/bin/bash
# Prints the section of CHANGELOG.md for a version: the text between "## <version>" and the next "## ".
# Fails when there is no such section or it is empty, so a release cannot go out without notes.
# Usage: tools/release-notes.sh 1.1.0
set -euo pipefail
cd "$(dirname "$0")/../.."
VERSION="$1"
NOTES=$(awk -v v="$VERSION" '
    /^## / { if (found) exit; found = ($2 == v) ; next }
    found
' CHANGELOG.md | sed -e '/./,$!d' | sed -e ':a' -e '/^\n*$/{$d;N;ba' -e '}')
if [ -z "$NOTES" ]; then
    echo "CHANGELOG.md has no section \"## $VERSION\"" >&2
    exit 1
fi
printf '%s\n' "$NOTES"
