# Presentation

How state becomes what the menu bar, the popover, the inspector, Compare, Settings and notifications show.

## Overview

Presentation follows one pattern throughout. A presenter in the core takes values (sessions, names, health, the time) and maps them to a view model: plain values with every string already worded for the locale. It hands the view model to a view protocol, such as ``MenuBarGlyphView`` or ``PopoverHeaderView``, only when it differs from the last one. The app's AppKit views implement those protocols and only draw.

So the views hold no rules, and everything a user reads is tested in the core.

### Wording and localisation

The text presenters word comes from string catalogs in `BrimCore`: one for the menu bar, one for the popover, one for the inspector, one for the comparison's banner, one for Compare, one for Export, one for Settings, one for notifications, and a shared one for wording several use, such as an app's `pid N` fallback. The app's own catalog holds its main menu. Presenters take the `Locale` and `Calendar` they word with, so tests fix both.

- Token counts are grouped for the locale, and `—` when unknown. Each count's ``Event/Exactness`` shows as a small badge (`exact`, `counted`, `~ est.`), or in its tooltip and spoken label when the number has no badge.
- A session's title is the user's name for it, else `Session <number> · <start time>`, in the locale's short time style.
- The time since a session's activity is `now` under 5 seconds, then whole seconds, minutes or hours, rounded down.
- An app's avatar takes one of five colours from a hash of its bundle id, else its name, so it's the same across launches.
- Latency is whole milliseconds, formatted rather than converted, since a timestamp from the wire can give a latency too large for an `Int`.

### The menu bar

``MenuBarPresenter`` turns the shown sessions, pause and the sources' health into a ``MenuBarGlyph``: a pane that fills from the bottom, and rows of text.

- **Styles.** Idle with no session, then ok, warning, critical or exceeded for one session's level (ok also when the fill is unknown), paused with the last numbers dimmed, and several when more than one session is shown. Every style differs in shape as well as colour, so the glyph reads without colour.
- **Rows.** The latest session's, and the second latest's when there are several; a count of the sessions without a row.
- **Tones.** With one session, the pane and its row take the level's tone, and an exceeded session sits on a solid red capsule. With several, each row has its own level's tone and the pane stays neutral. When everything is neutral, the glyph is a template image the menu bar tints.
- **Source problems.** A failed, degraded or reconnecting source marks the glyph.

The presenter compares what the glyph is made from before wording it, so an unchanged glyph costs nothing.

### The popover's state

``PopoverModel`` keeps the navigation (``PopoverNavigation``) over the tracked sessions and their names, and builds the ``PopoverState`` the presenters read. Its ``PopoverScreen`` is the selected session while it exists, else today's ended sessions while they're asked for, else what is live:

- **Live.** The overview whenever a session is shown, else the empty state's cards.
- **Ended today.** Sessions not shown whose last activity is today. A session lingering after it ended joins them once it leaves the focus.
- **A session.** One session in the focus layout, with a way back to where it was opened from.

Renaming happens in place. An edit ends when its session is no longer shown alone, and when its name changes from elsewhere, such as Clear Name, so a typed draft never saves over that change. A name given under a folded copy's key renames the session it was folded into.

### The popover's parts

``PopoverPresenter`` tells each part only when what it shows changes. The host's model is read at each presentation, since its availability can change while Brim runs.

- **The header** shows the Mac's model, each source's status (its accessibility label is also its tooltip), and the pause button. Under it, one line for each failed or degraded source's problem, in red or amber, with a path under the home directory worded from `~`, as Settings words where the history is.
- **The paused banner** shows while tracking is paused, with the time it paused.
- **The empty state** shows cards when no session is shown: problems first (the Mac's model unavailable, a simulator whose major version differs from the Mac's), then what Brim is listening on, or that no simulator is booted. While every source is turned off in Settings, a card says nothing is listened to, whatever is booted, with a button that opens Settings on its Sources tab.
- **The overview** has three summary tiles over the sessions grouped by simulator and app. The tiles count the shown sessions, the critical ones, and those that ran out of context. The last two filter the list while their count is above 0 or while chosen, and choosing the chosen one, or the first tile, lists every session again. Each row has a small bar, the menu bar's glyph for that session alone, and a caption: `<tokens> / <size> · <N> requests`, or what an overflow needed and by how much.
- **Relaunching.** Each app's card in the overview has a button that relaunches the app with the probe, and each session's ⋯ menu has Relaunch \<app\> with Probe after a separator. The button is disabled with the reason as its tooltip when the app can't be relaunched, becomes a spinner while it runs, and a failure shows under the app's name in amber with Dismiss.
- **The focus layout** shows one session: its card (the title, the big number, the context bar and its parts' legend), then either the overflow card with what to try and Open in Inspector, or the turns left, then the 8 newest requests with how each grew the context. A request still waiting shows a spinner while its session is live; the largest growth is highlighted, and the setup row captioned.
- **The menu** has Open Inspector (`⌘I`), enabled while there's a session, Compare Runs… (`⌘K`), enabled while there are two runs to compare, Export Session… (`⌘E`), enabled with Open Inspector, then Settings…, the Debug menu's latency line, and Quit. The shortcuts belong to the rows, so they work only while the rows show.
- **The pane.** While the inspector or Compare is in the popover, the presenter also tells the pane a ``PopoverPaneViewModel``: the inspector's ``InspectorPaneViewModel`` with the bar's header, the view, the content and whether Compare… is enabled, or Compare's ``ComparePaneViewModel``, which wins when both are open. It tells `nil` when the popover is its own size.

### The inspector

The inspector shows one session in depth, in the popover grown to 900 points or in one window of its own. ``InspectorModel`` holds which session that is, by its own key so a fold keeps it, whether the popover shows it, and the view, Tokens or Timing, which is one choice for both and kept across launches behind ``InspectorViewStore``.

- **Opening.** Open Inspector takes the session picked in the popover, else the most recently active one. Open in Window returns the popover to its own size, and the window shows the same session. Back returns the popover to its own size, and so does the session going. Escape does too, through ``Tracking/goBack()``, which leaves the pane before going back in the popover, and the panel closes only when there's nothing to go back from.
- **The header.** ``InspectorHeaderPresenter`` words the bar and the window's title and toolbar, Compare… and Export among them, whose items are named for its overflow menu: the avatar, `<app> — <session title>`, the simulator and the number of requests (the window adds the Mac's model), and the fill as the menu bar would draw it for the session alone, with its tokens and size in the level's colour and their exactness in a tooltip and the spoken label.
- **The Tokens view.** ``ContextChartPresenter`` words ``SessionTimeline`` as a chart of the context after each request: a bar per measured request, layered by part, with the latest one's total above it; the request that ran out of context, when it has no bar of its own, with what it needed; and the projected requests, dashed, alarming from the critical level, and striped where they overflow. The axis marks the size, the critical and warning thresholds and 0. A footnote gives the projection's step and where it crosses each threshold and overflows, or which request ran out of context. Without a bar, or without the context's size to draw one against, it says why: no completed request yet, a runtime that logs no counts per request, as on iOS 26, where each request is still a turn and not a failure, or a size not known yet.
- **The Timing view.** ``TimingPresenter`` charts each request with a duration against the longest, finished or not, its first token below the rest when the log measured it, with a note when none was.
- **The conversation card.** ``ConversationPresenter`` lists what fills the context, in order: the setup's parts, then a row per earlier turn and the latest prompt and response apart, each with its exactness mark, a `long` tag on a long prompt, the request that ran out of context in red and without a mark, and the total. A request without counts reads `Request N` with `—`.
- **The timing card.** Each completed request, newest first: its duration, its first token, and the share of its input that was cached, as a bar and a percentage, at most the whole input.
- **Captured text.** Under the timing card, the panel <doc:Relaunch> describes. Each row reads as `Request N:` and its preview, an open row closes when another session is shown, and Open Privacy Settings opens Settings on Privacy & data.
- **Accessibility.** Each bar and row is one spoken sentence, as in the popover. A Tokens bar gives its number, total, exactness and parts; a projected one its estimate or that it would run out of context; a failed one what it needed. A Timing bar gives its duration and first token, a conversation row its count and exactness, and a row of the timing card its duration, first token and cached share.

``InspectorContentPresenter`` puts the chosen view's chart above the conversation and timing cards and the captured text as an ``InspectorContentViewModel``. The pane is worded the same way in the popover and the window, and its part names are the popover's. ``InspectorPresenter`` tells the window, through ``InspectorWindowView``, only when what it shows changes: the session's ``InspectorPaneViewModel`` from an ``InspectorState``, or the ``InspectorPlaceholderViewModel`` saying how to inspect a session when there's none. The session's name comes with the ``InspectedSession``, since the popover's list may not show it.

### Compare

Compare sets two runs side by side: A, the baseline, and B, the change, such as a run before and after a prompt was changed. Like the inspector, it shows in the popover grown to 900 points or in one window of its own. ``CompareModel`` holds the two runs by their own keys, so a fold keeps them and a gone run is none, and whether the popover shows Compare. The runs are kept between openings for the run of the app, not across launches.

- **The runs.** A run is comparable once it has a request with a token total; the comparable runs are listed most recently active first, and two are needed to open Compare. Opening sets B to the session picked in the popover, or the inspected one, else keeps it, else takes the most recently active run. A stays unless it's empty, gone or B; then it's the latest run started before B, of B's app if there is one, else the latest started before B, else the most recently active other run. The pickers set either run, even to the same one, and the swap exchanges them.
- **Opening.** Compare Runs… opens it on the picked session, and Compare… in the inspector's bar or the inspector window's toolbar on the inspected one. Back leaves it, for the inspector when it was opened over it, else for the session or the sessions the popover showed, and so does Escape, through ``Tracking/goBack()``. Open in Window returns the popover to its own size, and the window shows the same runs; shown on its own, the window keeps the runs chosen before, else compares the latest two.
- **The pickers.** ``ComparePickersPresenter`` words each picker: its badge, `<app> · <session title>` or "Choose a run", and a detail line with the simulator, the number of requests and the tokens, their exactness in a tooltip and the spoken value. Each picker's menu lists the comparable runs with that detail, the chosen one ticked. Without two different runs, a note says what's missing in place of the comparison: two runs with token counts, a run for each, or two different runs.
- **The comparison.** ``ComparisonPresenter`` words a ``SessionComparison`` as a ``ComparisonViewModel``: the banner's relative difference, rounded, with an arrow and "less" or "more" in blue or amber, beside the comparison's summary, or the summary alone when the difference rounds to 0% or nothing is compared; a card for each run with its context at the compared request, its fill and level, a bar with the warning marker, and the turns left or that it ran out; and the difference card with the signed difference and its share of A, in blue or amber unless there's none, each changed setup part, the steady change, and how many requests were compared when the runs have different numbers of measured requests. The table gives the input of each request in both runs, as bars against the largest input and as numbers, with B − A. Signed numbers use the locale's minus sign.
- **Accessibility.** Each number's exactness is its tooltip, the less exact of the two runs' for a difference. The banner, each card and each row of the table is one spoken sentence, and each picker reads as a pop-up button named Run A or Run B, with its run as the value. Tab reaches a picker, and Space, Return or Down Arrow opens its menu.

``CompareContentPresenter`` puts the pickers above the comparison as a ``CompareContentViewModel``, worded the same way in the popover and the window. ``ComparePresenter`` tells the window, through ``CompareWindowView``, only when what it shows changes, from a ``CompareState``. The runs' names come with the ``ComparedRuns``, since the popover's list may not show them.

### Export

Export saves one session as a folder holding two files: its stored events and a readable summary.

- **Starting.** Export Session… and `⌘E` in the popover export the session Open Inspector would show; the share button in the inspector's bar and the window's toolbar export the inspected one. Each is enabled whenever there's a session. One export runs at a time: another asked for while a panel is open does nothing.
- **The flow.** ``ExportFlow`` prepares the export before asking where to save it, so a session with nothing stored shows the alert at once, without a save panel. It does nothing without a session or when the panel is cancelled, writes where chosen, and shows both files in Finder; a failure to write shows the alert. It reaches the panel, the alert and Finder through ``ExportView``.
- **The wording.** ``ExportPresenter`` words the save panel, titled "Export Session" and saying what it saves, with the suggested folder name `<app> - <session title>` and, when the session has captured text, Include captured text, and the alert "Couldn't export the session", with the error's own description, or that Brim has no stored events for the session.

### Settings

``SettingsPresenter`` words the ``Settings``, the predicate editor's state and what the launch restored as a ``SettingsViewModel`` for a ``SettingsView``, in three tabs:

- **Context budget.** The warning and critical sliders in steps of 5 with their percentages, and Restore defaults naming 60% and 85%. The menu bar and the popover read the thresholds from the settings. Under them, the notifications switch, with a caption while it's on and the user has turned Brim's notifications off in System Settings; the permission is read again as the window shows and as a tab is chosen, and turning the switch on asks for it while the user hasn't decided.
- **Sources.** The log's and the probe's switches, and the predicate in use (the built-in one when there's none) with Use default and Apply. Apply is offered once the text differs from the predicate in use; while a check runs a spinner shows, and a predicate that wasn't applied shows why under it.
- **Privacy & data.** The capture switch, with what turning it on and off does, then the retention in days, where the history is (from the home directory as `~`, revealed in Finder when clicked), what the launch restored (with the lines it couldn't read, when there were any) once it restored anything, and Delete all data, which asks first.

The context bar shows the parts other than the free space as shares of the whole, or one fill without parts, or stripes once the context ran out, with the warning and critical thresholds marked.

### Notifications

``AlertNotificationPresenter`` words an alert as an ``AlertNotification``:

- **Critical.** `<app> is at <N%> of its context`, then the session's title as the popover shows it, `<tokens> / <size> tokens. It's past the critical level.`
- **Out of context.** `<app> ran out of context`, then what the request needed and what the window holds, or the window's size, or "the context window" when the size is unknown. The window is the size the overflow reported, else the session's, as the popover's overflow card gives it.

A count from an estimated measurement reads "about"; the others carry no exactness, unlike the popover's. The identifier is the session's key and the kind, so the system replaces rather than repeats one, and the notification carries the key, so a click finds its session, folded or restored, after a relaunch.

``AlertNotifier`` shows one only when the user allows: it asks the first time one is due while the user hasn't decided, and notifications due meanwhile wait for that one answer. One the user hasn't allowed is dropped, not kept for later, and one no longer due once the user has answered, with the switch turned off or its session deleted meanwhile, isn't shown. It tells of a change in what the user decided, so Settings shows the caption as soon as it's known. A click opens its session in the popover, or the popover as it was once the session is gone.
