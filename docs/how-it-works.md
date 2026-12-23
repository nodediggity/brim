# How it works

Apps in the iOS Simulator run their model requests on your Mac's on-device model. Brim reads what those requests use from two sources. The simulators' log needs nothing from your app. The probe gives more detail on an app you choose to relaunch with it.

## The simulator's log

For each booted simulator, Brim runs the simulator's `log stream`. It reads only Foundation Models' lines that log each request's token usage and timing, and the model's context size. On iOS 27 those lines carry exact token counts, so most of what Brim shows needs nothing else. If a stream stops, Brim starts it again for as long as its simulator stays booted. The [`brim` command](command-line.md#mac-apps) streams the Mac's own log in the same way, for Mac apps.

A log predicate picks the lines Brim reads. If a new iOS logs differently, you can change it in **Settings › Sources › Log predicate (advanced)**. Brim checks a new predicate with `log show` on a booted simulator before it uses it.

## The probe

The probe is a small library that Brim injects into one launch of a simulator app. Choose **Relaunch with Probe** on the app's card or in a session's ⋯ menu. Brim ends the app and launches it again with the probe, which connects to Brim over a socket on your Mac. The app itself doesn't change, and its next ordinary launch runs without the probe.

With the probe, Brim also has:

- **The split into parts:** the probe counts each session's instructions, tool descriptions and output format with Apple's `tokenCount(for:)`. The bar uses these counts to show where the tokens go.
- **Each session's start and end,** and each request's usage as the app's own framework reports it.
- **The prompts and responses,** only if **Capture prompt and response text** was on in **Settings › Privacy & data** when the app was relaunched.

The probe finds the framework's functions in a table of symbols for each iOS version it has been tested on. On an iOS whose major version is newer than the table, the probe turns itself off and says so, rather than guess. To try it anyway, set `BRIM_PROBE_ALLOW_UNTESTED=1` in the app's environment. The probe works only in the Simulator, never on a device.

## How exact each number is

Every count carries a badge saying how Brim got it.

| Badge | Means |
|---|---|
| **EXACT** | Reported by the Foundation Models framework, in the log. |
| **COUNTED** | Measured with `tokenCount(for:)`, Apple's own counter. It may leave out the framework's overhead. |
| **~ EST.** | Brim's estimate. Treat it as a hint. |

Turns left is always an estimate. It divides the tokens left by the average growth per request.

Token counts depend on the model, which changes with macOS. The Simulator uses your Mac's model, whatever the simulator's version, so compare runs made on the same Mac.

## The App Sandbox

The app runs in the App Sandbox; the [`brim` command](command-line.md) doesn't. Apart from files you choose, it can read only the simulators' devices folder, the simulator runtimes that macOS mounts and the folder of Brim 0.9.1 or earlier, which it copies from once. It makes no network connections. [Privacy](privacy.md) has more.
