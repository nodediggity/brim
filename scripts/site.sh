#!/usr/bin/env bash
# Builds brim.bar for GitHub Pages: the website from site/ with the pictures from docs/images, and Brim's DocC
# catalogs, BrimCore's and BrimProbeCore's with warnings as errors, as one reference under /reference.
#
# usage: scripts/site.sh <site-folder> [derived-data-folder]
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
mkdir -p "$site"
xcrun docc process-archive transform-for-static-hosting "$work/Brim.doccarchive" --output-path "$site/reference" \
  --hosting-base-path reference

# DocC's own page at its root is an empty shell; each page has its own, so the root can send visitors to the landing page.
cat > "$site/reference/index.html" <<'HTML'
<!doctype html>
<meta charset="utf-8">
<title>Brim</title>
<meta http-equiv="refresh" content="0; url=documentation/">
<a href="documentation/">Brim's documentation</a>
HTML

cp -R site/. "$site/"
mkdir -p "$site/images"
cp docs/images/*.png "$site/images/"
