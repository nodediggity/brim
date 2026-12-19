#!/usr/bin/env bash
# Runs one BrimDemo scenario with the probe under Thread Sanitizer and the Main Thread Checker.
#
# usage: scripts/sanitize-with-probe.sh <udid> <scenario> [app arguments…]
#
# Builds BrimDemo and the probe with Thread Sanitizer into .build/tsan, installs that BrimDemo on the simulator
# (set BRIM_DEMO_REINSTALL=1 on the next golden run to put the normal build back), launches it with the probe
# and the Main Thread Checker injected, and prints BrimDemo's result and the number of reports from each. Have
# Brim running, or `nc -lkU <path>` with BRIM_SOCKET=<path>, to take the probe's events. Exits 1 on any report.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# -ge 2 && "$1" != -* ]] || { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
udid=$1 scenario=$2; shift 2

products=.build/tsan/Build/Products/Debug-iphonesimulator
for scheme in BrimProbe BrimDemo; do
  xcodebuild -project BrimApp.xcodeproj -scheme "$scheme" -destination "id=$udid" \
    -derivedDataPath .build/tsan -enableThreadSanitizer YES build -quiet
done
probe="$(cd "$products" && pwd)/libBrimProbe.dylib"

xcrun simctl bootstatus "$udid" -b > /dev/null
xcrun simctl install "$udid" "$products/BrimDemo.app"

socket=()
[[ -n "${BRIM_SOCKET:-}" ]] && socket=(env "SIMCTL_CHILD_BRIM_SOCKET=$BRIM_SOCKET")
out=$(mktemp /tmp/brim-sanitize.XXXXXX)
# /usr/lib/libMainThreadChecker.dylib resolves inside the simulator's runtime.
SIMCTL_CHILD_DYLD_INSERT_LIBRARIES="$probe:/usr/lib/libMainThreadChecker.dylib" \
SIMCTL_CHILD_TSAN_OPTIONS="halt_on_error=0" \
  ${socket[@]+"${socket[@]}"} xcrun simctl launch --console-pty --terminate-running-process "$udid" bar.brim.BrimDemo \
    -scenario "$scenario" "$@" > "$out" 2>&1 &
launcher=$!
disown
# The console stays attached while the app runs, so wait for the scenario's result (≤ 5 min).
for _ in $(seq 1 100); do
  sleep 3
  grep -q "\[BrimDemo\] $scenario: \(completed\|failed\|context exceeded\)" "$out" && break
done
sleep 10  # the probe's last measurements, and any late reports
xcrun simctl terminate "$udid" bar.brim.BrimDemo 2> /dev/null || true
kill "$launcher" 2> /dev/null || true

grep '\[BrimDemo\]' "$out" || true
tsan=$(grep -c 'WARNING: ThreadSanitizer' "$out" || true)
mtc=$(grep -c 'Main Thread Checker' "$out" || true)
echo "Thread Sanitizer reports: $tsan, Main Thread Checker reports: $mtc (full output: $out)"
[[ $tsan -eq 0 && $mtc -eq 0 ]]
