#!/usr/bin/env bash
# Makes the pictures in docs/images from the app's own views, drawn with sample sessions, in light and dark. They're
# made at 2×, so the main display must be 2×.
#
# usage: scripts/doc-images.sh [xcodebuild option]...
#
# Runs the DocImages test plan of CI_macOS, passing the options to xcodebuild, and saves each picture it attaches.
set -euo pipefail
cd "$(dirname "$0")/.."

for argument in "$@"; do
  [[ "$argument" != --* ]] || { sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
done

scale=$(swift -e 'import AppKit; print((NSScreen.main?.backingScaleFactor ?? 0).formatted())')
[[ "$scale" == 2 ]] || { echo "The main display is ${scale}×, and the doc images need a 2× (Retina) display." >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcodebuild test -project BrimApp.xcodeproj -scheme CI_macOS -testPlan DocImages -destination 'platform=macOS' \
  -resultBundlePath "$work/DocImages.xcresult" -quiet "$@"
xcrun xcresulttool export attachments --path "$work/DocImages.xcresult" --output-path "$work/attachments" >/dev/null

# Each attachment is exported under a generated name; the manifest gives the name the test gave it.
mkdir -p docs/images
count=0
while IFS=$'\t' read -r exported name; do
  cp "$work/attachments/$exported" "docs/images/$name"
  count=$((count + 1))
done < <(plutil -convert json -o - "$work/attachments/manifest.json" \
  | python3 -c 'import json, re, sys
for test in json.load(sys.stdin):
    for a in test["attachments"]:
        print(a["exportedFileName"], re.sub(r"_\d+_[0-9A-F-]+(\.png)$", r"\1", a["suggestedHumanReadableName"]), sep="\t")')
echo "Saved $count pictures to docs/images."
