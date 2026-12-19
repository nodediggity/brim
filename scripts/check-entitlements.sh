#!/usr/bin/env bash
# Checks that a built Brim is signed with the hardened runtime and exactly the entitlements it ships with: the App
# Sandbox, files the user picks, and read-only exceptions for the simulators' device set, the runtimes macOS mounts as
# cryptexes and the container of Brim's earlier bundle identifier.
#
# usage: scripts/check-entitlements.sh <Brim.app>
#
# Leaves out com.apple.security.get-task-allow, which signing for this Mac adds. Prints what differs and exits 1.
set -euo pipefail

usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
[[ $# -eq 1 && -d "$1" ]] || usage

expected='{
  "com.apple.security.app-sandbox": true,
  "com.apple.security.files.user-selected.read-write": true,
  "com.apple.security.temporary-exception.files.absolute-path.read-only": ["/private/var/run/com.apple.security.cryptexd/mnt/"],
  "com.apple.security.temporary-exception.files.home-relative-path.read-only": ["/Library/Developer/CoreSimulator/Devices/", "/Library/Containers/sh.brim.app/"]
}'
signed=$(codesign -d --entitlements - --xml "$1" 2>/dev/null | plutil -convert json -o - -)
actual=$(jq -S 'del(."com.apple.security.get-task-allow")' <<< "$signed")

if ! difference=$(diff <(jq -S . <<< "$expected") <(echo "$actual")); then
  echo "error: $(basename "$1") isn't signed with the expected entitlements (< expected, > signed):" >&2
  echo "$difference" >&2
  exit 1
fi

flags=$(codesign -dv "$1" 2>&1 | sed -n 's/.* flags=\([^ ]*\).*/\1/p')
if [[ "$flags" != *runtime* ]]; then
  echo "error: $(basename "$1") isn't signed with the hardened runtime (flags $flags)" >&2
  exit 1
fi
echo "✓ $(basename "$1") has the expected entitlements and the hardened runtime"
