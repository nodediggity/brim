# Storage

What Brim keeps between launches, how it keeps it private, and how long.

## Overview

Brim keeps five things: the events it received, in the event history, the names the user gave sessions, the settings, the inspector's view, and the inspector and Compare windows' frames. Sessions themselves are never stored; a launch folds them again from the restored events.

### The event history

``EventHistory`` is an actor over an ``EventStore``. It holds the one ``StoragePolicy`` and the ``Retention``, and the app sees it through the ``EventArchive`` port.

- **Saving.** Each event is stored as the policy allows it. ``EventRecorder`` saves events one at a time in the order they arrived, off the main actor.
- **The policy.** The intake makes its policy from the capture setting as each event arrives, and the history follows the setting in order with its saves, so what is shown and what is stored follow the same rules. The history applies its own policy again on save, so any caller gets the privacy gate.
- **Turning capture off.** Switching the policy and removing the stored text are one ordered operation: after any save already made and before any later one. Afterwards the text is in none of the store's files.
- **Restoring.** A launch restores once, before any source starts, so restored events are never saved again. It applies retention, removes any stored text left while capture is off (in case an earlier removal failed), and gives back the events of the retention's restored days as the current policy allows them. A stored event that no longer decodes, or that the policy now drops, counts as unreadable.
- **Retention.** Events older than the retention's days are deleted, by exact age; less than a day counts as one. It runs at launch and then once every 24 hours while Brim runs. The history keeps 7 days unless the settings say otherwise, from 1 to 90, and a launch gives back 1. A new retention is applied at once, in order with the saves, and kept for later restores and retention runs.
- **Deleting everything.** Removes every stored event, after the saves already asked for and before any later one, and clears the counts of what the launch restored. A launch restore still reading when it's asked gives back nothing, so deleted sessions don't return.
- **Failures.** A failed save, restore or retention is written to the unified log and Brim carries on. When the store can't be opened at all, the app hands over a null archive and Brim runs without a history.

### Exporting a session

``SessionExporter`` reads an export's events from the history, never from what's shown, so they're only what the store keeps: nothing from while tracking was paused or older than the retention. It reads through a ``StoredEventReader``, in practice the ``EventRecorder``, which queues the read behind the saves before it, so an event that arrived before the export is in it. The read is made once to check something is stored before the save panel shows, and again on Save, so what was removed while the panel was open stays out.

- **The events.** ``ExportedEvents`` reads from a minute before the session's start, and keeps the events of its process (simulator and pid) that carry its id or that of a session folded into it, every `probe.status` of the process, and each overflow without a session from the start to a second after the end, or after the last activity while it goes on. They're written in timestamp order, ties in stored order, in the wire format, schema 1, so exports stay comparable with one another and can be replayed. With none, the export fails as nothing stored. Their captured text is kept only when the save panel's Include captured text is ticked.
- **The summary.** ``SessionSummary`` is built from the session in memory, tagged `brim-session-summary`, version 1: the app, the simulator, the ids, the title, the model, the sources, the times, the context and its exactness, the fill and level, the setup, the overflow, each request, and whether text was captured. Without Include captured text it has no prompt or response, and says no text was captured. It's pretty-printed with sorted keys and a trailing newline, so two exports diff cleanly, and a field without a value is left out.
- **The files.** The save panel names a folder, since the app's sandbox lets Brim write only where the panel chose. ``ExportFileNames`` suggests its name, safe for a file and short enough for the summary's name inside it, and names the two files after it: `<folder>.ndjson` and `<folder>.summary.json`. ``ExportFileWriter`` creates the folder, keeping one already there, and writes each file whole, the events first.

### The Core Data store

``CoreDataEventStore`` keeps events in a SQLite store, `events.sqlite`, in `Application Support/Brim/events/`, which in the App Sandbox is inside the app's container. `/dev/null` keeps them in memory, for tests.

- Each event is stored as its wire-format line without its captured text, which is kept in a record of its own, so it can be removed alone. Deleting an event deletes its text.
- A sequence number records arrival order. It's read from the store each time, so two stores on the same file can't hand out the same number.
- Removed text must not survive on disk. The store uses SQLite's secure delete, which zeroes deleted content even in freed pages, and a rollback journal, deleted at each commit, rather than a write-ahead log, which would keep old pages around.
- The model is loaded once and shared by every store, since two loaded copies would both claim its classes.
- Every operation runs on the context's queue, saves or rolls back, and resets the context, so it holds no objects between calls.

The stored line is the wire format, and fixtures pin it: a change that would change what's stored fails a test, and is made on purpose, with a migration.

### Session names

``SessionNaming`` holds the names the user gives sessions, as ``SessionNames``.

- A name is trimmed of whitespace and newlines and cut to 60 characters; a blank name removes it.
- Names are keyed by the session's key. When a session has copies folded into it, a name given to a copy applies to it, and renaming the session clears its copies' names.
- Each name keeps when it was saved, and names saved before the history's retention days are dropped when they load, so a name never outlives the history it describes.
- ``UserDefaultsSessionNamesStore`` saves them as JSON in the user's defaults, under `sessionNames`, on every rename. The saved form has its own types, so it changes only on purpose. Names that can't be read load as none.

### Settings

``Settings`` holds what the user chose: the warning and critical thresholds as whole percentages, whether to notify, whether the log and probe sources run, a predicate to read the log with instead of the built-in one, and the retention's days. It's always valid:

- Warning runs from 30% to 95% and critical from 35% to 100%. Moving one into the other pushes the other 5 points along. Thresholds out of their ranges, or that don't make a ``ContextBudget``, both go back to 60% and 85%.
- The retention is kept within 1 to 90 days.
- A predicate is trimmed, and a blank one, or the built-in one, is kept as none.

``SettingsModel`` saves a change only when it changes a value. ``UserDefaultsSettingsStore`` saves the settings as JSON under `settings`, in a form with its own types and every key optional, so a key added later reads from an older save. Each value is checked again as it loads, and settings that can't be read load as the defaults.

### The inspector's view

``UserDefaultsInspectorViewStore`` keeps the inspector's Tokens or Timing choice under `inspectorView`, behind ``InspectorViewStore`` rather than in ``Settings``, which holds what the Settings window sets. A missing or unreadable value loads as Tokens. The inspector and Compare windows' frames are kept by AppKit, in the app. The runs Compare shows aren't kept across launches.
