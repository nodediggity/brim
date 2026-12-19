#!/usr/bin/env bash
# Writes Brim's Homebrew cask for a release to standard output, for nodediggity/homebrew-tap's Casks/brim.rb.
#
# usage: scripts/cask.sh <version> <sha256>
#
# <version> is the release's, as in its tag without the v; <sha256> is its disk image's, as release.sh writes it.
set -euo pipefail

[[ $# -eq 2 ]] || { sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
version=$1
sha256=$2
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: $version isn't a version like 1.2.3" >&2; exit 1; }
[[ "$sha256" =~ ^[0-9a-f]{64}$ ]] || { echo "error: $sha256 isn't a SHA-256 in lowercase hex" >&2; exit 1; }

cat << CASK
cask "brim" do
  version "$version"
  sha256 "$sha256"

  url "https://github.com/nodediggity/brim/releases/download/v#{version}/Brim-#{version}.dmg"
  name "Brim"
  desc "Menu bar meter for the on-device model's context window in the iOS Simulator"
  homepage "https://github.com/nodediggity/brim"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :golden_gate

  app "Brim.app"
  binary "#{appdir}/Brim.app/Contents/Helpers/brim"

  zap trash: [
    "~/Library/Containers/bar.brim.app",
    "~/Library/Containers/sh.brim.app",
  ]
end
CASK
