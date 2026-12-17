#!/usr/bin/env bash
# Runs the view snapshots when the main display is 2×, and otherwise reports they were not run. They're made at 2×,
# and a view drawn without a window takes the main display's scale, which nothing can set.
#
# usage: scripts/view-snapshots.sh [xcodebuild option]...
#
# Runs the Snapshots test plan of CI_macOS, passing the options to xcodebuild, such as -derivedDataPath.
set -euo pipefail
cd "$(dirname "$0")/.."

for argument in "$@"; do
  [[ "$argument" != --* ]] || { sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
done

scale=$(swift -e 'import AppKit; print((NSScreen.main?.backingScaleFactor ?? 0).formatted())')
if [[ "$scale" != 2 ]]; then
  scripts/not-run.sh "View snapshots" "the main display is ${scale}×, and they need a 2× (Retina) display"
  exit 0
fi
xcodebuild test -project BrimApp.xcodeproj -scheme CI_macOS -testPlan Snapshots -destination 'platform=macOS' "$@"
