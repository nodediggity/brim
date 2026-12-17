#!/usr/bin/env bash
# Reruns a run's failed jobs when GitHub found no machine for some of them and that is the only reason it failed,
# for at most three attempts in all; otherwise says why it leaves the run.
#
# usage: GH_REPO=owner/repo scripts/retry-cancelled.sh <run-id>
#
# A job counts when it was cancelled with GitHub's "not acquired by Runner" annotation; the `test` gate failing
# because of such jobs counts too. Any other failure or cancellation leaves the run for a person.
set -euo pipefail

[[ $# -eq 1 ]] || { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
run=$1
max_attempts=3

attempt=$(gh api "repos/$GH_REPO/actions/runs/$run" | jq -r .run_attempt)
if (( attempt >= max_attempts )); then
  echo "Leaving run $run: it's on attempt $attempt of $max_attempts." >&2
  exit 0
fi

jobs=$(gh api --paginate "repos/$GH_REPO/actions/runs/$run/attempts/$attempt/jobs" | jq -s '[.[].jobs[]]')

untaken=() others=()
while IFS=$'\t' read -r id conclusion name; do
  if [[ "$conclusion" == cancelled ]] \
    && gh api "repos/$GH_REPO/check-runs/$id/annotations" | jq -e 'any(.[]; .message | contains("not acquired by Runner"))' > /dev/null; then
    untaken+=("$name")
  elif [[ "$conclusion" == failure && ( "$name" == test || "$name" == *" / test" ) ]]; then
    continue
  else
    others+=("$name")
  fi
done < <(jq -r '.[] | select(.conclusion | IN("failure", "cancelled", "timed_out", "startup_failure")) | [.id, .conclusion, .name] | @tsv' <<< "$jobs")

joined() { local IFS=, list; list="$*"; echo "${list//,/, }"; }

if (( ${#others[@]} > 0 )); then
  echo "Leaving run $run: $(joined "${others[@]}") failed or stopped for another reason." >&2
elif (( ${#untaken[@]} == 0 )); then
  echo "Leaving run $run: no job was left without a machine." >&2
else
  echo "Rerunning run $run's failed jobs, as no machine took $(joined "${untaken[@]}") (attempt $attempt of $max_attempts)." >&2
  gh run rerun "$run" --failed
fi
