#!/usr/bin/env bash
# Launches BrimDemo with the probe on a simulator and checks the probe starts: it loads, connects and hooks the
# simulator's runtime. No request is made, so the model isn't needed.
#
# usage: scripts/probe-smoke.sh <udid>
#
# Boots the simulator if it isn't, installs BrimDemo if it hasn't got it, listens on a private socket with nc, without
# Brim, and waits up to 60 s for the probe's statuses. Prints them, and exits 1 unless the last is hooked, or disabled
# because the runtime's major is newer than the symbol table, as the probe refuses one it hasn't been tested on.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# -eq 1 && "$1" != -* ]] || { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
udid=$1

runtime=$(xcrun simctl list devices -j | jq -r --arg udid "$udid" \
  '.devices | to_entries[] | select(any(.value[]; .udid == $udid)) | .key' \
  | sed -E 's/.*SimRuntime\.iOS-([0-9]+)-([0-9]+)$/iOS \1.\2/')
[[ "$runtime" == iOS* ]] || { echo "error: no iOS simulator $udid" >&2; exit 1; }

xcrun simctl bootstatus "$udid" -b > /dev/null
if ! xcrun simctl get_app_container "$udid" sh.brim.BrimDemo > /dev/null 2>&1; then
  echo "Building and installing BrimDemo…"
  xcodebuild -project BrimApp.xcodeproj -scheme BrimDemo -configuration Debug -destination "id=$udid" \
    -derivedDataPath .build/demo build -quiet
  xcrun simctl install "$udid" .build/demo/Build/Products/Debug-iphonesimulator/BrimDemo.app
fi

work=$(mktemp -d /tmp/brim-smoke.XXXXXX)
events="$work/events.ndjson"
listener=
cleanup() {
  xcrun simctl terminate "$udid" sh.brim.BrimDemo 2> /dev/null || true
  [[ -n "$listener" ]] && kill "$listener" 2> /dev/null || true
}
trap cleanup EXIT

nc -lkU "$work/probe.sock" > "$events" &
listener=$!
for _ in $(seq 1 20); do [[ -S "$work/probe.sock" ]] && break; sleep 0.25; done
[[ -S "$work/probe.sock" ]] || { echo "error: nc didn't open $work/probe.sock" >&2; exit 1; }

echo "Launching BrimDemo on $udid ($runtime) with the probe…"
BRIM_SOCKET="$work/probe.sock" scripts/launch-with-probe.sh sh.brim.BrimDemo "$udid" > "$work/launch.log" 2>&1 \
  || { cat "$work/launch.log" >&2; exit 1; }

statuses() { jq -c 'select(.type == "probe.status") | .data' "$events" 2> /dev/null || true; }
last() { statuses | tail -1 | jq -r '.state // empty'; }
for _ in $(seq 1 60); do
  [[ "$(last)" =~ ^(hooked|degraded|disabled)$ ]] && break
  sleep 1
done
statuses
untested="is newer than the probe's symbol table"
case "$(last)" in
  hooked) echo "✓ the probe hooked $runtime" ;;
  disabled) [[ "$(statuses | tail -1 | jq -r '.detail // empty')" == *"$untested"* ]] \
    || { echo "error: the probe turned itself off on $runtime" >&2; exit 1; }
    echo "✓ the probe turned itself off on $runtime, untested: add it to the symbol table" ;;
  "") echo "error: no status from the probe within 60 s (see $work)" >&2; exit 1 ;;
  *) echo "error: the probe didn't hook $runtime" >&2; exit 1 ;;
esac
