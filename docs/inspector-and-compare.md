# The Inspector, Compare and Export

## The Inspector

**Open Inspector** (⌘I) shows the session you're on, or the latest one, request by request. It opens in the popover. **Open in Window** gives it a window of its own, which stays open while you use the Simulator.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/inspector-dark.png">
  <img src="images/inspector-light.png" alt="The Inspector window: the context after each request stacked by part, projected to cross 85% on request 8 and overflow on request 10, with the conversation and timing below" width="900">
</picture>
</p>

- **Tokens:** the context after each request, stacked by part, with up to eight projected requests and where the session would cross a level or overflow.
- **Timing:** each request's time to its first token and to the end of its response. Time to first token comes from the log, because the probe doesn't measure it.
- **Conversation, in order:** the instructions, tool descriptions, output format, and each prompt and response with their tokens. A request that ran out of context or failed is in red.
- **Captured text:** each request's prompt and response, when text capture is on in Settings and the app was relaunched with the probe. Each is cut to 4,096 characters.

## Comparing runs

**Compare Runs…** (⌘K), or **Compare…** in the Inspector, puts two sessions side by side. Typically they're the same flow, before and after a change to a prompt. Run A is the baseline and run B is the change. Pick each from its menu, or swap them. Brim suggests the session you're on as B, and that app's previous run as A.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/compare-dark.png">
  <img src="images/compare-light.png" alt="Compare: run B, sending its output format once, uses 13% less, ending at 2,277 tokens instead of 2,618" width="900">
</picture>
</p>

A sentence sums up the difference. It says:

- how many tokens run B uses after the same number of requests;
- whether B runs out of context, or crosses a level, where A didn't;
- how B's instructions, tool descriptions and output format changed.

Each run's card also says when its latest request failed. Below the cards are both runs' context, the difference between them, and each request's input tokens. **Open in Window** gives Compare a window of its own.

## Exporting a session

**Export Session…** (⌘E), or the share button in the Inspector, saves a folder with two files:

- the session's events, as `.ndjson`;
- a readable summary, as `.summary.json`, with each request's tokens, growth and timing.

**Include captured text** appears when the session has some, and it's off unless you tick it. Brim keeps a session's events only for the history period set in Settings, so export a session before then.
