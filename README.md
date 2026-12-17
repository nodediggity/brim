# Brim

[![CI](https://github.com/nodediggity/brim/actions/workflows/ci.yml/badge.svg)](https://github.com/nodediggity/brim/actions/workflows/ci.yml)

> A menu bar meter for your on-device model's 4,096-token context window.

Apps that use Apple's Foundation Models share a context window of 4,096 tokens between instructions, tools, output formats and every turn so far. Brim watches the apps you run in the iOS Simulator and shows, request by request, how full each session is, what is using it, and how many turns are left. It needs nothing added to your app, and it makes no network connections.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/popover-dark.png">
  <img src="docs/images/popover-light.png" alt="Brim's popover watching three sessions of BrimDemo, one of them out of context" width="360">
</picture>
</p>

## Documentation

- [Usage](docs/usage.md): the menu bar, sessions, where tokens go, comparing runs, the Inspector and Settings
- [How it works](docs/how-it-works.md): the simulator's log, the probe, and how exact each number is
- [Troubleshooting](docs/troubleshooting.md): when sessions don't appear, or the model isn't available
- [Privacy](docs/privacy.md): what Brim reads and stores, and that nothing leaves your Mac
- [How Brim is built](https://nodediggity.github.io/brim/): its DocC catalogues, for contributors

## Getting Started

Install Brim with [Homebrew](https://brew.sh):

```sh
brew install --cask nodediggity/tap/brim
```

Or download `Brim-<version>.dmg` from the [latest release](https://github.com/nodediggity/brim/releases/latest), open it, and drag Brim to Applications. Brim is signed with a Developer ID and notarised by Apple, so it opens without a warning, even on a Mac that's offline.

Brim appears in the menu bar. It doesn't check for updates: `brew upgrade --cask brim` updates it, or download the new release. To remove it and everything it has stored, `brew uninstall --zap --cask brim`, or quit it, delete it from Applications and delete `~/Library/Containers/sh.brim.app`.

### Building from source

```sh
git clone https://github.com/nodediggity/brim.git
cd brim
scripts/bootstrap.sh
xcodebuild build -project BrimApp.xcodeproj -scheme CI_macOS -configuration Release \
  -destination 'platform=macOS' -derivedDataPath .build -quiet
open .build/Build/Products/Release/Brim.app
```

A build of your own is signed for your Mac only; to sign with your own team, set it in `Config/Local.xcconfig`, which `scripts/bootstrap.sh` creates.

## Requirements

- macOS 27 or later, on Apple silicon, with Apple Intelligence on
- Xcode 27, with an iOS 27 simulator runtime: the simulator uses your Mac's model, so their major versions must match

CI builds and tests every change on macOS 27, and checks the probe on each iOS 27 runtime.

## Common Tasks

Try Brim with `BrimDemo`, an app in this repository that uses Foundation Models and never talks to Brim, so Brim sees it as it would see yours. Boot a simulator, then:

```sh
xcodebuild -project BrimApp.xcodeproj -scheme BrimDemo -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build build
xcrun simctl install booted .build/Build/Products/Debug-iphonesimulator/BrimDemo.app
xcrun simctl launch --console-pty booted sh.brim.BrimDemo -scenario demo
```

The `demo` scenario runs three sessions at once: one ends partway, and one fills its context until it overflows. See [Usage](docs/usage.md#the-demo-app) for its other scenarios.

## Contributing

Building, testing and pull request guidance lives in [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
