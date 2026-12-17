#!/usr/bin/env bash
# Formats Brim's Swift files in place with swift-format and the repository's .swift-format; with --check, changes
# nothing and fails on any file that isn't formatted or breaks a lint rule.
#
# usage: scripts/format.sh [--check]
#
# Covers every Swift file git tracks or would track, so new files too, and none it ignores, such as .build.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# -eq 0 || ( $# -eq 1 && "$1" == --check ) ]] || { sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }

files=()
while IFS= read -r -d '' file; do files+=("$file"); done \
  < <(git ls-files -z --cached --others --exclude-standard -- '*.swift')

if [[ $# -eq 0 ]]; then
  xcrun swift-format format --in-place --parallel --configuration .swift-format "${files[@]}"
else
  xcrun swift-format lint --strict --parallel --configuration .swift-format "${files[@]}" \
    || { echo "Run scripts/format.sh to format, then fix what it can't." >&2; exit 1; }
fi
