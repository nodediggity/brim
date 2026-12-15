# Contributing to Brim

## Set up

You need an Apple silicon Mac and the Xcode the project is built with. To run Brim against a real app, you also need Apple Intelligence on and a simulator runtime with the same major version as macOS.

```sh
scripts/bootstrap.sh
```

It creates `Config/Local.xcconfig` from the example. Set `DEVELOPMENT_TEAM` there to sign with your team, and `BUNDLE_ID_PREFIX` to use your own bundle identifiers.

## Build and test

```sh
xcodebuild test -project BrimApp.xcodeproj -scheme CI_macOS -destination 'platform=macOS'
```

It must pass with no warnings. The `CI_macOS` scheme builds Brim, `BrimCore`, the probe (`BrimProbeCore`, `BrimProbeHooks` and its library, `BrimProbe`) and their tests; `BrimDemo` has its own scheme.

## Running an app with the probe

```sh
scripts/launch-with-probe.sh <bundle-id> [udid|booted] [-- app arguments…]
```

It builds the probe's library if needed and launches the installed app on a booted simulator with the probe injected, for that launch only. With Brim running, its sessions appear there; the script's usage lists its options. Set `BRIM_CAPTURE_TEXT=1` to have the probe send each request's prompt and response; Brim shows and stores them only while its capture setting is on.

An app already running can be relaunched with the probe from Brim's popover instead: the button on its app card, or Relaunch \<app\> with Probe in a session's ⋯ menu. Brim passes its capture setting as it is then. It can't pass the app's launch arguments, as the sandbox can't read them, so an app that needs them is launched with the script or from its scheme. Only simulator apps can be relaunched. `BrimCore`'s catalogue describes the relaunch and the capture in full, in *Relaunching with the probe and capturing text*.

## Supporting a new runtime

The probe rebinds `LanguageModelSession`'s initialisers by their mangled names, listed per runtime in `BrimProbe/SymbolTable.json`.

1. Run `scripts/dump-fm-symbols.sh`. It writes Foundation Models' exported symbols, raw and demangled, to `traces/`: from each installed simulator runtime that has the framework as its own file, and from the Simulator SDK.
2. Add the runtime's entry to the table, with each initialiser's mangled name, whether it throws, whether it's generic, and whether it's hooked.
3. Extend `ShippedSymbolTableTests` so the new entry is selected.

A new major version also needs the trampolines and the error hook checked on it, with a live run of `BrimDemo`, before the probe's guard lets it run there. `BrimProbeCore`'s catalogue explains why.

## Documentation

`BrimCore`'s documentation is a DocC catalogue, `BrimCore/BrimCore.docc`: how Brim is put together and why, area by area. The probe's framework has its own, `BrimProbeCore/BrimProbeCore.docc`. Build them with:

```sh
xcodebuild docbuild -project BrimApp.xcodeproj -scheme CI_macOS -destination 'platform=macOS' -derivedDataPath .build
open .build/Build/Products/Debug/BrimCore.doccarchive
open .build/Build/Products/Debug/BrimProbeCore.doccarchive
```

Or use Product > Build Documentation in Xcode.

Keep comments in the code few: a one-line summary on each public type, and otherwise only a reason or contract the code can't show. Explanations go in the catalogue.

## Commit messages

Commit message should adhere to the [`Conventional Commits`](https://www.conventionalcommits.org/en/v1.0.0/) style and be structured as follows:

Format: `<type>(<scope>): <subject>`

`<scope>` is optional

### Example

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
