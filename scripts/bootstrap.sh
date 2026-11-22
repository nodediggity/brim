#!/usr/bin/env bash
# Sets up a fresh checkout: creates Config/Local.xcconfig from the example.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f Config/Local.xcconfig ]]; then
  cp Config/Local.xcconfig.example Config/Local.xcconfig
  echo "✓ Created Config/Local.xcconfig — set DEVELOPMENT_TEAM there to sign with your team (optional for local builds)"
else
  echo "✓ Config/Local.xcconfig exists"
fi
