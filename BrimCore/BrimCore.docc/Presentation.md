# Presentation

How state becomes what the menu bar, the popover, the inspector, Compare, Settings and notifications show.

## Overview

Presentation follows one pattern throughout. A presenter in the core takes values, such as sessions, names, health and the time. It maps them to a view model: plain values with every string already worded for the locale. The presenter hands the view model to a view protocol, such as ``MenuBarGlyphView`` or ``PopoverHeaderView``, only when it differs from the last one. The app's AppKit views implement those protocols and only draw.

The views therefore hold no rules, and the core's tests cover everything a user reads. What each screen shows is described for users in `docs/usage.md` and `docs/inspector-and-compare.md`, and the presenters' tests pin it down. This article keeps the rules that run through every screen and the choices the code doesn't explain.

### Wording and localisation

The text that presenters word comes from string catalogs in `BrimCore`. The menu bar, the popover, the inspector, the comparison's banner, Compare, Export, Settings and notifications each have one. A shared catalog holds wording that several of them use, such as an app's `pid N` fallback. The app's own catalog holds its main menu. Presenters take the `Locale` and `Calendar` they word with, so tests fix both.

These rules hold on every surface:

- A token count is grouped for the locale, and reads `—` when it's unknown.
- A count's ``Event/Exactness`` shows as a small badge: `exact`, `counted` or `~ est.`. When the number has no badge, the exactness goes in its tooltip and spoken label.
- A session's title is the user's name for it. Without a name, the title is `Session <number> · <start time>`, in the locale's short time style.
- The time since a session's activity reads `now` under 5 seconds. After that, it's whole seconds, minutes or hours, rounded down.
- An app's avatar takes one of five colours from a hash of its bundle ID, or of its name without one. The hash keeps the colour the same across launches.
- Latency is whole milliseconds. It's formatted rather than converted, because a timestamp from the wire can give a latency too large for an `Int`.
- A path under the home directory is worded from `~`, in the popover's source problems and in Settings alike.
- A signed number uses the locale's minus sign.

### The menu bar

``MenuBarPresenter`` turns the shown sessions, pause and the sources' health into a ``MenuBarGlyph``. Every style of the glyph differs in shape as well as colour, so the glyph reads without colour. When everything in the glyph is neutral, it's a template image, and the menu bar tints it. The presenter compares what the glyph is made from before wording it, so an unchanged glyph costs nothing.

### The popover

``PopoverModel`` keeps the navigation (``PopoverNavigation``) over the tracked sessions and their names. It builds the ``PopoverState`` that the presenters read. ``PopoverPresenter`` tells each part only when what it shows changes.

The presenter reads the host's model at each presentation, because the model's availability can change while Brim runs.

Renaming happens in place. An edit ends when its session is no longer shown alone. An edit also ends when the session's name changes from elsewhere, such as Clear Name, so a typed draft never saves over that change. A name given under a folded copy's key renames the session it was folded into.

The menu's shortcuts belong to its rows. They work only while the rows show.

While the inspector or Compare is in the popover, the presenter also tells the pane a ``PopoverPaneViewModel``. Compare's pane wins when both are open. The presenter tells `nil` when the popover is its own size.

### The inspector

The inspector shows one session in depth, in the popover grown to 900 points or in a window of its own. ``InspectorModel`` holds which session that is by the session's own key, so a fold keeps it. The view, Tokens or Timing, is one choice for the popover and the window. ``InspectorViewStore`` keeps that choice across launches.

Escape goes back through ``Tracking/goBack()``. It leaves the pane before it goes back in the popover, and the panel closes only when there's nothing to go back from.

Without a bar to draw, the Tokens view says why. A runtime that logs no counts per request, as iOS 26 does, is one reason. Each request on such a runtime is still a turn, not a failure.

``InspectorContentPresenter`` words the pane the same way in the popover and the window, and the pane's part names are the popover's. ``InspectorPresenter`` tells the window, through ``InspectorWindowView``, only when what it shows changes. The session's name comes with the ``InspectedSession``, because the popover's list may not show that session.

### Compare

Compare sets two runs side by side: A, the baseline, and B, the change. Like the inspector, it shows in the popover or in a window of its own. ``CompareModel`` holds the two runs by their own keys, so a fold keeps them, and a run that's gone is none. The runs are kept between openings while the app runs, but not across launches.

Opening Compare picks the runs this way:

| Run | Chosen as |
|---|---|
| B | The session picked in the popover, or the inspected one. Without either, B stays as it was, or else becomes the most recently active run. |
| A | A stays unless it's empty, gone or the same as B. Otherwise A becomes the latest run of B's app started before B, then the latest run started before B, then the most recently active other run. |

A run is comparable once it has a request with a token total. Compare needs two comparable runs to open. The pickers can set either run, even to the same one, and the swap exchanges them.

``CompareContentPresenter`` words the pane the same way in the popover and the window. ``ComparePresenter`` tells the window, through ``CompareWindowView``, only when what it shows changes. The runs' names come with the ``ComparedRuns``, because the popover's list may not show them.

### Export

``ExportFlow`` prepares an export before it asks where to save it. A session with nothing stored therefore shows the alert at once, without a save panel. One export runs at a time, so another export asked for while a panel is open does nothing. The flow reaches the panel, the alert and Finder through ``ExportView``, and ``ExportPresenter`` words them.

### Settings

``SettingsPresenter`` words the ``Settings``, the predicate editor's state and what the launch restored as a ``SettingsViewModel`` for a ``SettingsView``.

The notification permission is read again when the window shows and when a tab is chosen. Turning the notifications switch on asks for the permission while the user hasn't decided. Apply is offered once the predicate's text differs from the predicate in use.

### Notifications

``AlertNotificationPresenter`` words an alert as an ``AlertNotification``. A count from an estimated measurement reads "about". The other counts carry no exactness, unlike the popover's.

A notification's identifier is the session's key and the alert's kind, so the system replaces a notification rather than repeating it. The notification carries the key, so a click finds its session after a relaunch, even once the session is folded or restored.

``AlertNotifier`` shows a notification only when the user allows it:

- It asks for permission the first time a notification is due while the user hasn't decided. Notifications due meanwhile wait for that one answer.
- A notification the user hasn't allowed is dropped, not kept for later.
- A notification that's no longer due once the user answers isn't shown. The switch may have been turned off, or the session deleted, in the meantime.
- The notifier tells of a change in what the user decided, so Settings shows its caption as soon as the answer is known.

A click opens the notification's session in the popover. Once the session is gone, the click opens the popover as it was.
