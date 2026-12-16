#!/usr/bin/env bash
# Checks GitHub's runner images for an Xcode image newer than the newest the nightly runs on, so a new major is added
# as soon as GitHub has it.
#
# usage: scripts/check-xcode-images.sh <label> [readme]
#
# <label> is the nightly's newest image, such as xcode-27. Reads the image list from actions/runner-images' README, or
# from [readme] instead. Exits 1, naming the image, when there's a newer one, or when the list has no Xcode image.
set -euo pipefail

[[ $# -ge 1 && $# -le 2 && "$1" =~ ^xcode-[0-9]+$ ]] || { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
label=$1

if [[ $# -eq 2 ]]; then
  readme=$(cat "$2")
else
  readme=$(curl -fsSL https://raw.githubusercontent.com/actions/runner-images/HEAD/README.md)
fi

newest=$(grep -oE 'xcode-[0-9]+' <<< "$readme" | sort -t- -k2 -n | tail -1 || true)
[[ -n "$newest" ]] || { echo "error: no Xcode image in the list; has its format changed?" >&2; exit 1; }
if (( ${newest#xcode-} > ${label#xcode-} )); then
  echo "error: GitHub has an $newest image, newer than $label: add it to the nightly's images" >&2
  exit 1
fi
echo "✓ $label is GitHub's newest Xcode image"
