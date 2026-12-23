# Troubleshooting

## Brim says "Ready, nothing to watch yet"

No simulator is booted. Choose **Open Simulator**, or boot one from Xcode, then run your app.

## It's listening, but no sessions appear

A session appears when the app first calls the model, not when it launches. Check that the app is running in a simulator Brim lists under **Listening on**, and that **Unified log** is on in **Settings › Sources**.

## "The Simulator may not reach the model"

The simulator's major iOS version differs from your Mac's macOS version. The Simulator runs requests on your Mac's model, so they must match: install the iOS runtime with the same major version in **Xcode › Settings › Components**, then boot a simulator that uses it. Brim names both versions.

## Requests fail, or the model is unavailable

Apple Intelligence is off, or its model is still downloading. Check **System Settings › Apple Intelligence & Siri**: the Simulator uses your Mac's model. Brim's popover says which, and hovering over the model in its header says whether Apple Intelligence is on.

## A request failed

Brim says **Request 2 failed** when the framework ended a request with an error other than running out of context: a guardrail, an unsupported language, the model being unavailable, or an error your tool threw. Brim keeps only that it failed. The Simulator's log says why:

```sh
xcrun simctl spawn booted log show --last 5m --predicate 'subsystem == "com.apple.FoundationModels"' | grep -i error
```

Through the probe alone, Brim can tell a request failed only on runtimes that report usage.

## Requests are slow

The Simulator runs the model on your Mac, alongside everything else. On a Mac with 8 GB of memory, a request can take tens of seconds.

## A source shows a problem, or "reconnecting"

The numbers may lag while a source reconnects. A source that doesn't recover shows why under the popover's header. Turn it off and on again in **Settings › Sources**. If it says the log's lines couldn't be read, the log's format may have changed in a new iOS: please [open an issue](https://github.com/nodediggity/brim/issues/new/choose).

## Relaunch with Probe is greyed out

Hover over it for the reason. The probe can relaunch only a simulator app whose simulator is running, once Brim knows the app's bundle identifier, and only while **Probe** is on in **Settings › Sources**.

## The probe turned itself off

On an iOS newer than the probe has been tested on, it turns itself off rather than guess, and says so. Brim still shows what the log has. Check for a newer Brim, or [open an issue](https://github.com/nodediggity/brim/issues/new/choose).

## A session ran out of context

Brim shows how many tokens the request needed and how far over the window it went. Start a new session and carry a summary of the conversation forward, or trim the earlier turns.

## Mac apps with the brim command

Brim itself shows only simulator apps for now. The [`brim` command](command-line.md#mac-apps) runs Mac apps, and says why when it can't.

- **"The probe didn't load".** macOS turned the probe away, usually because your app uses the hardened runtime and Brim signed the probe, not your team. Add `com.apple.security.cs.disable-library-validation` to the app's Debug entitlements. Until then, `brim` reports what the log gave.
- **"can't be debugged".** macOS loads the probe only into an app that can be debugged. Give the path of a Debug build, not one exported for distribution.
- **"hasn't been run yet".** A sandboxed app has a container only once it has run, and that's where Brim's socket has to be. Run the app once, from Xcode or Finder, then try again.
- **"quit as it opened".** The app ended before it could make a request. Run it from Xcode to see why.
- **"There's no Mac app".** macOS knows an app by its bundle identifier only once it's been run from a usual place, such as Xcode's build folder. Give the app's path instead.

## Still stuck?

[Open an issue](https://github.com/nodediggity/brim/issues/new/choose) with your macOS, Xcode and simulator versions.
