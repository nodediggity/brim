# Architecture

How Brim is put together: the layers, the ports between them, and where the app composes them.

## Overview

Brim follows Clean Architecture, with the domain at the centre and everything that touches the system at the edge. `BrimCore` is a framework with no AppKit; it holds every rule, and its tests run without the app. `BrimApp` is the composition root: it builds the real infrastructure, hands it to the core, and draws the views.

The layers, from the inside out:

- **Domain.** Values and the rules over them: ``Event``, ``Session`` and ``SessionAggregator``, ``ContextBudget``, ``SessionInsights``, ``SessionTimeline`` and ``SessionComparison``, ``StoragePolicy`` and ``Retention``. No tasks, no I/O, no clock of their own.
- **Use cases.** Each with one reason to change: ``SessionTracker`` holds the sessions and the time, ``EventIntake`` consumes the sources, ``EventRecorder`` saves and restores, ``SessionNaming`` keeps the names, ``SettingsModel`` the settings, ``LogPredicateEditor`` checks a predicate before it's applied, ``AlertNotifier`` shows notifications as the user allows, ``SimulatorList`` the booted simulators, ``PopoverModel`` the popover's navigation, ``InspectorModel`` the inspected session, ``CompareModel`` the two runs compared, and ``SessionExporter`` a session's export from the history.
- **Presentation.** Presenters such as ``MenuBarPresenter`` and ``PopoverPresenter`` turn state into view models with localised text and hand them to a view protocol, only when they change. The views are AppKit, in the app.
- **Infrastructure.** Behind ports: the Core Data store behind ``EventStore``, the names, the settings and the inspector's view in `UserDefaults` behind ``SessionNamesStore``, ``SettingsStore`` and ``InspectorViewStore``, the system's notification centre behind ``NotificationDelivery``, an export's files behind ``ExportFileWriter``, the log stream and `simctl` behind ``ProcessRunner`` and closures.

### Tracking

``Tracking`` is the application service the app talks to. It owns the use cases, wires their callbacks to one another, and holds the rules between them:

- The history is restored before any source starts, so restored events are never saved again.
- Each tick moves the model's time on to the clock's, so sessions go idle and ended ones stop lingering, and applies retention once a day.
- The names are loaded once, dropping any older than the history keeps.
- A change of settings reaches what it affects: the thresholds the menu bar and the popover, the retention the history, and the log's and the probe's switches and the log's predicate the intake.
- Each live event's session is checked for a context alert, which `onAlert` is told of while notifications are on; one reached while they're off is used up all the same. The sessions a launch restores are acknowledged without alerting.
- Deleting all data empties the history, the sessions shown from it and what was alerted, and keeps the names and the settings.
- The inspector opens on the session picked in the popover, or on the overflow card's own session from its button, and returns the popover to its own size once its session is gone. ``Tracking/goBack()`` owns Escape's order: out of Compare's pane, then the inspector's, then back in the popover. ``Tracking/popoverState`` carries the inspected session or the compared runs while the popover shows them, ``Tracking/inspectorState`` whatever is inspected, for its window, and ``Tracking/compareState`` the compared runs, for theirs.
- Compare opens on the session picked in the popover, or over the inspector on the inspected session, and opening a session from a notification leaves its pane. ``Tracking/compareInWindow()`` chooses the window's runs as it shows: those chosen before, else the latest two.
- Open Inspector and Export Session… in the popover act on the same session, ``InspectorModel/session(preferring:)``: the one picked in the popover, else the most recently active.
- Export reads that session, or the inspected one, from the history: the session's title, its simulator and the thresholds in force go into the summary, and the panel's suggested name. Nothing is read without a session, and it's read again on Save. ``Tracking/export(view:locale:)`` and ``Tracking/exportInspected(view:locale:)`` run one export at a time.
- Any change refreshes the popover's state and the menu bar, then tells `onChange`.

It is given only ports: the menu bar's ``MenuBarGlyphView``, the ``EventArchive``, the ``SessionNamesStore``, the ``SettingsStore``, the ``InspectorViewStore`` and the ``ExportFileWriter``. The use cases it builds itself, since nothing needs to swap them.

### The flow of an event

1. A source, ``LogStreamSource`` or ``ProbeServer``, yields an ``Event``.
2. ``EventIntake`` drops it while paused, applies the ``StoragePolicy``, times what is left for the latency statistics, and hands it to ``SessionTracker`` to fold into its session and to ``EventRecorder`` to save in arrival order.
3. ``Tracking`` checks the session it changed for a context alert, telling `onAlert` of one while notifications are on.
4. ``Tracking`` tells the ``MenuBarPresenter`` and the ``PopoverModel``, which present only if what they show has changed.

### Ports and null objects

Each piece of infrastructure the core can't avoid sits behind a protocol in the core, with the real implementation built by the app. When the event store can't be opened, the app hands over a null archive instead (`NullEventArchive`), so Brim runs on and keeps no history, and the core never checks for a missing store.

### Composition

`AppComposer` builds the real dependencies: the Core Data history, the names store, the log source with its simulator monitor, the probe server at its socket, the host's model, and the notification centre's adapter. `AppDelegate` keeps the life cycle: it starts the 5-second tick, launches the restore and then the sources, and ends any `log stream` children and stops the probe server when Brim quits. It also opens a clicked notification's session, once the launch has restored the history. `PopoverComposer` sends each of the popover's actions to the part that owns it, and `SettingsComposer`, `InspectorComposer` and `CompareComposer` do the same for the Settings, inspector and Compare windows, each made the first time it opens and kept for the run. `ExportComposer` runs an export from the popover's menu, the inspector's bar and the inspector window's toolbar through ``Tracking/export(view:locale:)`` or ``Tracking/exportInspected(view:locale:)``, with `SavePanelExportView` as its ``ExportView``: the save panel and alert as sheets on the inspector window, else on their own after Brim comes forward, and Finder to show the files. The inspector and Compare windows share a base, `PaneWindowController`, that keeps their frames across launches. `AppDelegate` sets the one `onChange`, which refreshes the panel and the windows; each presents only while it shows.

Each alert is worded through ``Tracking/notification(for:locale:)`` and posted through an ``AlertNotifier`` over `UserNotificationDelivery`, the app's adapter of `UNUserNotificationCenter`, as long as ``Tracking/isDue(_:)`` still holds once the user has been asked; a notification that isn't shown is logged. The adapter shows notifications as a banner with sound even while Brim is active, and becomes the centre's delegate as the dependencies are made, before launch ends, so a click that launches Brim isn't lost. A click opens its session through ``Tracking/openSession(_:)``, leaving the inspector's pane, and shows the panel, which Brim can do since the popover is its own panel.

Changes reach the presenters through closures, not an observer framework: each part tells one `onChange`, and ``Tracking`` fans it out.

### The probe

The probe that runs inside the apps is `libBrimProbe.dylib`, built for the iOS Simulator and carried in Brim's resources under `Probe`. It's three targets: `BrimProbeCore`, its start-up and orchestration behind small ports, its events and their encoder, its connection to Brim, and the rules behind hooking and measuring; `BrimProbeHooks`, the rebinding, trampolines and error hook in C and assembly; and `BrimProbe`, the library, holding `LanguageModelSession`'s conformance to the probe's session port and the composition. Of Foundation Models, `BrimProbeCore` uses only the error types, to recognise an overflow. The first two are static and absorbed by the library, so an app loads one file.

None of it links anything of Brim's, as an app gets no `BrimCore`, and `BrimCore` links nothing of the probe's; ``ProbeServer`` listens with its own socket code. What they share is the wire, one line of JSON per event, which a contract test holds the two encoders to. Its own catalogue explains it.

### Concurrency

The use cases, presenters and ``Tracking`` run on the main actor, which keeps the model's state on one thread without locks. Work that can block, such as the store, the log stream and the probe server's sockets, runs on its own actors and tasks, and reaches the main actor as events or callbacks.
