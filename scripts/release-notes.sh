#!/usr/bin/env bash
# Prints a release's written notes, for the GitHub release to show above its generated list of pull requests.
#
# usage: scripts/release-notes.sh <version> [folder]
#
# <version> is the release's, as in its tag without the v. Reads <folder>/<version>.md, release-notes by default, and
# prints nothing when a release has no notes.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# -ge 1 && $# -le 2 ]] || { sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
version=$1
folder=${2:-release-notes}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: $version isn't a version like 1.2.3" >&2; exit 1; }

notes="$folder/$version.md"
[[ -f "$notes" ]] && cat "$notes"
exit 0
