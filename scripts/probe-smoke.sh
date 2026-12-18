#!/usr/bin/env bash
# Launches BrimDemo with the probe on a simulator and checks the probe starts: it loads, connects and hooks the
# simulator's runtime. No request is made, so the model isn't needed.
#
# usage: scripts/probe-smoke.sh <udid>
#
# Warms the simulator while BrimDemo builds: builds the runtime's dyld shared cache if it hasn't one, then boots it. Then
# installs BrimDemo if it hasn't got it, listens on a private socket with nc, without Brim, and waits up to 60 s for the
# probe's statuses. Prints them, and exits 1 unless the last is hooked, or disabled because the runtime's major is newer
# than the symbol table, as the probe refuses one it hasn't been tested on. Warming gives up after
# PROBE_SMOKE_BOOT_SECONDS, 900 by default, building after 900 s, installing after 300 s and launching after 600 s, so a
# step that hangs fails the run saying which. GitHub's machines ship without a cache for older runtimes, and without one
# installing and launching there each take minutes.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# -eq 1 && "$1" != -* ]] || { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
udid=$1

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

runtime_id=$(xcrun simctl list devices -j | jq -r --arg udid "$udid" \
  '.devices | to_entries[] | select(any(.value[]; .udid == $udid)) | .key')
runtime=$(sed -E 's/.*SimRuntime\.iOS-([0-9]+)-([0-9]+)$/iOS \1.\2/' <<< "$runtime_id")
[[ "$runtime" == iOS* ]] || { echo "error: no iOS simulator $udid" >&2; exit 1; }

work=$(mktemp -d /tmp/brim-smoke.XXXXXX)
warm() {
  xcrun simctl runtime dyld_shared_cache update "$runtime_id" && xcrun simctl bootstatus "$udid" -b > /dev/null
}
boot=${PROBE_SMOKE_BOOT_SECONDS:-900}
echo "Warming $udid ($runtime) while BrimDemo builds…"
SECONDS=0
within "$boot" warm > "$work/warm.log" 2>&1 &
warming=$!
within 900 xcodebuild -project BrimApp.xcodeproj -scheme BrimDemo -configuration Debug -destination "id=$udid" \
  -derivedDataPath .build/demo build -quiet || { echo "error: BrimDemo didn't build within 900 s" >&2; exit 1; }
echo "Built BrimDemo in $SECONDS s"
wait "$warming" || { cat "$work/warm.log" >&2; echo "error: $udid didn't warm within $boot s" >&2; exit 1; }
echo "Warmed $udid in $SECONDS s"
if ! xcrun simctl get_app_container "$udid" sh.brim.BrimDemo > /dev/null 2>&1; then
  SECONDS=0
  within 300 xcrun simctl install "$udid" .build/demo/Build/Products/Debug-iphonesimulator/BrimDemo.app \
    || { echo "error: BrimDemo didn't install within 300 s" >&2; exit 1; }
  echo "Installed BrimDemo in $SECONDS s"
fi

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
SECONDS=0
BRIM_SOCKET="$work/probe.sock" within 600 scripts/launch-with-probe.sh sh.brim.BrimDemo "$udid" > "$work/launch.log" 2>&1 \
  || { cat "$work/launch.log" >&2; echo "error: BrimDemo didn't launch within 600 s" >&2; exit 1; }
echo "Launched BrimDemo in $SECONDS s"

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
