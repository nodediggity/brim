#!/usr/bin/env bash
# Checks that a built Brim is signed with exactly the entitlements it ships with: the App Sandbox, files the user
# picks, and two read-only exceptions, for the simulators' device set and the runtimes macOS mounts as cryptexes.
#
# usage: scripts/check-entitlements.sh <BrimApp.app>
#
# Leaves out com.apple.security.get-task-allow, which signing for this Mac adds. Prints what differs and exits 1.
set -euo pipefail

usage() { sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
[[ $# -eq 1 && -d "$1" ]] || usage

expected='{
  "com.apple.security.app-sandbox": true,
  "com.apple.security.files.user-selected.read-write": true,
  "com.apple.security.temporary-exception.files.absolute-path.read-only": ["/private/var/run/com.apple.security.cryptexd/mnt/"],
  "com.apple.security.temporary-exception.files.home-relative-path.read-only": ["/Library/Developer/CoreSimulator/Devices/"]
}'
signed=$(codesign -d --entitlements - --xml "$1" 2>/dev/null | plutil -convert json -o - -)
actual=$(jq -S 'del(."com.apple.security.get-task-allow")' <<< "$signed")

if ! difference=$(diff <(jq -S . <<< "$expected") <(echo "$actual")); then
  echo "error: $(basename "$1") isn't signed with the expected entitlements (< expected, > signed):" >&2
  echo "$difference" >&2
  exit 1
fi
echo "✓ $(basename "$1") has the expected entitlements"
