#!/usr/bin/env bash
# Runs one BrimDemo scenario with the probe and compares its events with the scenario's golden file.
#
# usage: scripts/probe-golden.sh [--record] [--stall <ms>] [--capture-text] <udid> <scenario>
#
# Listens on a private socket with nc, without Brim, launches BrimDemo with the probe, waits for the scenario's
# result, for its sessions to end and for their setup to be measured, then checks the events against
# BrimProbeCoreTests/Golden/Files/golden-<runtime>-<run>.ndjson. --record writes that file, and the raw capture
# beside it, instead. --stall blocks the probe's queue that long at every request end; the run must still match.
# --capture-text runs with the probe's text capture on, as the run <scenario>-captured. Exits 1 when they differ.
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
record=0 stall='' capture=0
while [[ $# -gt 0 && "$1" == --* ]]; do
  case "$1" in
    --record) record=1; shift ;;
    --stall) [[ $# -ge 2 && "$2" =~ ^[0-9]+$ ]] || usage; stall=$2; shift 2 ;;
    --capture-text) capture=1; shift ;;
    *) usage ;;
  esac
done
[[ $# -eq 2 ]] || usage
udid=$1 scenario=$2
run=$scenario
[[ $capture == 1 ]] && run="$scenario-captured"

runtime=$(xcrun simctl list devices -j | jq -r --arg udid "$udid" \
  '.devices | to_entries[] | select(any(.value[]; .udid == $udid)) | .key' \
  | sed -E 's/.*SimRuntime\.iOS-([0-9]+)-([0-9]+)$/ios\1.\2/')
[[ "$runtime" == ios* ]] || { echo "error: no iOS simulator $udid" >&2; exit 1; }
files=BrimProbeCoreTests/Golden/Files
golden="$files/golden-$runtime-$run.ndjson"
[[ $record == 1 || -f "$golden" ]] || { echo "error: no $golden (record one with --record)" >&2; exit 1; }

xcrun simctl bootstatus "$udid" -b > /dev/null
if [[ "${BRIM_DEMO_REINSTALL:-}" == 1 ]] || ! xcrun simctl get_app_container "$udid" sh.brim.BrimDemo > /dev/null 2>&1; then
  echo "Building and installing BrimDemo…"
  xcodebuild -project BrimApp.xcodeproj -scheme BrimDemo -configuration Debug -destination "id=$udid" \
    -derivedDataPath .build/demo build -quiet
  xcrun simctl install "$udid" .build/demo/Build/Products/Debug-iphonesimulator/BrimDemo.app
fi

work=$(mktemp -d /tmp/brim-golden.XXXXXX)
events="$work/events.ndjson"
pids=()
cleanup() {
  xcrun simctl terminate "$udid" sh.brim.BrimDemo 2> /dev/null || true
  for pid in ${pids[@]+"${pids[@]}"}; do kill "$pid" 2> /dev/null || true; done
}
trap cleanup EXIT

# -k: the probe reconnects when its connection drops, and every connection's events are kept.
nc -lkU "$work/probe.sock" > "$events" &
pids+=($!)
disown
for _ in $(seq 1 20); do [[ -S "$work/probe.sock" ]] && break; sleep 0.25; done
[[ -S "$work/probe.sock" ]] || { echo "error: nc didn't open $work/probe.sock" >&2; exit 1; }

echo "Running $run on $udid ($runtime); requests can take a minute or more on a slow host…"
# Rebuilt every run, so the run is of the probe as it is now.
BRIM_PROBE_REBUILD=1 BRIM_CONSOLE=1 BRIM_SOCKET="$work/probe.sock" BRIM_CAPTURE_TEXT=$capture SIMCTL_CHILD_BRIM_PROBE_TEST_STALL_MS="$stall" \
  scripts/launch-with-probe.sh sh.brim.BrimDemo "$udid" -- -scenario "$scenario" > "$work/app.log" 2>&1 &
pids+=($!)
disown
# The console stays attached while the app runs, so wait for the scenario's result (≤ 5 min).
for _ in $(seq 1 100); do
  sleep 3
  grep -q "\[BrimDemo\] $scenario: \(completed\|failed\|context exceeded\)" "$work/app.log" && break
done
grep '\[BrimDemo\]' "$work/app.log" || { echo "error: no result from BrimDemo (see $work/app.log)" >&2; exit 1; }
# The model can fail a request on its own, which would show as a difference; say so rather than compare.
if grep -q "\[BrimDemo\] $scenario: .*(UNEXPECTED)" "$work/app.log"; then
  echo "error: $scenario didn't end as expected in BrimDemo itself, so nothing was compared; run it again (see $work/app.log)" >&2
  exit 1
fi

count() { grep -c "\"type\":\"$1\"" "$events" || true; }
# Then for every session to end, as the demo drops them, so their last measurement is in (≤ 60 s; a stall adds up)…
for _ in $(seq 1 60); do
  (( $(count session.started) > 0 && $(count session.ended) >= $(count session.started) )) && break
  sleep 1
done
# …and for each session's setup, counted behind the demo's requests (≤ 60 s), then for none more for 3 s, as a session
# can send a second when its output format is counted after its instructions.
unmeasured() {
  jq -rs '(map(select(.type == "session.started") | .data.session) | unique)
    - (map(select(.type == "setup.measured") | .data.session) | unique) | length' "$events"
}
for _ in $(seq 1 60); do
  (( $(unmeasured) == 0 )) && break
  sleep 1
done
measured=-1
while (( $(count setup.measured) != measured )); do
  measured=$(count setup.measured)
  sleep 3
done
cleanup
sleep 1

echo "Comparing with $golden (run: $events)"
mkdir -p "$files"
status=0
TEST_RUNNER_BRIM_GOLDEN_EVENTS="$events" TEST_RUNNER_BRIM_GOLDEN_FILE="$PWD/$golden" TEST_RUNNER_BRIM_GOLDEN_RECORD=$record \
  xcodebuild test -project BrimApp.xcodeproj -scheme CI_macOS -destination 'platform=macOS' \
    -only-testing:BrimProbeCoreTests/ProbeGoldenRunTests > "$work/test.log" 2>&1 || status=$?
grep -E '(error|passed|failed|skipped)' "$work/test.log" | grep ProbeGoldenRunTests || true
if [[ $status -ne 0 ]]; then
  echo "error: $run differs from $golden (see $work/test.log)" >&2
  exit 1
fi
if [[ $record == 1 ]]; then
  cp "$events" "$files/capture-$runtime-$run.ndjson"
  echo "Recorded $golden and $files/capture-$runtime-$run.ndjson"
fi
