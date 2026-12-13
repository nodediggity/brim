#!/bin/sh
# Embeds the probe's symbol table in the library as a Swift string, since an injected dylib has no
# bundle to load resources from. Run by the BrimProbe target's "Embed the symbol table" phase:
#   embed-symbol-table.sh <SymbolTable.json> <out.swift>
set -eu
in=$1
out=$2
if grep -q '"""#' "$in"; then
  echo "error: $in contains the raw-string delimiter \"\"\"#" >&2
  exit 1
fi
mkdir -p "$(dirname "$out")"
{
  echo "// Generated from BrimProbe/SymbolTable.json by scripts/embed-symbol-table.sh. Do not edit."
  echo 'let embeddedSymbolTable = #"""'
  # Ends the table with one newline, so the delimiter starts its own line.
  printf '%s\n' "$(cat "$in")"
  echo '"""#'
} > "$out"
