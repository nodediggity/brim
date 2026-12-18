# Contributing

Thanks for helping out. Brim is a menu bar app for developers using Apple's Foundation Models, with a probe that runs inside apps in the iOS Simulator. It has no dependencies beyond Apple's frameworks, makes no network connections, and is tested throughout, and we'd like to keep it that way.

Everyone taking part agrees to the [code of conduct](CODE_OF_CONDUCT.md). Report a security problem privately, as [SECURITY.md](SECURITY.md) says, not in an issue.

## Building and testing

### Set up

You need an Apple silicon Mac with a Retina (2×) display, and the Xcode the project is built with. The view snapshots are made at 2×, and match only on a 2× main display. To run Brim against a real app, you also need Apple Intelligence on and a simulator runtime with the same major version as macOS.

```sh
scripts/bootstrap.sh
```

It creates `Config/Local.xcconfig` from the example. Set `DEVELOPMENT_TEAM` there to sign with your team, and `BUNDLE_ID_PREFIX` to use your own bundle identifiers.

### Build and test

```sh
xcodebuild test -project BrimApp.xcodeproj -scheme CI_macOS -destination 'platform=macOS'
scripts/view-snapshots.sh
```

Both must pass with no warnings. The `CI_macOS` scheme builds Brim, `BrimCore`, the probe (`BrimProbeCore`, `BrimProbeHooks` and its library, `BrimProbe`) and their tests; `BrimDemo` has its own scheme. Its tests are split into three test plans, in `TestPlans/`:

- **`CI_macOS`,** the default: every test that runs on any Mac.
- **`Snapshots`:** the view snapshots, which need a 2× main display. `scripts/view-snapshots.sh` runs them, or says they were not run and why.
- **`Golden`:** the golden test, which needs the model and is run by `scripts/probe-golden.sh`.

A test that needs a 2× display, as a view snapshot does, goes in `Snapshots` and is skipped from `CI_macOS`; a test checks they agree.

### Continuous integration

Every pull request, and every push to `main`, runs `.github/workflows/ci.yml`. Three of its jobs run on GitHub's `xcode-27` machines (macOS 27, Apple silicon), and the rest on Linux:

| Job | What it checks |
|---|---|
| Versions | Says which Xcode and iOS runtime the jobs use: the machine's default Xcode and its newest runtime. Runs on Linux; only the nightly asks a Mac for its full list. |
| Build and test | `CI_macOS` builds and its default test plan passes, with warnings as errors, with the machine's default Xcode. When a test fails, the result bundle is kept as the run's artifact. |
| Probe on the newest iOS | On the newest iOS 27 runtime the machine has (the nightly tries each from 27.1), the probe loads into `BrimDemo`, connects and hooks the runtime (`scripts/probe-smoke.sh`). On a major newer than its symbol table, the probe turning itself off and saying so passes. |
| Checks | The short checks, as steps on one machine. Each runs even when one before it failed, and the job fails if any did. |
| Scripts | ShellCheck passes on `scripts/`. Runs on Linux. |
| test | Every job above passed. It's the check a pull request needs. |
| Pages | On `main`, once `test` passed and the repository is public, publishes the site the Docs step built to GitHub Pages. Skipped otherwise; not part of `test`. |

The Checks job's steps, in order:

| Step | What it checks |
|---|---|
| Format | Every Swift file is formatted, by the machine's swift-format (`scripts/format.sh --check`). |
| Docs | The DocC catalogues build with warnings as errors, as one site (`scripts/docs-site.sh`), kept as the run's Pages artifact when they do. |
| Entitlements | Brim, built for release, is signed with exactly the entitlements it ships with (`scripts/check-entitlements.sh`). |
| Model integration | The golden runs match, each tried twice at most, when the machine can run the model (`scripts/model-integration.sh`). On a machine that can't, it passes and says it didn't run them, and why. |
| View snapshots | The `Snapshots` plan passes on a 2× display. GitHub's machines have only a 1× one, so the step before it makes a 2× virtual display the main one (`scripts/virtual-display.sh`); it goes last for that reason. On a machine without a 2× display, `scripts/view-snapshots.sh` passes and says it didn't run them, in the run's summary and as a notice. When a snapshot fails, the result bundle is kept as the run's artifact. |

When GitHub finds no machine for a job within 15 minutes, it cancels the job with "not acquired by Runner", and `test` fails for want of it. `.github/workflows/retry.yml` then reruns the failed jobs, up to three attempts in all, when that is the only reason a CI or nightly run failed (`scripts/retry-cancelled.sh`); a run with any other failure is left for you. Otherwise, use Re-run failed jobs on the run's page.

A pull request also runs `.github/workflows/pull-request.yml`, whose Title check holds its title to [the guide](#pull-requests-and-issues). It runs again when the title is edited.

GitHub's machines are virtual Macs, which can't run the model, so on GitHub the Model integration step always says it was not run, and the golden runs are made on a Mac: run `scripts/model-integration.sh` before merging a change to the probe. A Mac with Apple Intelligence, added as a runner, could run them, with Model integration moved back into a job of its own on that runner. The live runs, with Brim's window, stay by hand.

GitHub's machines have a 1024 × 768 screen at 1×, with no 2× mode, which is why Checks makes its own display before View snapshots. `scripts/virtual-display.sh` uses `CGVirtualDisplay`, a private API, only in CI; Brim doesn't use it. Don't run it on your own Mac, where the virtual display would become your main display. A snapshot matches when each colour channel is within one level of the stored one, as the virtual display's GPU rounds a few pixels differently, and views are drawn with overlay scroll bars, whatever the Mac's setting.

The machines also start with Reduce Motion on, so Build and test turns it off first, for the idle animations, which skip with it on. A run's log says, under Display, the screen and Reduce Motion it ran with.

#### Nightly

`.github/workflows/nightly.yml` runs the same jobs on the newest image, with Versions on a Mac to list every Xcode it has, and builds and tests with each, not only the default, and the probe on every iOS runtime from 27.1, two at a time, so a new Xcode, iOS runtime or macOS update on GitHub's machines shows here before a pull request meets it. It also checks GitHub's list of images (`scripts/check-xcode-images.sh`) and fails when there's an Xcode image newer than the one it runs on: add that image to its `image` list, where it runs beside the current one. It runs daily, and by hand from the Actions tab. A failing run opens an issue labelled `nightly`, or comments on the one that's open, and the next passing run closes it (`scripts/report-nightly.sh`).

A new iOS can change Foundation Models' log lines or the model's behaviour, which nothing on GitHub's machines can see. Run `scripts/model-integration.sh` on a Mac with each new iOS and Xcode.

#### Releases

`.github/workflows/release.yml` releases Brim when a `v<version>` tag is pushed; see [Releasing](#releasing).

## Making changes

- Format your Swift with `scripts/format.sh` (see [Formatting](#formatting)), match the style of the code around your change, and write its tests first: every change to behaviour comes with a test that fails without it.
- Text a user reads comes from the string catalogs, never a literal in the code.
- Keep the docs in step: [`docs/`](docs) for what a user sees, the DocC catalogues for how it's built.
- Brim supports macOS 27 and iOS 27 simulators. Support for macOS 26 would be welcome; say so in an issue before starting.

### Formatting

Swift is formatted by swift-format, which comes with Xcode, using `.swift-format`: 4-space indentation and lines of up to 150 characters.

```sh
scripts/format.sh           # formats every Swift file in place
scripts/format.sh --check   # changes nothing; fails on a file that isn't formatted or breaks a rule
```

Xcode's Editor > Structure > Format File (⌃⇧I) uses the same configuration. CI's Format step runs the check, so a pull request whose Swift isn't formatted can't merge. When a rule is wrong for one place, turn it off there with a `// swift-format-ignore: RuleName` comment on the line before, rather than in `.swift-format`.

The code was formatted in one commit, listed in `.git-blame-ignore-revs`. GitHub's blame skips it; for `git blame` to skip it too:

```sh
git config blame.ignoreRevsFile .git-blame-ignore-revs
```

### Running an app with the probe

```sh
scripts/launch-with-probe.sh <bundle-id> [udid|booted] [-- app arguments…]
```

It builds the probe's library if needed and launches the installed app on a booted simulator with the probe injected, for that launch only. With Brim running, its sessions appear there; the script's usage lists its options. Set `BRIM_CAPTURE_TEXT=1` to have the probe send each request's prompt and response; Brim shows and stores them only while its capture setting is on.

An app already running can be relaunched with the probe from Brim's popover instead: the button on its app card, or Relaunch \<app\> with Probe in a session's ⋯ menu. Brim passes its capture setting as it is then. It can't pass the app's launch arguments, as the sandbox can't read them, so an app that needs them is launched with the script or from its scheme. Only simulator apps can be relaunched. `BrimCore`'s catalogue describes the relaunch and the capture in full, in *Relaunching with the probe and capturing text*.

### The probe's golden test

```sh
scripts/probe-golden.sh [--record] [--stall <ms>] [--capture-text] <udid> <scenario>
```

It runs one of `BrimDemo`'s scenarios on a simulator with the probe, rebuilt first, sending to a private socket rather than to Brim, and compares the events with `BrimProbeCoreTests/Golden/Files/golden-<runtime>-<run>.ndjson`. It exits 1 when they differ, and prints each difference. The model can fail a scenario's request on its own; the script then says the scenario didn't end as expected in `BrimDemo`, compares nothing and exits 1, and the run is simply tried again. It installs `BrimDemo` when the simulator hasn't got it; set `BRIM_DEMO_REINSTALL=1` to install it again. A scenario takes from seconds to a few minutes.

There are golden files for five runs on iOS 27.2: `multi-turn`, `overflow`, `tool-call`, `structured-schema-in-prompt`, and `multi-turn` with `--capture-text`, the run `multi-turn-captured`. Check a change to the probe against each, and `multi-turn` with `--stall 6000` too, which holds the probe's queue 6 s at each request's end. `scripts/model-integration.sh [udid]` runs all of them, trying a failed run once more, on the given simulator or an iPhone on that runtime, a booted one first, and says it didn't run them when this Mac can't run the model.

When the probe's events change on purpose, re-record the runs it affects with `--record`, which writes the golden file and copies the raw capture beside it, as `capture-<runtime>-<run>.ndjson`. Check each new file by reading it, run the scenario again without `--record` to see that it matches, and commit both files. A new runtime gets its own files the same way.

### The sanitizers

```sh
scripts/sanitize-with-probe.sh <udid> <scenario> [app arguments…]
```

It builds `BrimDemo` and the probe with Thread Sanitizer, installs that `BrimDemo`, runs the scenario with the probe and the Main Thread Checker, and prints the number of reports from each, exiting 1 on any. Have Brim running, or `nc -lkU <path>` with `BRIM_SOCKET=<path>`, to take the probe's events. Run it before merging a change to the probe, then put the normal `BrimDemo` back, as with `BRIM_DEMO_REINSTALL=1` on the next golden run.

### Supporting a new runtime

The probe rebinds `LanguageModelSession`'s initialisers by their mangled names, listed per runtime in `BrimProbe/SymbolTable.json`.

1. Run `scripts/dump-fm-symbols.sh`. It writes Foundation Models' exported symbols, raw and demangled, to `traces/`: from each installed simulator runtime that has the framework as its own file, and from the Simulator SDK.
2. Add the runtime's entry to the table, with each initialiser's mangled name, whether it throws, whether it's generic, and whether it's hooked.
3. Extend `ShippedSymbolTableTests` so the new entry is selected.
4. Check the probe hooks it with `scripts/probe-smoke.sh <udid>`, on a simulator of that runtime; CI does the same on each iOS 27 runtime its machines have.
5. Record the golden runs on the new runtime.

A new major version also needs the trampolines and the error hook checked on it, with a live run of `BrimDemo`, before the probe's guard lets it run there. `BrimProbeCore`'s catalogue explains why.

### Documentation

`BrimCore`'s documentation is a DocC catalogue, `BrimCore/BrimCore.docc`: how Brim is put together and why, area by area. The probe's framework has its own, `BrimProbeCore/BrimProbeCore.docc`. Both are published together at [nodediggity.github.io/brim](https://nodediggity.github.io/brim/), from `main`. Build them with:

```sh
xcodebuild docbuild -project BrimApp.xcodeproj -scheme CI_macOS -destination 'platform=macOS' -derivedDataPath .build \
  OTHER_DOCC_FLAGS=--warnings-as-errors
open .build/Build/Products/Debug/BrimCore.doccarchive
open .build/Build/Products/Debug/BrimProbeCore.doccarchive
```

Or use Product > Build Documentation in Xcode. To see the site as it's published, served under `/brim`:

```sh
scripts/docs-site.sh .build/pages/brim
python3 -m http.server --directory .build/pages 8000   # then open http://localhost:8000/brim/
```

Keep comments in the code few: a one-line summary on each public type, and otherwise only a reason or contract the code can't show. Explanations go in the catalogue.

### Commit messages

Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/), one line each: `<type>(<scope>): <subject>`, the scope optional.

#### Example

```
feat: add something new
^--^  ^---------------^
|     |
|     +-> Summary in present tense.
|
+-------> Type: chore, docs, feat, fix, refactor, style, or test.
```

More Examples:

- `feat`: (new feature for the user, not a new feature for build script)
- `fix`: (bug fix for the user, not a fix to a build script)
- `docs`: (changes to the documentation)
- `style`: (formatting, missing semi colons, etc; no production code change)
- `refactor`: (refactoring production code, eg. renaming a variable)
- `test`: (adding missing tests, refactoring tests; no production code change)
- `chore`: (updating grunt tasks etc; no production code change)

### Pull requests and issues

Titles are plain sentences, not commit messages: sentence case, no `type:` prefix, no full stop, about 60 characters and at most 72.

- A pull request's title says what it does, as an instruction.
- An issue's title says what goes wrong, as you see it, or what you'd like.

| | Write | Not |
|---|---|---|
| Pull request | Fix the nightly and limit its slow jobs | ci: fix the nightly, and limit and throttle its slow jobs |
| Pull request | Show when a request fails | feat: say when a request fails, from either source |
| Issue | Settings window stays in memory on nightly runs | The Settings window outlives the app delegate's release test on the nightly |
| Issue | Support macOS 26 hosts | macOS 26? |

A description starts with a summary of one or two sentences, then fills in the template's sections, one point to a bullet. Say what changed and why, not how you got there. The pull request template and the issue forms lay this out.

A pull request's title is checked when it's opened or edited (`scripts/check-title.sh`), and the check must pass before it merges.

## Reporting breakage on a new iOS or macOS

Apple can change Foundation Models' log lines, and the functions the probe hooks, in any release. If Brim stops showing sessions, shows wrong numbers, or the probe turns itself off on a new version, please [open an issue](https://github.com/nodediggity/brim/issues/new/choose) with:

- the output of `sw_vers`, `uname -m`, `xcodebuild -version` and `xcrun simctl list runtimes`
- what Brim shows, and what `scripts/probe-smoke.sh <udid>` prints on that runtime
- the last version that worked

## Releasing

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

## Pull requests

1. Fork and create a branch from `main`.
2. Make your change, then run `scripts/format.sh`, the tests and the view snapshots, as above, with no warnings.
3. Give it a title and description as in [Pull requests and issues](#pull-requests-and-issues), with how you tested it, including your macOS, Xcode and simulator runtime.

A pull request needs the `test` and `Title` checks to pass and a review from the code owner.

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
