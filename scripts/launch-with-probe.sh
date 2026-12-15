#!/usr/bin/env bash
# Launches an installed simulator app with Brim's probe injected. The app is unmodified: the probe arrives
# through DYLD_INSERT_LIBRARIES for this launch only.
#
# usage: scripts/launch-with-probe.sh <bundle-id> [udid|booted] [-- app arguments…]
#
# Builds libBrimProbe.dylib into .build/probe if needed (BRIM_PROBE_REBUILD=1 forces it). The probe finds
# Brim's socket in its container; set BRIM_SOCKET to send elsewhere, as to `nc -lU <path>` for a quick look.
# Set BRIM_CAPTURE_TEXT=1 for the probe to send each request's prompt and response, which Brim keeps only while
# its capture setting is on. Set BRIM_CONSOLE=1 to attach the app's stdout and stderr, and
# SIMCTL_CHILD_<NAME>=<value> to give the app any other variable, such as SIMCTL_CHILD_BRIM_PROBE_THROW_HOOK=0.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# -ge 1 && "$1" != -* ]] || { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 64; }
bundle_id=$1; shift
udid=booted
if [[ $# -gt 0 && "$1" != "--" ]]; then
  [[ "$1" != -* ]] || { echo "error: app arguments go after --, as in: $0 $bundle_id booted -- $*" >&2; exit 64; }
  udid=$1; shift
fi
[[ "${1:-}" == "--" ]] && shift

probe=".build/probe/Debug-iphonesimulator/libBrimProbe.dylib"
if [[ ! -f "$probe" || "${BRIM_PROBE_REBUILD:-}" == 1 ]]; then
  echo "Building BrimProbe…"
  xcodebuild -project BrimApp.xcodeproj -target BrimProbe -configuration Debug -sdk iphonesimulator \
    ARCHS=arm64 SYMROOT="$PWD/.build/probe" OBJROOT="$PWD/.build/probe/obj" build -quiet
fi
probe="$(cd "$(dirname "$probe")" && pwd)/$(basename "$probe")"

socket=()
if [[ -n "${BRIM_SOCKET:-}" ]]; then
  if (( ${#BRIM_SOCKET} >= 104 )); then
    echo "error: BRIM_SOCKET is ${#BRIM_SOCKET} bytes; Unix sockets allow fewer than 104." >&2
    exit 1
  fi
  mkdir -p "$(dirname "$BRIM_SOCKET")"
  socket=(env "SIMCTL_CHILD_BRIM_SOCKET=$BRIM_SOCKET")
fi

capture=()
[[ -n "${BRIM_CAPTURE_TEXT:-}" ]] && capture=(env "SIMCTL_CHILD_BRIM_CAPTURE_TEXT=$BRIM_CAPTURE_TEXT")

console=()
[[ "${BRIM_CONSOLE:-}" == 1 ]] && console=(--console-pty)

echo "Launching $bundle_id on $udid with $probe"
SIMCTL_CHILD_DYLD_INSERT_LIBRARIES="$probe" \
  ${socket[@]+"${socket[@]}"} ${capture[@]+"${capture[@]}"} xcrun simctl launch ${console[@]+"${console[@]}"} --terminate-running-process "$udid" "$bundle_id" "$@"
