# Releasing

For maintainers. A release is a version tag on `main`:

1. In a pull request, set `MARKETING_VERSION` in `Config/Base.xcconfig` to the new version, as `x.y.z`.
2. Once it's merged, tag the merge and push the tag:

   ```sh
   git switch main && git pull
   git tag v0.9.0 && git push origin v0.9.0
   ```

3. Approve the Release run on the Actions tab when it asks; its secrets are in the `release` environment, which waits for the owner's approval. Only admins can create `v*` tags.

The workflow builds Brim with the Developer ID, runs `scripts/release.sh` to notarise and staple the app and its disk image, publishes the GitHub release with `Brim-<version>.dmg` and its checksum, and writes the cask with `scripts/cask.sh` to [nodediggity/homebrew-tap](https://github.com/nodediggity/homebrew-tap). The tag must match `MARKETING_VERSION`, or `release.sh` stops before building.

To make a release on your own Mac without publishing it, with a Developer ID in the keychain and a `notarytool` profile named `brim-notary`:

```sh
BRIM_TEAM=<team id> scripts/release.sh 0.9.0 .build/release-0.9.0
```

The `release` environment holds `DEVELOPER_ID_P12` (the identity and its key, base64), `DEVELOPER_ID_P12_PASSWORD`, `NOTARY_KEY` (an App Store Connect API key's `.p8`), `NOTARY_KEY_ID`, `NOTARY_ISSUER` and `TAP_DEPLOY_KEY` (a deploy key that can write to the tap), and the variable `APPLE_TEAM_ID`.

