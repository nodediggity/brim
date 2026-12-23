# Releasing

A release is a version tag on `main`.

1. In a pull request, set `MARKETING_VERSION` in `Config/Base.xcconfig` to the new version, as `x.y.z`. To give the release written notes, add them as `release-notes/<version>.md`.
2. Once it's merged, tag the merge and push the tag:

   ```sh
   git switch main && git pull
   git tag v0.9.0 && git push origin v0.9.0
   ```

3. Approve the Release run on the Actions tab when it asks. Its secrets are in the `release` environment, which waits for the owner's approval. Only admins can create `v*` tags.

## What the workflow does

1. It checks that the tag is on `main`.
2. `scripts/release.sh` builds Brim with the Developer ID, then notarises and staples the app and its disk image. It stops before building if the tag doesn't match `MARKETING_VERSION`.
3. The workflow publishes the GitHub release, with `Brim-<version>.dmg` and its checksum. Its notes are the version's written notes, from `scripts/release-notes.sh`, then GitHub's list of the pull requests since the last release.
4. `scripts/cask.sh` writes the cask to [nodediggity/homebrew-tap](https://github.com/nodediggity/homebrew-tap).

## A release on your own Mac

To make a release without publishing it, you need a Developer ID in the keychain and a `notarytool` profile named `brim-notary`:

```sh
BRIM_TEAM=<team id> scripts/release.sh 0.9.0 .build/release-0.9.0
```

## The secrets

The `release` environment holds these secrets, and the variable `APPLE_TEAM_ID`:

| Secret | What it is |
|---|---|
| `DEVELOPER_ID_P12` | The Developer ID identity and its key, in base64. |
| `DEVELOPER_ID_P12_PASSWORD` | The password of that file. |
| `NOTARY_KEY` | An App Store Connect API key's `.p8`. |
| `NOTARY_KEY_ID`, `NOTARY_ISSUER` | That key's ID and issuer. |
| `TAP_DEPLOY_KEY` | A deploy key that can write to the tap. |
