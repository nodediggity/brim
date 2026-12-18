# The Inspector, Compare and Export

## The Inspector

**Open Inspector** (⌘I) shows the session you're on, or the latest, request by request. It opens in the popover; **Open in Window** gives it a window of its own, which stays open while you use the Simulator.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/inspector-dark.png">
  <img src="images/inspector-light.png" alt="The Inspector's Tokens tab: the context after each request, up to an overflow" width="900">
</picture>

- **Tokens:** the context after each request, stacked by part, with up to eight projected requests and where the session would cross a level or overflow.
- **Timing:** each request's time to its first token and to the end of its response. Time to first token comes from the log; the probe doesn't measure it.
- **Conversation, in order:** the instructions, tool descriptions, output format, and each prompt and response with their tokens. A request that ran out of context or failed is in red.
- **Captured text:** each request's prompt and response, when text capture is on in Settings and the app was relaunched with the probe. Each is cut to 4,096 characters.

## Comparing runs

**Compare Runs…** (⌘K), or **Compare…** in the Inspector, puts two sessions side by side, typically the same flow before and after a change to a prompt. Run A is the baseline and run B the change; pick each from its menu, or swap them. Brim suggests the session you're on as B and that app's previous run as A.

A sentence sums up the difference: how many tokens run B uses after the same number of requests, whether it runs out of context or crosses a level where A didn't (a run's card also says when its latest request failed), and how its instructions, tool descriptions and output format changed. Below are both runs' context, the difference, and each request's input tokens. **Open in Window** gives Compare its own window.

## Exporting a session

**Export Session…** (⌘E), or the share button in the Inspector, saves a folder holding the session's events, `.ndjson`, and a readable summary, `.summary.json`, with each request's tokens, growth and timing. **Include captured text** appears when the session has some, and is off unless you tick it. Brim keeps a session's events only for the history period set in Settings.
