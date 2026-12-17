# How it works

Apps in the iOS Simulator run their model requests on your Mac's on-device model. Brim reads what those requests use from two sources: the simulators' log, which needs nothing from your app, and a probe, for more detail on an app you choose to relaunch with it.

## The simulator's log

For each booted simulator, Brim runs the simulator's `log stream`, reading only Foundation Models' lines: those that log each request's token usage and timing, and the model's context size. On iOS 27 those lines carry exact token counts, so most of what Brim shows needs nothing else. A stream that stops is started again for as long as its simulator stays booted.

The lines Brim reads are picked by a log predicate, which you can change in **Settings › Sources › Log predicate (advanced)** if a new iOS logs differently. Brim checks a new predicate with `log show` on a booted simulator before using it.

## The probe

The probe is a small library Brim injects into one launch of a simulator app, with **Relaunch with Probe** on the app's card or in a session's ⋯ menu. Brim ends the app and launches it again with the probe, which connects to Brim over a socket on your Mac. The app itself doesn't change, and the next ordinary launch runs without it.

With the probe, Brim also has:

- **The split into parts:** the probe counts each session's instructions, tool descriptions and output format with Apple's `tokenCount(for:)`, so the bar shows where the tokens go.
- **Each session's start and end,** and each request's usage as the app's own framework reports it.
- **The prompts and responses,** only when **Capture prompt and response text** is on in **Settings › Privacy & data** when the app is relaunched.

The probe finds the framework's functions by a table of symbols for each iOS version it's been tested on. On an iOS whose major version is newer than that table, it turns itself off and says so, rather than guess; set `BRIM_PROBE_ALLOW_UNTESTED=1` in the app's environment to try it anyway. It works only in the Simulator, never on a device.

## How exact each number is

Every count carries a badge saying how Brim got it.

| Badge | Means |
|---|---|
| **EXACT** | Reported by the Foundation Models framework, in the log. |
| **COUNTED** | Measured with `tokenCount(for:)`, Apple's own counter. It may leave out the framework's overhead. |
| **~ EST.** | Brim's estimate. Treat it as a hint. |

Turns left is always an estimate: it divides the tokens left by the average growth per request.

Token counts depend on the model, which changes with macOS: the Simulator uses your Mac's model, whatever the simulator's version. Compare runs made on the same Mac.

## The App Sandbox

Brim runs in the App Sandbox. Beyond files you choose, it can only read the simulators' devices folder and the simulator runtimes macOS mounts, and it makes no network connections. See [Privacy](privacy.md).
