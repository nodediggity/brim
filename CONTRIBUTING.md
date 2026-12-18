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

Both must pass with no warnings. The `CI_macOS` scheme builds Brim, `BrimCore`, the probe (`BrimProbeCore`, `BrimProbeHooks` and its library, `BrimProbe`) and their tests; `BrimDemo` has its own scheme. Its tests are split into three test plans, described in [Testing](docs/development/testing.md).

Maintainers' guides to [testing](docs/development/testing.md), [CI](docs/development/ci.md), [releasing](docs/development/releasing.md) and [the probe](docs/development/probe.md) are in `docs/development/`.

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

## Pull requests

1. Fork and create a branch from `main`.
2. Make your change, then run `scripts/format.sh`, the tests and the view snapshots, as above, with no warnings.
3. Give it a title and description as in [Pull requests and issues](#pull-requests-and-issues), with how you tested it, including your macOS, Xcode and simulator runtime.

A pull request needs the `test` and `Title` checks to pass and a review from the code owner.

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
