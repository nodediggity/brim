# Usage

Brim lives in the menu bar. Click it to open the popover; everything else is one click or shortcut from there.

## The menu bar

The glyph is a window pane that fills from the bottom as the latest active session's context fills, with the percentage beside it.

| Glyph | When |
|---|---|
| Empty, dimmed | No active session. |
| Filled, neutral | Below the warning level, 60% by default. |
| Amber, a line breaking out of the pane | At or above the warning level. |
| Red | At or above the critical level, 85% by default. |
| Red capsule with a warning sign and **Full** | A request ran out of context, whatever the levels. |
| Two values, one above the other | Two or more sessions are active at once: the two latest, each a percentage or **Full**, each in its level's colour. The pane follows the latest. |
| Dashed, with pause bars, dimmed | Tracking is paused. |

<img src="images/menu-bar-dark.png" alt="The menu bar with two sessions: the latest full, its pane red, the other at 8%" width="63">

A small ring cut into the corner means a source has a problem: open the popover to see which. A session counts as active until it ends, or after 10 minutes without a request.

## The popover

The header shows the model the Simulator uses, which is your Mac's (**macOS 27.0 model**; hover for whether Apple Intelligence is on), and the two sources: **Log**, the simulators' log, and **Probe**, apps launched with the probe. A filled dot means a source is running, a ring that it's off. A problem with a source shows under the header.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/popover-dark.png">
  <img src="images/popover-light.png" alt="The popover with three sessions, one out of context" width="360">
</picture>

The pause button freezes the numbers. Events that arrive while paused are dropped, not held; **Resume** carries on from there.

### Before there's a session

| Card | Means |
|---|---|
| Ready, nothing to watch yet | No simulator is booted. **Open Simulator** opens it. |
| Listening on … | Brim is watching the booted simulators. Sessions appear as soon as your app calls the model. |
| Not listening | Both sources are off in Settings. |
| The Simulator may not reach the model | A booted simulator's major version differs from your Mac's. See [Troubleshooting](troubleshooting.md). |
| Apple Intelligence is off, or still downloading | The Simulator uses your Mac's model, so requests fail until it's ready. |

### Sessions

A session is one conversation with the model, a `LanguageModelSession`, with its own context window; each exchange is a request. The popover lists the active sessions, grouped by simulator, then by app, each with its fill, tokens used and requests so far. The tiles at the top count the active sessions, the critical ones and those that ran out of context; click **critical** or **ran out of context** to list only those. **Ended today** lists today's sessions that have ended. When a session's latest request failed with an error other than running out of context, its row says so, as **Request 1 failed · — / 4,096**; [Troubleshooting](troubleshooting.md#a-request-failed) says how to see why.

Sessions are named **Session 1 · 7:56 AM** and so on. To name one, right-click it and choose **Rename Session…**, or double-click its title on its own screen.

### The menu

| Row | Shortcut | |
|---|---|---|
| Open Inspector | ⌘I | Every request of a session in detail. |
| Compare Runs… | ⌘K | Two sessions side by side. Needs two sessions with token counts. |
| Export Session… | ⌘E | Saves the session's events and a summary. |
| Settings… | ⌘, | |
| Debug | | How long events take to reach Brim. |
| Quit Brim | ⌘Q | |

Escape steps back, and closes the popover from its first screen.

## A session

Click a session to see it on its own. With the session's title, device and status are a ⋯ menu, to rename it or [relaunch its app with the probe](how-it-works.md#the-probe).

<img src="images/session-dark.png" alt="A session at 8%, with where its tokens go, turns left and its recent requests" width="360">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/session-full-dark.png">
  <img src="images/session-full-light.png" alt="A session that ran out of context, with what to try" width="360">
</picture>

- **How full it is:** the percentage, the tokens used of the window's 4,096, and the tokens left. A badge says how the count was made: **EXACT**, **COUNTED** or **~ EST.** See [How exact each number is](how-it-works.md#how-exact-each-number-is).
- **Where the tokens go:** the bar splits the context into **Instructions**, **Tool descriptions**, **Output format**, **Earlier turns** and the **Latest response**, with what's **Free**. The first three need the probe; without it the bar shows the total. Two ticks mark the warning and critical levels.
- **Turns left:** "About 4 more turns at the current pace" is the tokens left divided by how much the context has grown per request, after the first. It's always an estimate: a long prompt can take several turns' worth at once.
- **Recent requests:** the last eight, newest first, with each one's input, cached and output tokens, its time, and how much it grew the context. The first request's growth is the session's **setup**; the largest growth is marked ▲, and a request that failed says **failed**.

When a request runs out of context, the session shows how many tokens it needed, how far over the window it went, and how much of the window the earlier turns take, with what to try: start a new session carrying a summary forward, or trim the earlier turns.

## Settings

### Context budget

| Setting | Default | |
|---|---|---|
| Warning (amber) from | 60% | 30% to 95%, in steps of 5. |
| Critical (red) from | 85% | 35% to 100%, in steps of 5. |
| Notify when a session reaches critical or runs out of context | On | At most one notification per session for each; click one to open the session. |

The menu bar shows **Full** once a session has run out of context, whatever the levels.

### Sources

| Setting | Default | |
|---|---|---|
| Unified log (tier A) | On | Streams each booted simulator's log. Exact token counts on iOS 27 and later. |
| Probe (tier C) | On | Listens for apps launched with the probe. |
| Log predicate (advanced) | Brim's own | Which log lines to read. Brim checks a new one with `log show` on a booted simulator before using it. **Use default** puts Brim's back. |

### Privacy & data

| Setting | Default | |
|---|---|---|
| Capture prompt and response text | Off | Apps relaunched with the probe from then on send each prompt and response. Turning it off deletes captured text, including from history. |
| Keep history for | 7 days | 1 to 90 days. |
| Delete all data… | | Deletes every stored event and the sessions shown from them. Names and settings stay. |

See [Privacy](privacy.md) for where the data is kept.

The Inspector, Compare and Export are in [their own page](inspector-and-compare.md).
