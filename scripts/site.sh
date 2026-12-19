#!/usr/bin/env bash
# Builds Brim's DocC catalogs as one site for GitHub Pages: BrimCore's and BrimProbeCore's, with warnings as errors,
# under a landing page, served from /brim.
#
# usage: scripts/docs-site.sh <site-folder> [derived-data-folder]
#
# The site folder mustn't exist yet. The catalogs build in the derived data folder, .build/docs by default.
set -euo pipefail

[[ $# -ge 1 && $# -le 2 ]] || { sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
absolute() { mkdir -p "$(dirname "$1")" && echo "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; }
site=$(absolute "$1")
[[ ! -e "$site" ]] || { echo "$site already exists" >&2; exit 1; }
cd "$(dirname "$0")/.."
derived=$(absolute "${2:-.build/docs}")

xcodebuild docbuild -project BrimApp.xcodeproj -scheme CI_macOS -destination 'platform=macOS' \
  -derivedDataPath "$derived" OTHER_DOCC_FLAGS=--warnings-as-errors -quiet

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
products="$derived/Build/Products/Debug"
xcrun docc merge "$products/BrimCore.doccarchive" "$products/BrimProbeCore.doccarchive" \
  --synthesized-landing-page-name Brim --synthesized-landing-page-kind Documentation -o "$work/Brim.doccarchive"
xcrun docc process-archive transform-for-static-hosting "$work/Brim.doccarchive" --output-path "$site" \
  --hosting-base-path brim

# DocC's own page at the root is an empty shell; each page has its own, so the root can send visitors to the landing page.
cat > "$site/index.html" <<'HTML'
<!doctype html>
<meta charset="utf-8">
<title>Brim</title>
<meta http-equiv="refresh" content="0; url=documentation/">
<a href="documentation/">Brim's documentation</a>
HTML
