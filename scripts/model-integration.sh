#!/usr/bin/env bash
# Runs the golden runs with the model when this Mac can run it, and otherwise reports they were not run, saying why.
#
# usage: scripts/model-integration.sh [udid]
#
# Runs each run with a golden file for the newest runtime that has them, and multi-turn with --stall 6000, on the
# simulator <udid> or else an iPhone on that runtime, a booted one first, with scripts/probe-golden.sh. A run that fails is tried
# once more, as the model can fail a request on its own. Exits 1 when a run fails twice.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# -le 1 && "${1:-}" != -* ]] || { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }

availability=$(swift -e 'import FoundationModels
switch SystemLanguageModel.default.availability {
case .available: print("available")
case .unavailable(let reason): print(reason)
}')
if [[ "$availability" != available ]]; then
  scripts/not-run.sh "Model integration" "this Mac can't run the model ($availability)"
  exit 0
fi

files=BrimProbeCoreTests/Golden/Files
runtime=$(find "$files" -name 'golden-ios*-*.ndjson' | sed -E 's/.*golden-ios([0-9]+\.[0-9]+)-.*/\1/' | sort -t. -k1,1n -k2,2n | tail -1)
[[ -n "$runtime" ]] || { echo "error: no golden files in $files" >&2; exit 1; }
udid=${1:-$(xcrun simctl list devices available -j | jq -r --arg key "com.apple.CoreSimulator.SimRuntime.iOS-${runtime//./-}" \
  '[.devices[$key][]? | select(.name | startswith("iPhone"))] | (map(select(.state == "Booted")) + .)[0].udid // empty')}
[[ -n "$udid" ]] || { echo "error: no iPhone simulator on iOS $runtime" >&2; exit 1; }

runs=()
for file in "$files"/golden-ios"$runtime"-*.ndjson; do
  run=${file##*/golden-ios"$runtime"-}
  run=${run%.ndjson}
  if [[ "$run" == *-captured ]]; then runs+=("--capture-text ${run%-captured}"); else runs+=("$run"); fi
done
runs+=("--stall 6000 multi-turn")

failed='' count=0
for run in "${runs[@]}"; do
  scenario=${run##* } options=''
  [[ "$run" == *" "* ]] && options=${run% *}
  echo "== $run"
  # shellcheck disable=SC2086 # the run's options, as separate words
  scripts/probe-golden.sh $options "$udid" "$scenario" \
    || { echo "== $run failed; trying it once more"; scripts/probe-golden.sh $options "$udid" "$scenario"; } \
    || { failed="$failed${failed:+, }$run"; count=$((count + 1)); }
done

summary="Ran ${#runs[@]} golden runs on iOS $runtime: $count failed${failed:+ ($failed)}."
echo "$summary"
[[ -n "${GITHUB_STEP_SUMMARY:-}" ]] && printf '### Model integration\n\n%s\n' "$summary" >> "$GITHUB_STEP_SUMMARY"
[[ -z "$failed" ]]
