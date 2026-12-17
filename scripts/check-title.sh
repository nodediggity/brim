#!/usr/bin/env bash
# Checks a pull request's title against CONTRIBUTING's guide: a plain sentence, not a commit message. Prints each
# problem and exits 1 when there's one.
#
# usage: scripts/check-title.sh <title>
set -euo pipefail

[[ $# -eq 1 ]] || { sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
title=$1

problems=()
[[ ! "$title" =~ ^[A-Za-z]+(\([^\)]*\))?!?:\  ]] \
  || problems+=("reads like a commit message: drop the \"${BASH_REMATCH[0]% }\" prefix")
[[ ! "$title" =~ ^[a-z] ]] || problems+=("starts with a lowercase letter")
[[ "$title" != *. ]] || problems+=("ends with a full stop")
(( ${#title} <= 72 )) || problems+=("is ${#title} characters, over 72")

(( ${#problems[@]} == 0 )) && exit 0
echo "The title \"$title\":" >&2
printf -- '- %s\n' "${problems[@]}" >&2
echo "See https://github.com/nodediggity/brim/blob/main/CONTRIBUTING.md#pull-requests-and-issues" >&2
exit 1
