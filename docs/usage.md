# Usage

Brim lives in the menu bar. Click it to open the popover. Everything else is one click or shortcut from there.

## The menu bar

The glyph is a window pane, with a percentage beside it. The pane fills from the bottom as the latest active session's context fills.

| Glyph | Looks like | When |
|---|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/glyph-idle-dark.png"><img src="images/glyph-idle-light.png" alt="An empty, dimmed pane" width="33"></picture> | Empty, dimmed | No active session. |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/glyph-ok-dark.png"><img src="images/glyph-ok-light.png" alt="A neutral pane at 38%" width="64"></picture> | Filled, neutral | Below the warning level, 60% by default. |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/glyph-warning-dark.png"><img src="images/glyph-warning-light.png" alt="An amber pane at 64%" width="66"></picture> | Amber, a line breaking out of the pane | At or above the warning level. |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/glyph-critical-dark.png"><img src="images/glyph-critical-light.png" alt="A red pane at 91%" width="64"></picture> | Red | At or above the critical level, 85% by default. |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/glyph-full-dark.png"><img src="images/glyph-full-light.png" alt="A red capsule saying Full" width="66"></picture> | Red capsule with a warning sign and **Full** | A request ran out of context, whatever the levels. |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/glyph-several-dark.png"><img src="images/glyph-several-light.png" alt="Full above 64%" width="57"></picture> | Two values, one above the other | Two or more sessions are active at once. Brim shows the two latest, each as a percentage or **Full** in its level's colour. The pane follows the latest. |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/glyph-paused-dark.png"><img src="images/glyph-paused-light.png" alt="A dashed pane with pause bars" width="64"></picture> | Dashed, with pause bars, dimmed | Tracking is paused. |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/glyph-source-problem-dark.png"><img src="images/glyph-source-problem-light.png" alt="A pane with a ring cut into its corner" width="64"></picture> | A small ring cut into the corner | A source has a problem. Open the popover to see which one. |

A session counts as active until it ends, or until 10 minutes pass without a request.

## The popover

The header shows the model the Simulator uses, which is your Mac's, as **macOS 27.0 model**. Hover over it to see whether Apple Intelligence is on. The header also shows the two sources: **Log**, the simulators' log, and **Probe**, apps launched with the probe. A filled dot means a source is running, and a ring means it's off. A problem with a source shows under the header.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/popover-dark.png">
  <img src="images/popover-light.png" alt="The popover listing four sessions by simulator and app, with tiles counting the active, critical and out-of-context ones" width="456">
</picture>
</p>

The pause button freezes the numbers. Brim drops the events that arrive while it's paused, rather than holding them, and **Resume** carries on from there.

### Before there's a session

| Card | Means |
|---|---|
| Ready, nothing to watch yet | No simulator is booted. **Open Simulator** opens it. |
| Listening on … | Brim is watching the booted simulators. Sessions appear as soon as your app calls the model. |
| Not listening | Both sources are off in Settings. |
| The Simulator may not reach the model | A booted simulator's major version differs from your Mac's. See [Troubleshooting](troubleshooting.md). |
| Apple Intelligence is off, or still downloading | The Simulator uses your Mac's model, so requests fail until it's ready. |

### Sessions

A session is one conversation with the model, a `LanguageModelSession`, with its own context window. Each exchange in it is a request.

The popover lists the active sessions, grouped by simulator and then by app. Each shows its fill, the tokens used and the requests so far. The tiles at the top count the active sessions, the critical ones and those that ran out of context. Click **critical** or **ran out of context** to list only those. **Ended today** lists the sessions that ended today.

If a session's latest request failed with an error other than running out of context, its row says so, as **Request 1 failed · — / 4,096**. [Troubleshooting](troubleshooting.md#a-request-failed) says how to find out why.

Sessions are named **Session 1 · 7:56 AM** and so on. To name one, right-click it and choose **Rename Session…**, or double-click its title on its own screen.

### The menu

| Row | Shortcut | |
|---|---|---|
| Open Inspector | ⌘I | Every request of a session in detail, in [the Inspector](inspector-and-compare.md#the-inspector). |
| Compare Runs… | ⌘K | Two sessions side by side, in [Compare](inspector-and-compare.md#comparing-runs). It needs two sessions with token counts. |
| Export Session… | ⌘E | Saves the session's events and a summary, as in [Exporting a session](inspector-and-compare.md#exporting-a-session). |
| Settings… | ⌘, | |
| Debug | | How long events take to reach Brim. |
| Quit Brim | ⌘Q | |

Escape steps back, and closes the popover from its first screen.

## A session

Click a session to see it on its own. Beside its title, device and status is a ⋯ menu, where you can rename the session or [relaunch its app with the probe](how-it-works.md#the-probe).

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/session-dark.png">
  <img src="images/session-light.png" alt="A trip planner chat at 64%, its context split into instructions, tools, output format and turns, with about 4 turns left and its recent requests" width="400">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/session-full-dark.png">
  <img src="images/session-full-light.png" alt="A story session that ran out of context: request 3 needed 4,512 tokens, 416 over, with what to try" width="400">
</picture>
</p>

- **How full it is:** the percentage, the tokens used of the window's 4,096, and the tokens left. A badge says how the count was made: **EXACT**, **COUNTED** or **~ EST.** [How exact each number is](how-it-works.md#how-exact-each-number-is) explains the three.
- **Where the tokens go:** the bar splits the context into **Instructions**, **Tool descriptions**, **Output format**, **Earlier turns** and the **Latest response**, with what's **Free**. The first three need the probe. Without it, the bar shows only the total. Two ticks mark the warning and critical levels.
- **Turns left:** "About 4 more turns at the current pace" divides the tokens left by how much the context has grown per request, not counting the first. It's always an estimate, as one long prompt can take several turns' worth at once.
- **Recent requests:** the last eight, newest first. Each shows its input, cached and output tokens, its time, and how much it grew the context. The first request's growth is the session's **setup**. The largest growth is marked ▲, and a request that failed says **failed**.

When a request runs out of context, the session shows how many tokens it needed, how far over the window it went, and how much of the window the earlier turns take. It also suggests what to try: start a new session that carries a summary forward, or trim the earlier turns.

## Settings

### Context budget

| Setting | Default | |
|---|---|---|
| Warning (amber) from | 60% | 30% to 95%, in steps of 5. |
| Critical (red) from | 85% | 35% to 100%, in steps of 5. |
| Notify when a session reaches critical or runs out of context | On | Brim sends at most one notification of each kind per session. Click one to open the session. |

The menu bar shows **Full** once a session has run out of context, whatever the levels.

### Sources

Settings labels the two sources by tier: the log is tier A and the probe is tier C. [How it works](how-it-works.md) describes both.

| Setting | Default | |
|---|---|---|
| Unified log (tier A) | On | Streams each booted simulator's log. Exact token counts on iOS 27 and later. |
| Probe (tier C) | On | Listens for apps launched with the probe. |
| Log predicate (advanced) | Brim's own | Which log lines to read. Brim checks a new predicate with `log show` on a booted simulator before it uses it. **Use default** puts Brim's own back. |

### Privacy & data

| Setting | Default | |
|---|---|---|
| Capture prompt and response text | Off | From then on, apps relaunched with the probe send each prompt and response. Turning it off deletes the captured text, including from history. |
| Keep history for | 7 days | 1 to 90 days. |
| Delete all data… | | Deletes every stored event, and the sessions made from them. Session names and settings stay. |

[Privacy](privacy.md) says where the data is kept.

The Inspector, Compare and Export have [a page of their own](inspector-and-compare.md).
