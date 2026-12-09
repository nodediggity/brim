# brim
> A menu bar meter for your on-device model's 4,096-token context window. Watch it fill as you tap through your app, and see exactly what is using it.

## Try it with the demo app

Brim watches apps that use Foundation Models in the iOS Simulator. `BrimDemo` is one such app: it never talks to Brim, so Brim sees it exactly as it would see yours.

You need an Apple silicon Mac with Apple Intelligence on, and a simulator runtime with the same major version as macOS.

1. Run Brim from Xcode with the `CI_macOS` scheme, and boot a simulator.
2. Build the demo app and install it:

   ```sh
   xcodebuild -project BrimApp.xcodeproj -scheme BrimDemo -destination 'generic/platform=iOS Simulator' -derivedDataPath .build build
   xcrun simctl install booted .build/Build/Products/Debug-iphonesimulator/BrimDemo.app
   ```

3. Start the demo run: three sessions at once, one that ends partway and one that fills its context until it overflows.

   ```sh
   xcrun simctl launch --console-pty booted sh.brim.BrimDemo -scenario demo
   ```

   Or open `BrimDemo` in the simulator and tap a scenario. The bundle identifier follows `BUNDLE_ID_PREFIX` in `Config/Local.xcconfig`.

To see two simulators side by side, boot a second one and install and launch the app on each, giving its UDID (`xcrun simctl list devices booted`) in place of `booted`.

The app's other scenarios each exercise one thing (a single turn, structured output, a tool call, long instructions, an overflow); `-runAllScenarios YES` runs them all, the demo last.

Run from the command line, the app prints each result with a `[BrimDemo]` prefix. Two more launch arguments help when capturing runs: `-scenarioDelay <seconds>` waits before starting, so a tool such as `xctrace` can attach first, and `-measureTranscript YES` logs `tokenCount(for:)` of each session's transcript after the run (iOS 26.4 and later).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for building, testing, the documentation and commit messages.
