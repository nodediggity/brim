#!/usr/bin/env bash
# Builds, signs and notarises a Brim release: Brim-<version>.dmg in <folder>, with its SHA-256 beside it.
#
# usage: BRIM_TEAM=<team id> scripts/release.sh <version> <folder>
#
# <version> must be MARKETING_VERSION in Config/Base.xcconfig, the tree must have no changes, and <folder> must not
# exist. Signs with the keychain's Developer ID Application identity for BRIM_TEAM, and notarises with the keychain
# profile BRIM_NOTARY_PROFILE (brim-notary by default), or with an API key: BRIM_NOTARY_KEY (the .p8's path),
# BRIM_NOTARY_KEY_ID and BRIM_NOTARY_ISSUER. Checks every signature before notarising, and the stapled image after.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# -eq 2 ]] || { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
version=$1
folder=$2
fail() { echo "error: $*" >&2; exit 1; }

project=$(sed -n 's/^MARKETING_VERSION = //p' Config/Base.xcconfig)
[[ "$version" == "$project" ]] || fail "$version isn't the project's version, $project, in Config/Base.xcconfig"
[[ -z "$(git status --porcelain)" ]] || fail "the tree has changes; release from a clean checkout"
[[ ! -e "$folder" ]] || fail "$folder exists"
team=${BRIM_TEAM:-}
[[ -n "$team" ]] || fail "set BRIM_TEAM to the Apple team whose Developer ID signs the release"
if [[ -n "${BRIM_NOTARY_KEY:-}" ]]; then
  notary=(--key "$BRIM_NOTARY_KEY" --key-id "${BRIM_NOTARY_KEY_ID:?}" --issuer "${BRIM_NOTARY_ISSUER:?}")
else
  notary=(--keychain-profile "${BRIM_NOTARY_PROFILE:-brim-notary}")
fi

mkdir -p "$folder"
derived="$folder/build"
app="$derived/Build/Products/Release/Brim.app"
dmg="$folder/Brim-$version.dmg"

echo "Building Brim ${version}…"
xcodebuild build -project BrimApp.xcodeproj -scheme CI_macOS -configuration Release -destination 'platform=macOS' \
  -derivedDataPath "$derived" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="$team" CODE_SIGN_IDENTITY="Developer ID Application" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS=--timestamp -quiet

echo "Checking its signatures…"
scripts/check-entitlements.sh "$app"
for code in "$app" "$app/Contents/Helpers/brim" "$app/Contents/Frameworks/BrimCore.framework" \
  "$app/Contents/Resources/Probe/libBrimProbe.dylib" "$app/Contents/Resources/Probe/macOS/libBrimProbe.dylib"; do
  name=${code#"$derived/Build/Products/Release/"}
  if grep -q get-task-allow < <(codesign -d --entitlements - --xml "$code" 2> /dev/null); then
    fail "$name carries com.apple.security.get-task-allow, which notarisation refuses"
  fi
  details=$(codesign -dvv "$code" 2>&1)
  if ! grep -q "^Authority=Developer ID Application: .* ($team)$" <<< "$details" || ! grep -q "^Timestamp=" <<< "$details"; then
    fail "$name isn't signed with Developer ID and a timestamp"
  fi
done
codesign --verify --deep --strict "$app"
identity=$(codesign -dvv "$app" 2>&1 | sed -n 's/^Authority=\(Developer ID Application: .*\)$/\1/p' | head -1)

# A disk image of the app, signed.
make_image() {
  local staging="$folder/dmg"
  rm -rf "$staging" "$dmg"
  mkdir "$staging"
  ditto "$app" "$staging/Brim.app"
  ln -s /Applications "$staging/Applications"
  hdiutil create -volname "Brim $version" -srcfolder "$staging" -fs HFS+ -format UDZO -quiet "$dmg"
  rm -rf "$staging"
  codesign --sign "$identity" --timestamp "$dmg"
}

notarise() {
  local result status
  result=$(xcrun notarytool submit "$dmg" "${notary[@]}" --wait --timeout 30m --output-format json)
  status=$(jq -r .status <<< "$result")
  if [[ "$status" != Accepted ]]; then
    xcrun notarytool log "$(jq -r .id <<< "$result")" "${notary[@]}" >&2 || true
    fail "notarisation ended $status"
  fi
}

# The app is stapled too, from the first image's ticket, so it opens on a Mac that's offline the first time.
echo "Notarising the app…"
make_image
notarise
xcrun stapler staple "$app"

echo "Making and notarising $(basename "$dmg")…"
make_image
notarise
xcrun stapler staple "$dmg"
spctl --assess --type open --context context:primary-signature --verbose "$dmg"

(cd "$folder" && shasum -a 256 "$(basename "$dmg")") > "$dmg.sha256"
echo "✓ $dmg, notarised and stapled; sha256 $(cut -d' ' -f1 "$dmg.sha256")"
