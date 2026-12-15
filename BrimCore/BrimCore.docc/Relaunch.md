# Relaunching with the probe and capturing text

How Brim relaunches a simulator app with the probe injected, and how the text capture setting reaches the probe, the history, the inspector and exports.

## Overview

The log gives every session, but the probe gives the detail the log lacks, and only the probe can capture a request's prompt and response. An app already running has no probe, so Brim relaunches it with one, from the popover.

### Relaunching

``ProbeLauncher`` runs CoreSimulator's `simctl launch --terminate-running-process <udid> <bundle id>`, which ends the running app and launches it again, with the probe and Brim's socket passed to the app as `SIMCTL_CHILD_DYLD_INSERT_LIBRARIES` and `SIMCTL_CHILD_BRIM_SOCKET`, and `SIMCTL_CHILD_BRIM_CAPTURE_TEXT`, `1` while capture is on and `0` otherwise. It reads the new process's pid from the end of `simctl`'s output.

- **Checks first.** The bundle id comes from event content, so it must be letters, digits, dots and hyphens, not starting with a dot or a hyphen, at most 255 bytes, before it becomes an argument. The udid must be a UUID, the probe's library must be in Brim's bundle, and the socket's path under 104 bytes. A failed check, a `simctl` that exits non-zero or is ended by a signal, a launch that takes over 30 seconds, and output without a pid each fail the relaunch, worded by ``RelaunchWording``.
- **When it's offered.** ``RelaunchUnavailable`` gives the first reason an app can't be relaunched, in order: it isn't on a simulator, its bundle id isn't known yet, its simulator isn't booted, the probe server is off (`BRIM_PROBE_SERVER=0`), or this build has no probe. The popover disables the control and says why in its tooltip.
- **Its state.** ``ProbeRelaunches`` follows each app's relaunch by its process: running until `simctl` returns, then cleared, or failed until the user dismisses it. A relaunch asked for while one runs, or while the app can't be relaunched, is ignored. ``AppRelaunches`` is what the popover is worded from.
- **The sessions.** The relaunched app is a new process, whose probe reports its sessions as it makes them. The old process's sessions end by the rule for a new process of an app on a simulator (<doc:Sessions>).

``ProbeRelaunchConfiguration`` is how the app hands the launcher, and whether the server and the probe are there, to ``Tracking``.

### The capture setting

Text capture is off by default. ``Settings/captureText`` is the switch in Privacy & data, and ``Tracking`` makes everything follow it:

- **What's shown and stored.** The intake's ``StoragePolicy`` reads the setting as each event arrives, so text is kept only while capture is on.
- **Turning it off** removes the text from every session in memory at once, and from the history after the saves already asked for, so an event that arrived just before is still cleared. Nothing captured survives on disk.
- **Turning it on** keeps the text of later events. Nothing is captured until an app is relaunched with the probe, since the probe reads its flag at launch.
- **Relaunching** passes the setting as it is at that moment. A probe launched with capture on sends text for its life; while capture is off, Brim drops it.

### Where captured text shows

- **The inspector.** ``CapturedTextPresenter`` words the Captured text panel under the timing card: while capture is off, a dashed panel with Open Privacy Settings; while it's on, a card with a collapsed row per request that has text, numbered by its place in the session and previewed on one line, opening to its prompt and response and, when the probe cut either, a note saying so. Without any text, the card says to relaunch the app with the probe.
- **Export.** The save panel offers Include captured text, unticked, only when the session has text. Unticked, ``SessionExporter`` takes the text off the events and the session before writing, so neither file has any; ticked, both have it as stored. ``ExportDestination`` carries the choice.

### Known limits

- **Launch arguments.** A relaunch passes none, as Brim's sandbox can't read another process's arguments. An app that needs them is run with the probe from its scheme, or with `scripts/launch-with-probe.sh`.
- **Simulators only.** The probe is built for the iOS Simulator, so Mac apps can't be relaunched with it.
- **A failed request.** Its text is captured as far as the session's transcript holds it. A failed request adds no prompt, so the text of the requests after it in that session can be given to the request before.
- **The probe's side** is described in `BrimProbeCore`'s catalogue: how it reads each request's text from the transcript.
