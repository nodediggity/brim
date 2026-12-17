#!/usr/bin/env bash
# Reports the nightly's result in one issue, labelled nightly: a failure opens it, or comments on it when it's open
# already; a pass closes it.
#
# usage: scripts/report-nightly.sh <results> <run-url>
#
# <results> are the nightly's jobs' results, separated by spaces; any but success, or none, is a failure. Uses gh,
# with GH_TOKEN allowed to write issues.
set -euo pipefail

[[ $# -eq 2 && -n "$2" ]] || { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
results=$1 run=$2

passed=false
if [[ -n "$results" ]]; then
  passed=true
  for result in $results; do [[ "$result" == success ]] || passed=false; done
fi

issue=$(gh issue list --label nightly --state open --json number --jq '.[0].number')
if [[ $passed == true ]]; then
  [[ -z "$issue" ]] || gh issue close "$issue" --comment "It passed again: $run"
elif [[ -n "$issue" ]]; then
  gh issue comment "$issue" --body "It failed again: $run"
else
  gh label create nightly --description "The nightly build" --color B60205 --force
  gh issue create --title "The nightly build failed" --label nightly --body "The nightly build failed: $run"
fi
