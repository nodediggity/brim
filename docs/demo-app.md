# The demo app

`BrimDemo`, in this repository, is an app for iOS and the Mac that uses Foundation Models. It never talks to Brim, so Brim sees it as it would see your app. Tap a scenario in the app, or launch one from the command line. The app prints each result with a `[BrimDemo]` prefix.

## Building and launching it

Boot a simulator, then:

```sh
xcodebuild -project BrimApp.xcodeproj -scheme BrimDemo -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build build
xcrun simctl install booted .build/Build/Products/Debug-iphonesimulator/BrimDemo.app
xcrun simctl launch --console-pty booted bar.brim.BrimDemo -scenario demo
```

The bundle identifier follows `BUNDLE_ID_PREFIX` in `Config/Local.xcconfig`.

To watch two simulators side by side, install and launch the app on each. Give each simulator's UDID, from `xcrun simctl list devices booted`, in place of `booted`.

## On the Mac

BrimDemo also runs on the Mac, sandboxed and with the hardened runtime, as a new Mac app is. Brim itself shows only simulator apps for now, so use the [`brim` command](command-line.md#mac-apps):

```sh
xcodebuild -project BrimApp.xcodeproj -scheme BrimDemo -destination 'platform=macOS' -derivedDataPath .build build
open .build/Build/Products/Debug/BrimDemo.app
brim run .build/Build/Products/Debug/BrimDemo.app --requests 1 -- -scenario single-turn
```

Opening it once first gives the sandboxed app its container, where `brim` puts the probe's socket. Quit it before the run, or let `brim` quit it.

## Scenarios

| Scenario | What it shows |
|---|---|
| `single-turn` | A baseline request: instructions, prompt and response. |
| `multi-turn` | The context growing across five turns. |
| `structured-schema-in-prompt` | The overhead of a `@Generable` schema in the prompt. |
| `structured-schema-omitted` | The saving from `includeSchemaInPrompt: false`. |
| `tool-call` | A tool's definition, and its output in the transcript. |
| `long-instructions` | Instructions taking most of the window. |
| `overflow` | A session driven past its context size. |
| `demo` | Three sessions at once: a chat, a tagging session that ends partway, and one that fills its context until it overflows. |

## Launch arguments

| Argument | What it does |
|---|---|
| `-scenario <name>` | Runs one scenario. |
| `-runAllScenarios YES` | Runs every scenario, with the demo last. |
| `-scenarioDelay <seconds>` | Waits before starting, so that a tool such as `xctrace` can attach first. |
| `-measureTranscript YES` | Logs `tokenCount(for:)` of each session's transcript after the run. |
