# Insights

What a session's requests did to its context, over time, and against another run.

## Overview

Three values are derived from a ``Session`` on demand, and none of them is stored:

| Value | Says |
|---|---|
| ``SessionInsights`` | How each request grew the context. |
| ``SessionTimeline`` | What the context held after each request. |
| ``SessionComparison`` | How two runs differ, side by side. |

The popover shows the insights. The inspector's Tokens view draws the timeline, and Compare shows a comparison.

Every token count carries an ``Event/Exactness``. The setup parts are always `counted`, because they're measured in the app. A value derived from several counts is as exact as the least exact of them. The counts come from an untrusted producer. Any sum or estimate that wouldn't fit in an `Int` is therefore left out rather than trapping.

### Rows and growth

``SessionInsights`` has one ``SessionInsights/Row`` for each request, numbered from 1 in request order. A request with an effective total is measured.

- The first measured request is the **setup** row. Its growth is the session's setup (the instructions, the tools and the first turn), so its growth is the whole total.
- Each later measured request is a **turn**. A turn's growth is its total minus the previous measured request's total. Growth can be negative, when the host trimmed the history.
- A row's added input is what the request added before generating. It's the request's input minus the previous measured request's total.

These values come from the rows:

| Value | Is |
|---|---|
| **Largest growth** | The turn that grew the context most, once there are two turns to compare. On a tie, it's the earliest. |
| **Average turn growth** | The turns' mean growth. |
| **Tokens left** | The room in the context, as exact as the context's measurement. It's 0 once the context is full or the session has overflowed. |
| **Turns left** | An estimate of how many more requests fit at the average growth. There's none without a positive average, and none once the session has overflowed. |
| **Overflow request** | The last request that started by the overflow, because the overflow doesn't say which request failed. |

### The context bar

The context bar's ``SessionInsights/Share`` values sum to the context size. They're empty while the context or its size is unknown. The shares come in this order:

1. The measured setup parts: the instructions, the tool definitions and the output format. Each part is capped by what the parts before it leave of the context used, and it's skipped when it comes to 0.
2. The rest of the context used. The latest response is apart when the context is the total of the request that completed last.
3. The free space.

Once the session has overflowed, the whole context counts as used, whatever the context last measured.

### The timeline

``SessionTimeline`` holds what a chart of the session would draw.

**Bars.** There's a ``SessionTimeline/Bar`` for each completed, measured request. A bar is the request's total, split from bottom to top into three layers. The setup parts come first, each capped by the room that the response leaves. The earlier turns come next, and they hold this prompt and any unmeasured setup. The response is on top. Bars keep their request's number, so the numbers skip requests without a bar.

**Turns.** There's a ``SessionTimeline/Turn`` for each completed request in the conversation list. A request without counts is still a turn, as every request is on iOS 26. Only the overflow request without counts ran out of context. When that request has no bar, the timeline draws it as the **failed slot**. A turn's prompt is what the request added: its prompt and the framework's overhead for each turn. For the setup row, the prompt is the input less the setup parts known so far. While the setup is unmeasured, the setup row's prompt may still hold setup.

**Long prompts.** A prompt is long at twice the median of the comparable prompts, and at 50 tokens or more. The median is the upper middle, and it needs three prompts. A prompt that holds unmeasured setup isn't comparable. Neither is a prompt that isn't positive.

**Projections.** From the last bar, the timeline projects the next requests at the average turn growth, rounded. It projects up to 8 requests, or until one would overflow. A projected total is capped at the context size. The first projection to reach the warning or critical threshold from below is marked.

### Comparing two runs

``SessionComparison`` compares run A, the baseline, with run B, the change. The runs are compared after the same number of measured requests, which is the shorter run's count. A longer run therefore doesn't look worse for being longer.

| Part | Holds |
|---|---|
| ``SessionComparison/Row`` | One for each measured request of either run: each run's input, and B's minus A's. Only the first rows, up to the shorter run's count, are compared. |
| ``SessionComparison/Side`` | One run at the compared request: its context, fill, level and turns left. The context is the compared request's total, or the session's newest measurement when no request is compared. With no request compared, a side describes the whole run. A side says whether the run overflowed only when every measured request of that run is compared. |
| ``SessionComparison/PartChange`` | A setup part that either run has: each run's tokens, and the delta. A run's tokens are none when the run has no value for the part and its setup isn't measured. The delta counts a part that isn't measured as 0. |
| ``SessionComparison/SteadyChange`` | A run of equal deltas that ends at the last compared request. It's at least two long, and its last delta is known and isn't 0. |

The ``SessionComparison/Banner`` says the outcome as data, so a view can word it in any language. There's no banner until both runs have a measured request to compare. The banner's statement is one of these:

- The steady change, after which B ends at a different total from A. This statement is used when the totals moved the same way as the steady change, because longer responses can outweigh the change.
- Both runs use the same context after the compared requests.
- The runs use different contexts after the compared requests.

The banner's clause, if there is one, says that B doesn't run out where A did, or that B runs out where A didn't. Otherwise, when both levels are known and differ, the clause names the threshold between them. That's critical when the higher level is critical or exceeded, and warning otherwise. The clause says whether B stays below the threshold or crosses it. The banner also names the setup part that changed most, the first in order on a tie.
