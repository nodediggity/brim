#!/usr/bin/env bash
# Launches BrimDemo on this Mac with the macOS probe and checks the probe starts: it loads, connects and hooks the
# Mac's Foundation Models. No request is made, so the model isn't needed.
#
# usage: scripts/probe-smoke-mac.sh
#
# Builds BrimDemo and the probe for macOS into .build/mac-smoke. BrimDemo is sandboxed, so it's opened once without the
# probe for macOS to make its container, where the probe's socket has to be. Listens there with nc, without Brim, and
# waits up to 60 s for the probe's statuses. Prints them, and exits 1 unless the last is hooked, or disabled because
# macOS's major is newer than the symbol table, as the probe refuses one it hasn't been tested on. Building gives up
# after 900 s.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# -eq 0 ]] || { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }

# Runs a command, stopping it and its children after the given seconds. The watchdog holds none of the script's
# output open, so a command that finishes early doesn't wait for it.
within() {
  local seconds=$1 status=0
  shift
  "$@" &
  local command=$!
  (sleep "$seconds" && pkill -P "$command"; kill "$command") > /dev/null 2>&1 &
  local watchdog=$!
  wait "$command" || status=$?
  pkill -P "$watchdog" 2> /dev/null || true
  kill "$watchdog" 2> /dev/null || true
  return "$status"
}

runtime="macOS $(sw_vers -productVersion)"
build="$PWD/.build/mac-smoke"
app="$build/Build/Products/Debug/BrimDemo.app"
probe="$build/probe/Debug/libBrimProbe.dylib"

echo "Building BrimDemo and the probe for ${runtime}…"
within 900 xcodebuild -project BrimApp.xcodeproj -scheme BrimDemo -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$build" build -quiet || { echo "error: BrimDemo didn't build within 900 s" >&2; exit 1; }
within 900 xcodebuild -project BrimApp.xcodeproj -target BrimProbeMac -configuration Debug \
  SYMROOT="$build/probe" OBJROOT="$build/probe/obj" build -quiet || { echo "error: the probe didn't build within 900 s" >&2; exit 1; }

bundle_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")
container="$HOME/Library/Containers/$bundle_id/Data/tmp"
listener=
quit_demo() {
  pkill -f "$app/Contents/MacOS/BrimDemo" 2> /dev/null || true
  for _ in $(seq 1 20); do pgrep -f "$app/Contents/MacOS/BrimDemo" > /dev/null || return 0; sleep 0.25; done
  pkill -9 -f "$app/Contents/MacOS/BrimDemo" 2> /dev/null || true
}
cleanup() {
  quit_demo
  [[ -n "$listener" ]] && kill "$listener" 2> /dev/null || true
  rm -f "$container/brim-smoke.sock"
}
trap cleanup EXIT

if [[ ! -d "$container" ]]; then
  echo "Opening BrimDemo once, for macOS to make its container…"
  open -n "$app"
  for _ in $(seq 1 60); do [[ -d "$container" ]] && break; sleep 0.5; done
  quit_demo
  [[ -d "$container" ]] || { echo "error: macOS made no container for $bundle_id within 30 s" >&2; exit 1; }
fi

work=$(mktemp -d /tmp/brim-smoke.XXXXXX)
events="$work/events.ndjson"
socket="$container/brim-smoke.sock"
rm -f "$socket"
nc -lkU "$socket" > "$events" &
listener=$!
for _ in $(seq 1 20); do [[ -S "$socket" ]] && break; sleep 0.25; done
[[ -S "$socket" ]] || { echo "error: nc didn't open $socket" >&2; exit 1; }

echo "Launching BrimDemo on $runtime with the probe…"
open -n --env DYLD_INSERT_LIBRARIES="$probe" --env BRIM_SOCKET="$socket" "$app"

statuses() { jq -c 'select(.type == "probe.status") | .data' "$events" 2> /dev/null || true; }
last() { statuses | tail -1 | jq -r '.state // empty'; }
for _ in $(seq 1 60); do
  [[ "$(last)" =~ ^(hooked|degraded|disabled)$ ]] && break
  sleep 1
done
statuses
[[ "$(statuses | tail -1 | jq -r '.runtime // empty')" == macOS* ]] || [[ -z "$(last)" ]] \
  || { echo "error: the probe didn't say it runs on macOS" >&2; exit 1; }
untested="is newer than the probe's symbol table"
case "$(last)" in
  hooked) echo "✓ the probe hooked $runtime" ;;
  disabled) [[ "$(statuses | tail -1 | jq -r '.detail // empty')" == *"$untested"* ]] \
    || { echo "error: the probe turned itself off on $runtime" >&2; exit 1; }
    echo "✓ the probe turned itself off on $runtime, untested: add it to the symbol table" ;;
  "") echo "error: no status from the probe within 60 s (see $work)" >&2; exit 1 ;;
  *) echo "error: the probe didn't hook $runtime" >&2; exit 1 ;;
esac
