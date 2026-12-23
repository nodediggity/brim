# Architecture

How Brim is put together: the layers, the ports between them, and where the app composes them.

## Overview

Brim follows Clean Architecture, with the domain at the centre and everything that touches the system at the edge. `BrimCore` is a framework with no AppKit. It holds every rule, and its tests run without the app. `BrimApp` is the composition root. It builds the real infrastructure, hands it to the core, and draws the views.

These are the layers, from the inside out:

| Layer | Holds |
|---|---|
| Domain | Values and the rules over them: ``Event``, ``Session`` and ``SessionAggregator``, ``ContextBudget``, ``SessionInsights``, ``SessionTimeline`` and ``SessionComparison``, ``StoragePolicy`` and ``Retention``. They have no tasks, no I/O and no clock of their own. |
| Use cases | Types with one reason to change each, listed below. |
| Presentation | Presenters, such as ``MenuBarPresenter`` and ``PopoverPresenter``. A presenter turns state into a view model with localised text, and hands it to a view protocol only when it changes. The views are AppKit, in the app. |
| Infrastructure | Implementations behind ports, listed below. |

Each use case has one job:

| Use case | Job |
|---|---|
| ``SessionTracker`` | Holds the sessions and the time. |
| ``EventIntake`` | Consumes the sources. |
| ``EventRecorder`` | Saves and restores. |
| ``SessionNaming`` | Keeps the names. |
| ``SettingsModel`` | Keeps the settings. |
| ``LogPredicateEditor`` | Checks a predicate before it's applied. |
| ``AlertNotifier`` | Shows notifications as the user allows. |
| ``SimulatorList`` | Keeps the booted simulators. |
| ``PopoverModel`` | Keeps the popover's navigation. |
| ``InspectorModel`` | Keeps the inspected session. |
| ``CompareModel`` | Keeps the two runs compared. |
| ``SessionExporter`` | Exports a session from the history. |

The infrastructure sits behind these ports:

| Port | In front of |
|---|---|
| ``EventStore`` | The Core Data store. |
| ``SessionNamesStore``, ``SettingsStore`` and ``InspectorViewStore`` | The names, the settings and the inspector's view, in `UserDefaults`. |
| ``NotificationDelivery`` | The system's notification centre. |
| ``ExportFileWriter`` | An export's files. |
| ``ProcessRunner`` and closures | The log stream and `simctl`. |

### Tracking

``Tracking`` is the application service that the app talks to. It owns the use cases, wires their callbacks to one another, and holds the rules between them:

- The history is restored before any source starts, so restored events are never saved again.
- Each tick moves the model's time on to the clock's time, so sessions go idle and ended sessions stop lingering. Once a day, the tick also applies retention.
- The names are loaded once. Names older than what the history keeps are dropped.
- A change of settings reaches what it affects. The thresholds reach the menu bar and the popover, and the retention reaches the history. The log's and the probe's switches and the log's predicate reach the intake.
- Each live event's session is checked for a context alert. `onAlert` is told of the alert while notifications are on. An alert reached while notifications are off is used up all the same. The sessions that a launch restores are acknowledged without alerting.
- Deleting all data empties the history, the sessions shown from it and what was alerted. It keeps the names and the settings.
- The inspector opens on the session picked in the popover, or on the overflow card's own session from the card's button. The inspector returns the popover to its own size once its session is gone.
- ``Tracking/goBack()`` owns Escape's order: out of Compare's pane, then out of the inspector's pane, then back in the popover.
- ``Tracking/popoverState`` carries the inspected session or the compared runs while the popover shows them. ``Tracking/inspectorState`` carries whatever is inspected, for the inspector's window. ``Tracking/compareState`` carries the compared runs, for Compare's window.
- Compare opens on the session picked in the popover, or over the inspector on the inspected session. Opening a session from a notification leaves Compare's pane. ``CompareModel/choose(b:)`` with no run chooses the window's runs as the window shows: the runs chosen before, or else the latest two.
- Open Inspector and Export Session… in the popover act on the same session, ``InspectorModel/session(preferring:)``. That's the session picked in the popover, or else the most recently active one.
- Export reads that session, or the inspected one, from the history. The session's title, its simulator and the thresholds in force go into the summary and the panel's suggested name. Nothing is read without a session, and the session is read again on Save. ``Tracking/export(inspected:view:locale:)`` runs one export at a time.
- Any change refreshes the popover's state and the menu bar, and then tells `onChange`.

``Tracking`` is given only ports: the menu bar's ``MenuBarGlyphView``, the ``EventArchive``, the ``SessionNamesStore``, the ``SettingsStore``, the ``InspectorViewStore`` and the ``ExportFileWriter``. ``Tracking`` builds the use cases itself, because nothing needs to swap them.

### The flow of an event

1. A source, ``LogStreamSource`` or ``ProbeServer``, yields an ``Event``.
2. ``EventIntake`` drops the event while tracking is paused. It applies the ``StoragePolicy``, and times what's left for the latency statistics. It hands the event to ``SessionTracker`` to fold into its session, and to ``EventRecorder`` to save in arrival order.
3. ``Tracking`` checks the session that the event changed for a context alert. It tells `onAlert` of an alert while notifications are on.
4. ``Tracking`` tells the ``MenuBarPresenter`` and the ``PopoverModel``. They present only if what they show has changed.

### Ports and null objects

Each piece of infrastructure that the core can't avoid sits behind a protocol in the core. The app builds the real implementation. When the event store can't be opened, the app hands over a null archive (`NullEventArchive`) instead. Brim then runs on and keeps no history, and the core never checks for a missing store.

### Composition

`AppComposer` builds the real dependencies: the Core Data history, the names store, the log source with its simulator monitor, the probe server at its socket, the host's model, and the notification centre's adapter.

`AppDelegate` keeps the life cycle. It starts the 5-second tick, and launches the restore and then the sources. When Brim quits, it ends any `log stream` children and stops the probe server. It also opens a clicked notification's session, once the launch has restored the history.

The composers send each action to the part that owns it:

| Composer | Composes |
|---|---|
| `PopoverComposer` | The popover's actions. |
| `SettingsComposer`, `InspectorComposer` and `CompareComposer` | The Settings, inspector and Compare windows. Each window is made the first time it opens, and kept for the run. |
| `ExportComposer` | An export from the popover's menu, the inspector's bar and the inspector window's toolbar, through ``Tracking/export(inspected:view:locale:)``. |

`ExportComposer` uses `SavePanelExportView` as its ``ExportView``. The save panel and the alert show as sheets on the inspector window. Without that window, they show on their own after Brim comes forward. Finder shows the files.

The inspector and Compare windows share a base, `PaneWindowController`, that keeps their frames across launches. `AppDelegate` sets the one `onChange`, which refreshes the panel and the windows. Each of them presents only while it shows.

Each alert is worded through ``Tracking/notification(for:locale:)``. It's posted through an ``AlertNotifier`` over `UserNotificationDelivery`, the app's adapter of `UNUserNotificationCenter`, as long as ``Tracking/isDue(_:)`` still holds once the user has been asked. A notification that isn't shown is logged. The adapter shows notifications as a banner with sound, even while Brim is active. The adapter becomes the centre's delegate as the dependencies are made, before launch ends, so a click that launches Brim isn't lost. A click opens its session through ``Tracking/openSession(_:)``, which leaves the inspector's pane. The click also shows the panel. Brim can show it because the popover is Brim's own panel.

Changes reach the presenters through closures, not an observer framework. Each part tells one `onChange`, and ``Tracking`` fans it out.

### The command

`brim`, in `Brim.app/Contents/Helpers`, is a second composition root, the `BrimCLI` target. `CommandLineTool` in `BrimCore` runs a whole command: it reads the arguments, launches the app, follows its events and returns the exit code. The simulators, the launchers for simulator and Mac apps, the event sources, the clock and the output are passed in, so the tests run whole commands on scripted events, without a simulator or a model. Only `BrimCLI` imports Foundation Models, for the model's context size.

The command opens a probe socket of its own and points the app it launches there, so it can run beside Brim.

### The probe

The probe that runs inside the apps is `libBrimProbe.dylib`. It's built for the iOS Simulator, and carried in Brim's resources under `Probe`. The probe is three targets:

| Target | Holds |
|---|---|
| `BrimProbeCore` | The probe's start-up and orchestration behind small ports, its events and their encoder, its connection to Brim, and the rules behind hooking and measuring. Of Foundation Models, it uses only the error types, to recognise an overflow. |
| `BrimProbeHooks` | The rebinding, the trampolines and the error hook, in C and assembly. |
| `BrimProbe` | The library. It holds `LanguageModelSession`'s conformance to the probe's session port, and the composition. |

The first two targets are static, and the library absorbs them, so an app loads one file.

None of the probe links anything of Brim's, because an app gets no `BrimCore`. `BrimCore` links nothing of the probe's either. ``ProbeServer`` listens with its own socket code. What the two share is the wire, one line of JSON per event, and a contract test holds the two encoders to it. The probe's own catalogue explains the probe.

### Concurrency

The use cases, the presenters and ``Tracking`` run on the main actor. The main actor keeps the model's state on one thread without locks. Work that can block, such as the store, the log stream and the probe server's sockets, runs on its own actors and tasks. That work reaches the main actor as events or callbacks.
