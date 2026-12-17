#!/usr/bin/env bash
# Reports that a CI job's checks were not run, and why, so a job that can't run them on this machine says so rather
# than passing quietly.
#
# usage: scripts/not-run.sh <job> <reason>
#
# Prints the reason, adds it to the GitHub Actions run's summary, and, on GitHub Actions, as a notice on the job.
set -euo pipefail

[[ $# -eq 2 && -n "$1" && -n "$2" ]] || { sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
job=$1 reason=$2

echo "Not run: $reason."
[[ "${GITHUB_ACTIONS:-}" == true ]] && echo "::notice title=$job::Not run: $reason."
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  printf '### %s\n\nNot run: %s.\n' "$job" "$reason" >> "$GITHUB_STEP_SUMMARY"
fi
