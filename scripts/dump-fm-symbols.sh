#!/usr/bin/env bash
# Dumps Foundation Models' exported Swift symbols, raw and demangled, into traces/, for the probe's symbol table.
#
# usage: scripts/dump-fm-symbols.sh
#
# Sources:
#   - each installed simulator runtime whose FoundationModels binary is a standalone file
#     (iOS 26.x; iOS 27.x keeps it in a dyld cache that's only built at boot)
#   - the iPhoneSimulator SDK's FoundationModels.tbd (the exported ABI of the SDK version)
# Writes traces/fm-symbols-<label>.txt and traces/fm-symbols-<label>-demangled.txt (tab-separated:
# mangled<TAB>demangled), plus the SDK .swiftinterface path.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p traces

dump() { # label, file of raw symbols
  local label=$1 raw=$2
  sort -u "$raw" > "traces/fm-symbols-$label.txt"
  # swift-demangle takes many symbols on stdin, one per line.
  paste "traces/fm-symbols-$label.txt" <(xcrun swift-demangle --compact < "traces/fm-symbols-$label.txt") \
    > "traces/fm-symbols-$label-demangled.txt"
  echo "✓ $label: $(wc -l < "traces/fm-symbols-$label.txt" | tr -d ' ') symbols → traces/fm-symbols-$label-demangled.txt"
}

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

# 1. Runtimes with a standalone binary.
xcrun simctl list runtimes -j | python3 -c '
import json, sys, os
for r in json.load(sys.stdin)["runtimes"]:
    if not r["name"].startswith("iOS"): continue
    path = os.path.join(r["runtimeRoot"], "System/Library/Frameworks/FoundationModels.framework/FoundationModels")
    print(r["name"].replace(" ", "") + "-" + r["buildversion"] + "\t" + (path if os.path.isfile(path) else ""))
' | while IFS=$'\t' read -r label path; do
  if [[ -z "$path" ]]; then
    echo "· $label: FoundationModels is in the runtime's dyld cache (no standalone binary); use the SDK .tbd"
    continue
  fi
  dyld_info -exports "$path" | awk '$2 ~ /^_\$s/ { print substr($2, 2) }' > "$tmp"
  dump "$label" "$tmp"
done

# 2. The SDK's .tbd.
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
sdk_label="SDK-$(basename "$sdk" .sdk)"
tbd="$sdk/System/Library/Frameworks/FoundationModels.framework/FoundationModels.tbd"
grep -oE "'_\\\$s[^']+'" "$tbd" | tr -d "'" | sed 's/^_//' > "$tmp"
dump "$sdk_label" "$tmp"

interface=$(find "$sdk/System/Library/Frameworks/FoundationModels.framework/Modules" -name 'arm64-apple-ios-simulator.swiftinterface' | head -1)
echo "$interface" > "traces/fm-swiftinterface-path.txt"
echo "✓ interface: $interface"
