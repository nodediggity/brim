# Brim

[![CI](https://img.shields.io/github/actions/workflow/status/nodediggity/brim/ci.yml?branch=main&style=flat-square&label=CI)](https://github.com/nodediggity/brim/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/nodediggity/brim?style=flat-square&color=0a0a0c)](https://github.com/nodediggity/brim/releases/latest)
[![macOS 27+](https://img.shields.io/badge/macOS-27%2B_·_Apple_silicon-0a0a0c?style=flat-square)](#requirements)
[![Homebrew](https://img.shields.io/badge/brew-nodediggity%2Ftap%2Fbrim-orange?style=flat-square)](https://github.com/nodediggity/homebrew-tap)
[![Website](https://img.shields.io/badge/site-brim.bar-1f6feb?style=flat-square)](https://brim.bar)
[![License: MIT](https://img.shields.io/github/license/nodediggity/brim?style=flat-square&color=6e5aff)](LICENSE)

> A menu bar meter for your on-device model's 4,096-token context window.

Apps that use Apple's Foundation Models share a context window of 4,096 tokens between instructions, tools, output formats and every turn so far. Brim watches the apps you run in the iOS Simulator, and the [`brim` command](docs/command-line.md) also runs Mac apps. Request by request, it shows how full each session is, what is using it and how many turns are left. You don't add anything to your app, and Brim makes no network connections.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/popover-dark.png">
  <img src="docs/images/popover-light.png" alt="Brim's popover below its menu bar glyph, watching four sessions in three apps: one at 64%, one critical and one out of context" width="456">
</picture>
</p>

## Install

Install Brim with [Homebrew](https://brew.sh):

```sh
brew install --cask nodediggity/tap/brim
```

Or download `Brim-<version>.dmg` from the [latest release](https://github.com/nodediggity/brim/releases/latest), open it and drag Brim to Applications. Brim is signed with a Developer ID and notarised by Apple, so it opens without a warning, even on a Mac that's offline.

Brim appears in the menu bar, and Homebrew also installs the [`brim` command](docs/command-line.md). Brim doesn't check for updates, so update it with `brew upgrade --cask brim` or by downloading the new release. To remove it and everything it has stored, run `brew uninstall --zap --cask brim`. Without Homebrew, quit Brim, delete it from Applications and delete `~/Library/Containers/bar.brim.app`. If you had Brim 0.9.1 or earlier, delete `~/Library/Containers/sh.brim.app` too.

## Requirements

- macOS 27 or later, on Apple silicon, with Apple Intelligence on.
- Xcode 27, with an iOS 27 simulator runtime. The simulator uses your Mac's model, so their major versions must match. Mac apps in the `brim` command need no simulator.

## Try it

`BrimDemo` is an app in this repository that uses Foundation Models and never talks to Brim, so Brim sees it as it would see yours. With Brim running and a simulator booted:

```sh
xcodebuild -project BrimApp.xcodeproj -scheme BrimDemo -destination 'generic/platform=iOS Simulator' -derivedDataPath .build build
xcrun simctl install booted .build/Build/Products/Debug-iphonesimulator/BrimDemo.app
xcrun simctl launch --console-pty booted bar.brim.BrimDemo -scenario demo
```

The `demo` scenario runs three sessions at once. One ends partway, and one fills its context until it overflows. [The demo app](docs/demo-app.md) lists the other scenarios.

BrimDemo runs on the Mac too. Brim itself shows only simulator apps for now, so check it with the `brim` command:

```sh
xcodebuild -project BrimApp.xcodeproj -scheme BrimDemo -destination 'platform=macOS' -derivedDataPath .build build
open .build/Build/Products/Debug/BrimDemo.app
brim run .build/Build/Products/Debug/BrimDemo.app --requests 1 -- -scenario single-turn
```

## Documentation

- [Usage](docs/usage.md): the menu bar, the popover, sessions and Settings.
- [The Inspector, Compare and Export](docs/inspector-and-compare.md): a session request by request, two runs side by side, and saving a session.
- [The command line](docs/command-line.md): checking what a run used from a script or a coding agent, for simulator and Mac apps.
- [How it works](docs/how-it-works.md): the simulator's log, the probe, and how exact each number is.
- [Troubleshooting](docs/troubleshooting.md): when sessions don't appear, or the model isn't available.
- [Privacy](docs/privacy.md): what Brim reads and stores. Nothing leaves your Mac.
- [How Brim is built](https://brim.bar/reference/): its DocC catalogues, for contributors.

## Building from source

```sh
git clone https://github.com/nodediggity/brim.git
cd brim
scripts/bootstrap.sh
xcodebuild build -project BrimApp.xcodeproj -scheme CI_macOS \
  -destination 'platform=macOS' -derivedDataPath .build -quiet
open .build/Build/Products/Debug/Brim.app
```

A build of your own is signed for your Mac only. To sign it with your own team, set `DEVELOPMENT_TEAM` in `Config/Local.xcconfig`, which `scripts/bootstrap.sh` creates.

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) covers setting up, testing and opening a pull request. CI builds and tests every change on macOS 27, and checks the probe on each iOS 27 runtime.

## License

[MIT](LICENSE)
