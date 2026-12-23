# Relaunching with the probe and capturing text

How Brim relaunches a simulator app with the probe injected, and how the text capture setting reaches the probe, the history, the inspector and exports.

## Overview

The log gives every session, but the probe gives the detail that the log lacks. Only the probe can capture a request's prompt and response. An app that's already running has no probe, so Brim relaunches the app with one, from the popover.

### Relaunching

``ProbeLauncher`` runs CoreSimulator's `simctl launch --terminate-running-process <udid> <bundle id>`. That command ends the running app and launches it again. The launcher passes these to the app:

| Variable | Value |
|---|---|
| `SIMCTL_CHILD_DYLD_INSERT_LIBRARIES` | The probe. |
| `SIMCTL_CHILD_BRIM_SOCKET` | Brim's socket. |
| `SIMCTL_CHILD_BRIM_CAPTURE_TEXT` | `1` while capture is on, and `0` otherwise. |

The launcher reads the new process's pid from the end of `simctl`'s output.

**Checks first.** The bundle ID comes from event content, so it's checked before it becomes an argument. It must be letters, digits, dots and hyphens, must not start with a dot or a hyphen, and must be at most 255 bytes. The UDID must be a UUID. The probe's library must be in Brim's bundle, and the socket's path must be under 104 bytes. Each of these fails the relaunch, and ``RelaunchWording`` words the failure:

- a failed check
- a `simctl` that exits non-zero or is ended by a signal
- a launch that takes over 30 seconds
- output without a pid

**When it's offered.** ``RelaunchUnavailable`` gives the first reason why an app can't be relaunched, in this order:

1. The app isn't on a simulator.
2. Its bundle ID isn't known yet.
3. Its simulator isn't booted.
4. The probe server is off (`BRIM_PROBE_SERVER=0`).
5. This build has no probe.

The popover disables the control and says why in its tooltip.

**Its state.** ``ProbeRelaunches`` follows each app's relaunch by its process. A relaunch is running until `simctl` returns, and is then cleared. A relaunch that failed stays failed until the user dismisses it. A relaunch asked for while one runs, or while the app can't be relaunched, is ignored. The popover is worded from ``AppRelaunches``.

**The sessions.** The relaunched app is a new process, and its probe reports its sessions as it makes them. The old process's sessions end by the rule for a new process of an app on a simulator (<doc:Sessions>).

The app hands the launcher to ``Tracking`` through ``ProbeRelaunchConfiguration``, with whether the server and the probe are there.

### The capture setting

Text capture is off by default. ``Settings/captureText`` is the switch in Privacy & data, and ``Tracking`` makes everything follow it:

| What | Behaviour |
|---|---|
| What's shown and stored | The intake's ``StoragePolicy`` reads the setting as each event arrives, so text is kept only while capture is on. |
| Turning it off | The text goes from every session in memory at once. It goes from the history after the saves already asked for, so an event that arrived just before is still cleared. Nothing captured survives on disk. |
| Turning it on | The text of later events is kept. Nothing is captured until an app is relaunched with the probe, because the probe reads its flag at launch. |
| Relaunching | The relaunch passes the setting as it is at that moment. A probe launched with capture on sends text for its life. While capture is off, Brim drops that text. |

### Where captured text shows

**The inspector.** ``CapturedTextPresenter`` words the Captured text panel under the timing card. While capture is off, the panel is dashed, with Open Privacy Settings. While capture is on, the panel is a card with a collapsed row for each request that has text. Each row is numbered by the request's place in the session, and previewed on one line. A row opens to the prompt and the response. When the probe cut either one, a note says so. Without any text, the card says to relaunch the app with the probe.

**Export.** The save panel offers Include captured text, unticked, only when the session has text. Unticked, ``SessionExporter`` takes the text off the events and the session before writing, so neither file has any. Ticked, both files have the text as stored. ``ExportDestination`` carries the choice.

### Known limits

| Limit | Detail |
|---|---|
| Launch arguments | A relaunch passes none, because Brim's sandbox can't read another process's arguments. Run an app that needs them with the probe from its scheme, or with `scripts/launch-with-probe.sh`. |
| Simulators only | The app relaunches only simulator apps. The probe is built for macOS too, but the app's sandbox can neither read the Mac's log nor pass the probe's variables to a Mac app it opens, so only the `brim` command runs Mac apps. |
| A failed request | Its text is captured as far as the session's transcript holds it. A failed request adds no prompt, so the text of the requests after it in that session can be given to the request before. |
| The probe's side | `BrimProbeCore`'s catalogue describes how the probe reads each request's text from the transcript. |
