#!/usr/bin/env bash
# Makes a 1440 × 900 point virtual display at 2× the main display, for the view snapshots on CI machines, whose one
# display is 1×. It stays until its process ends, as the job does.
#
# usage: scripts/virtual-display.sh
#
# Builds scripts/virtual-display.m into .build, starts it, and waits up to 20 s for the main display to be 2×.
# Exits 1, with its log, when it isn't. Not for your own Mac, where it would become the main display.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# -eq 0 ]] || { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }

mkdir -p .build
clang -fobjc-arc -framework AppKit scripts/virtual-display.m -o .build/virtual-display
nohup .build/virtual-display > .build/virtual-display.log 2>&1 &

main_scale() { swift -e 'import AppKit; print((NSScreen.main?.backingScaleFactor ?? 0).formatted())'; }
for _ in $(seq 1 10); do
  if [[ "$(main_scale)" == 2 ]]; then
    cat .build/virtual-display.log
    exit 0
  fi
  sleep 2
done
echo "error: the main display isn't 2×" >&2
cat .build/virtual-display.log >&2
exit 1
