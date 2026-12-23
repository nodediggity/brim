# Contributing

Thanks for helping out. Brim has no dependencies beyond Apple's frameworks, makes no network connections and is tested throughout, and we'd like to keep it that way.

Everyone taking part agrees to the [code of conduct](CODE_OF_CONDUCT.md). If you find a security problem, report it privately as [SECURITY.md](SECURITY.md) describes, not in an issue.

## Set up

You need an Apple silicon Mac with a Retina (2×) main display, as the view snapshots are made at 2×, and the Xcode the project is built with. To run Brim against a real app, you also need Apple Intelligence on, and a simulator runtime with the same major version as macOS.

```sh
scripts/bootstrap.sh
```

This creates `Config/Local.xcconfig` from the example. Set `DEVELOPMENT_TEAM` there to sign with your team, and `BUNDLE_ID_PREFIX` to use your own bundle identifiers.

## Build and test

```sh
xcodebuild test -project BrimApp.xcodeproj -scheme BrimApp -destination 'platform=macOS'
scripts/view-snapshots.sh
```

Both must pass with no warnings. The `BrimApp` scheme runs Brim, and builds and tests it with `BrimCore`, the probe and all their tests. CI and the scripts use `CI_macOS`, which has the other test plans too. `BrimDemo` has its own scheme. [Testing](docs/development/testing.md) explains the test plans, the probe's golden test and the sanitizers.

## Make a change

- Write the test first. Every change to behaviour comes with a test that fails without it.
- Match the style of the code around your change.
- Text a user reads comes from the string catalogs, never from a literal in the code.
- Keep code comments few: a one-line summary on each public type, and otherwise only a reason or contract the code can't show. Longer explanations go in the DocC catalogues.
- Keep the docs in step. [`docs/`](docs) describes what a user sees, and the DocC catalogues describe how Brim is built.
- Brim supports macOS 27 and iOS 27 simulators. Support for macOS 26 would be welcome, but please open an issue before you start.

### Formatting

Swift is formatted by swift-format, which comes with Xcode, using `.swift-format`: 4-space indentation and lines of up to 150 characters.

```sh
scripts/format.sh           # formats every Swift file in place
scripts/format.sh --check   # changes nothing; fails on a file that isn't formatted or breaks a rule
```

Xcode's **Editor › Structure › Format File** (⌃⇧I) uses the same configuration, and CI runs the check. If a rule is wrong for one place, turn it off there with a `// swift-format-ignore: RuleName` comment on the line before, rather than in `.swift-format`.

The code was formatted in one commit, listed in `.git-blame-ignore-revs`. GitHub's blame skips it. To make `git blame` skip it too:

```sh
git config blame.ignoreRevsFile .git-blame-ignore-revs
```

### Documentation

`BrimCore/BrimCore.docc` explains how Brim is put together and why. The probe has its own catalogue, `BrimProbeCore/BrimProbeCore.docc`. Both are published at [brim.bar/reference](https://brim.bar/reference/), beside the website in `site/`. To build them:

```sh
xcodebuild docbuild -project BrimApp.xcodeproj -scheme CI_macOS -destination 'platform=macOS' -derivedDataPath .build \
  OTHER_DOCC_FLAGS=--warnings-as-errors
open .build/Build/Products/Debug/BrimCore.doccarchive
open .build/Build/Products/Debug/BrimProbeCore.doccarchive
```

You can also use **Product › Build Documentation** in Xcode. `scripts/check-links.sh` checks every relative link in the markdown.

## Commit messages

Each commit message is one line in the [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) form, `<type>(<scope>): <subject>`. The scope is optional. Write the subject in lower case and the present tense.

| Type | For |
|---|---|
| `feat` | Something new a user can see or do. |
| `fix` | A bug a user would meet. |
| `refactor` | A change to the code that doesn't change what it does. |
| `test` | Tests alone. |
| `docs` | Documentation alone. |
| `ci`, `build` | The workflows, scripts and project settings. |
| `perf`, `style`, `chore` | Speed, formatting, and anything else. |

For example:

```
feat: show when a request fails, from either source
fix(core): give no projection when its step is too large for an integer
```

## Pull requests and issues

1. Fork the repository and create a branch from `main`.
2. Make your change. Run `scripts/format.sh`, the tests and the view snapshots, with no warnings.
3. Open a pull request with a title and description as below. Say how you tested it, including your macOS, Xcode and simulator runtime.

A pull request needs the `test` and `Title` checks to pass, and a review from the code owner.

Titles of pull requests and issues are plain sentences, not commit messages. Use sentence case, with no `type:` prefix and no full stop, in about 60 characters and at most 72. A pull request's title says what it does, as an instruction. An issue's title says what goes wrong, as you see it, or what you'd like.

| | Write | Not |
|---|---|---|
| Pull request | Fix the nightly and limit its slow jobs | ci: fix the nightly, and limit and throttle its slow jobs |
| Pull request | Show when a request fails | feat: say when a request fails, from either source |
| Issue | Settings window stays in memory on nightly runs | The Settings window outlives the app delegate's release test on the nightly |
| Issue | Support macOS 26 hosts | macOS 26? |

`scripts/check-title.sh` checks a pull request's title when it's opened or edited.

A description starts with a summary of one or two sentences, then fills in the template's sections, one point to a bullet. Say what changed and why, not how you got there.

## Reporting breakage on a new iOS or macOS

Apple can change Foundation Models' log lines, and the functions the probe hooks, in any release. If Brim stops showing sessions, shows wrong numbers, or the probe turns itself off on a new version, please [open an issue](https://github.com/nodediggity/brim/issues/new/choose) with:

- the output of `sw_vers`, `uname -m`, `xcodebuild -version` and `xcrun simctl list runtimes`;
- what Brim shows, and what `scripts/probe-smoke.sh <udid>` prints on that runtime;
- the last version that worked.

## For maintainers

The maintainers' guides are in `docs/development/`: [testing](docs/development/testing.md), [CI](docs/development/ci.md), [releasing](docs/development/releasing.md) and [the probe](docs/development/probe.md).

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
