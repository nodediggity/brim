# Architecture

How Brim is put together: the layers, the ports between them, and where the app composes them.

## Overview

Brim follows Clean Architecture, with the domain at the centre and everything that touches the system at the edge. `BrimCore` is a framework with no AppKit; it holds every rule, and its tests run without the app. `BrimApp` is the composition root: it builds the real infrastructure, hands it to the core, and draws the views.

The layers, from the inside out:

- **Domain.** Values and the rules over them: ``Event``, ``Session`` and ``SessionAggregator``, ``ContextBudget``, ``SessionInsights``, ``SessionTimeline`` and ``SessionComparison``, ``StoragePolicy`` and ``Retention``. No tasks, no I/O, no clock of their own.
- **Use cases.** Each with one reason to change: ``SessionTracker`` holds the sessions and the time, ``EventIntake`` consumes the sources, ``EventRecorder`` saves and restores, ``SessionNaming`` keeps the names, ``SimulatorList`` the booted simulators, and ``PopoverModel`` the popover's navigation.
- **Presentation.** Presenters such as ``MenuBarPresenter`` and ``PopoverPresenter`` turn state into view models with localised text and hand them to a view protocol, only when they change. The views are AppKit, in the app.
- **Infrastructure.** Behind ports: the Core Data store behind ``EventStore``, the names in `UserDefaults` behind ``SessionNamesStore``, the log stream and `simctl` behind ``ProcessRunner`` and closures.

### Tracking

``Tracking`` is the application service the app talks to. It owns the use cases, wires their callbacks to one another, and holds the rules between them:

- The history is restored before any source starts, so restored events are never saved again.
- Each tick moves the model's time on to the clock's, so sessions go idle and ended ones stop lingering, and applies retention once a day.
- The names are loaded once, dropping any older than the history keeps.
- Any change refreshes the popover's state and the menu bar, then tells `onChange`.

It is given only ports: the menu bar's ``MenuBarGlyphView``, the ``EventArchive`` and the ``SessionNamesStore``. The use cases it builds itself, since nothing needs to swap them.

### The flow of an event

1. A source, in practice ``LogStreamSource``, yields an ``Event``.
2. ``EventIntake`` drops it while paused, times it for the latency statistics, applies the ``StoragePolicy``, and hands what is left to ``SessionTracker`` to fold into its session and to ``EventRecorder`` to save in arrival order.
3. ``Tracking`` tells the ``MenuBarPresenter`` and the ``PopoverModel``, which present only if what they show has changed.

### Ports and null objects

Each piece of infrastructure the core can't avoid sits behind a protocol in the core, with the real implementation built by the app. When a store can't be opened, the app hands over a null one instead (`NullEventArchive`, `NullSessionNamesStore`), so Brim runs on and keeps nothing, and the core never checks for a missing store.

### Composition

`AppComposer` builds the real dependencies: the Core Data history, the names store, the log source with its simulator monitor, and the host's model. `AppDelegate` keeps only the life cycle: it starts the 5-second tick, launches the restore and then the sources, and ends any `log stream` children when Brim quits. `PopoverComposer` sends each of the popover's actions to the part that owns it.

Changes reach the presenters through closures, not an observer framework: each part tells one `onChange`, and ``Tracking`` fans it out.

### Concurrency

The use cases, presenters and ``Tracking`` run on the main actor, which keeps the model's state on one thread without locks. Work that can block, such as the store and the log stream, runs on its own actors and tasks, and reaches the main actor as events or callbacks.
