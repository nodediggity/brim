# The demo app

`BrimDemo`, in this repository, is an iOS app that uses Foundation Models and never talks to Brim, so Brim sees it as it would see yours. Tap a scenario in it, or launch one from the command line; it prints each result with a `[BrimDemo]` prefix.

| Scenario | What it shows |
|---|---|
| `single-turn` | A baseline request: instructions, prompt and response. |
| `multi-turn` | The context growing across five turns. |
| `structured-schema-in-prompt` | The overhead of a `@Generable` schema in the prompt. |
| `structured-schema-omitted` | The saving from `includeSchemaInPrompt: false`. |
| `tool-call` | A tool's definition, and its output in the transcript. |
| `long-instructions` | Instructions taking most of the window. |
| `overflow` | A session driven past its context size. |
| `demo` | Three sessions at once: a chat, a tagging session that ends, and one that overflows. |

```sh
xcrun simctl launch --console-pty booted sh.brim.BrimDemo -scenario demo
```

| Launch argument | |
|---|---|
| `-scenario <name>` | Runs one scenario. |
| `-runAllScenarios YES` | Runs them all, the demo last. |
| `-scenarioDelay <seconds>` | Waits before starting, so a tool such as `xctrace` can attach first. |
| `-measureTranscript YES` | Logs `tokenCount(for:)` of each session's transcript after the run. |

To watch two simulators side by side, install and launch the app on each, giving its UDID (`xcrun simctl list devices booted`) in place of `booted`. The bundle identifier follows `BUNDLE_ID_PREFIX` in `Config/Local.xcconfig`.

## Building and launching it

Boot a simulator, then:

```sh
xcodebuild -project BrimApp.xcodeproj -scheme BrimDemo -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build build
xcrun simctl install booted .build/Build/Products/Debug-iphonesimulator/BrimDemo.app
xcrun simctl launch --console-pty booted sh.brim.BrimDemo -scenario demo
```

The `demo` scenario runs three sessions at once: one ends partway, and one fills its context until it overflows.
