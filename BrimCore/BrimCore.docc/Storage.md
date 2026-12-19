# Storage

What Brim keeps between launches, how it keeps it private, and how long.

## Overview

Brim keeps five things between launches:

- the events it received, in the event history
- the names that the user gave sessions
- the settings
- the inspector's view
- the inspector and Compare windows' frames

Sessions themselves are never stored. A launch folds them again from the restored events.

### The event history

``EventHistory`` is an actor over an ``EventStore``. It holds the ``Retention``, and the app sees it through the ``EventArchive`` port.

**Saving.** Each event is stored as the intake gives it, after the ``StoragePolicy`` made from the capture setting as the event arrived. What's shown and what's stored therefore follow the same rules. ``EventRecorder`` saves events one at a time, in the order they arrived, off the main actor.

**Turning capture off.** Removing the stored text is queued with the saves. It runs after any save already asked for, which may carry text captured before, and before any later save. Afterwards, the text is in none of the store's files.

**Restoring.** A launch restores once, before any source starts, so restored events are never saved again. The restore applies retention. It removes any stored text left while capture is off, in case an earlier removal failed. It gives back the events of the retention's restored days, as the capture setting's policy allows them. A stored event that no longer decodes, or that the policy now drops, counts as unreadable.

**Retention.** Events older than the retention's days are deleted, by exact age. Less than a day counts as one day. Retention runs at launch, and then once every 24 hours while Brim runs. The history keeps 7 days unless the settings say otherwise, from 1 to 90 days, and a launch gives back 1 day. A new retention is applied at once, in order with the saves, and kept for later restores and retention runs.

**Deleting everything.** Deleting removes every stored event, after the saves already asked for and before any later save. It clears the counts of what the launch restored. A launch restore that's still reading when the delete is asked for gives back nothing, so deleted sessions don't return.

**Failures.** A failed save, restore or retention is written to the unified log, and Brim carries on. When the store can't be opened at all, the app hands over a null archive, and Brim runs without a history.

### Exporting a session

``SessionExporter`` reads an export's events from the history, never from what's shown. An export therefore holds only what the store keeps: nothing from while tracking was paused, and nothing older than the retention. The exporter reads through a ``StoredEventReader``, which in practice is the ``EventRecorder``. The recorder queues the read behind the saves before it, so an event that arrived before the export is in the export. The read is made once, to check that something is stored before the save panel shows. It's made again on Save, so what was removed while the panel was open stays out.

**The events.** ``ExportedEvents`` reads from a minute before the session's start. It keeps these events of the session's process (simulator and pid):

- the events that carry the session's ID, or the ID of a session folded into it
- every `probe.status` of the process
- each overflow without a session from the start to a second after the end, or after the last activity while the session goes on

The events are written in timestamp order, with ties in stored order. They're written in the wire format, schema 1, so exports stay comparable with one another and can be replayed. With no events, the export fails as nothing stored. The events' captured text is kept only when the save panel's Include captured text is ticked.

**The summary.** ``SessionSummary`` is built from the session in memory, tagged `brim-session-summary`, version 1. It holds the app, the simulator, the IDs, the title, the model, the sources, the times, the context and its exactness, the fill and level, the setup, the overflow, each request, and whether text was captured. Without Include captured text, the summary has no prompt or response, and it says that no text was captured. It's pretty-printed with sorted keys and a trailing newline, so two exports diff cleanly. A field without a value is left out.

**The files.** The save panel names a folder, because the app's sandbox lets Brim write only where the panel chose. ``ExportFileNames`` suggests the folder's name. The name is safe for a file, and short enough for the summary's name inside the folder. The two files are named after the folder: `<folder>.ndjson` and `<folder>.summary.json`. ``ExportFileWriter`` creates the folder, keeping one that's already there, and writes each file whole, the events first.

### The Core Data store

``CoreDataEventStore`` keeps events in a SQLite store, `events.sqlite`, in `Application Support/Brim/events/`. In the App Sandbox, that's inside the app's container. A store at `/dev/null` keeps the events in memory, for tests.

**An earlier install.** Brim 0.9.1 and earlier had the bundle identifier `sh.brim.app`, and so another container. On launch, before the stores open, the app copies that container's store, its settings, session names and Inspector view, and its windows' frames, once. It copies only what this install doesn't have yet, and only reads the earlier container, through a read-only exception in its entitlements. A store moved by `BRIM_EVENTS_DIR` is left alone.

- Each event is stored as its wire-format line, without its captured text. The text is kept in a record of its own, so it can be removed alone. Deleting an event deletes its text.
- A sequence number records arrival order. The number is read from the store each time, so two stores on the same file can't hand out the same number.
- Removed text must not survive on disk. The store uses SQLite's secure delete, which zeroes deleted content even in freed pages. It uses a rollback journal, deleted at each commit, rather than a write-ahead log, which would keep old pages around.
- The model is loaded once and shared by every store, because two loaded copies would both claim its classes.
- Every operation runs on the context's queue, saves or rolls back, and resets the context. The context therefore holds no objects between calls.

The stored line is the wire format, and fixtures pin it. A change that would change what's stored fails a test, so it's made on purpose, with a migration.

### Session names

``SessionNaming`` holds the names that the user gives sessions, as ``SessionNames``.

- A name is trimmed of whitespace and newlines, and cut to 60 characters. A blank name removes the session's name.
- Names are keyed by the session's key. When a session has copies folded into it, a name given to a copy applies to the session. Renaming the session clears its copies' names.
- Each name keeps when it was saved. Names saved before the history's retention days are dropped when they load, so a name never outlives the history it describes.
- ``UserDefaultsSessionNamesStore`` saves the names as JSON in the user's defaults, under `sessionNames`, on every rename. The saved form has its own types, so it changes only on purpose. Names that can't be read load as none.

### Settings

``Settings`` holds what the user chose:

- the warning and critical thresholds, as whole percentages
- whether to notify
- whether the log and probe sources run
- a predicate to read the log with, instead of the built-in one
- the retention's days

The settings are always valid:

- Warning runs from 30% to 95%, and critical from 35% to 100%. Moving one threshold into the other pushes the other 5 points along. When the thresholds are out of their ranges, or don't make a ``ContextBudget``, both go back to 60% and 85%.
- The retention is kept within 1 to 90 days.
- A predicate is trimmed. A blank predicate, or the built-in one, is kept as none.

``SettingsModel`` saves a change only when it changes a value. ``UserDefaultsSettingsStore`` saves the settings as JSON under `settings`. The saved form has its own types, with every key optional, so a key added later reads from an older save. Each value is checked again as it loads. Settings that can't be read load as the defaults.

### The inspector's view

``UserDefaultsInspectorViewStore`` keeps the inspector's Tokens or Timing choice under `inspectorView`. The choice sits behind ``InspectorViewStore`` rather than in ``Settings``, because ``Settings`` holds what the Settings window sets. A missing or unreadable value loads as Tokens. AppKit keeps the inspector and Compare windows' frames, in the app. The runs that Compare shows aren't kept across launches.
