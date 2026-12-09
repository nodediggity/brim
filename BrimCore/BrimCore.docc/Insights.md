# Insights

What a session's requests did to its context, over time, and against another run.

## Overview

Three values are derived from a ``Session`` on demand, and none of them is stored: ``SessionInsights`` says how each request grew the context, ``SessionTimeline`` draws the context after each request, and ``SessionComparison`` sets two runs side by side. The popover shows the insights; no surface shows the timeline or a comparison yet.

Every token count carries an ``Event/Exactness``. The setup parts are always `counted`, as they're measured in the app. A value derived from several counts is as exact as the least exact of them. The counts come from an untrusted producer, so any sum or estimate that wouldn't fit in an `Int` is left out rather than trapping.

### Rows and growth

``SessionInsights`` has one ``SessionInsights/Row`` per request, numbered from 1 in request order. A request with an effective total is measured.

- The first measured request is the **setup** row: its growth is the session's setup (the instructions, the tools and the first turn), so it's the whole total.
- Each later measured request is a **turn**: its growth is its total minus the previous measured request's. Growth can be negative, when the host trimmed the history.
- A row's added input is what the request added before generating: its input minus the previous measured request's total.

From the rows:

- The **largest growth** is the turn that grew the context most, the earliest on a tie, once there are two turns to compare.
- The **average turn growth** is the turns' mean growth.
- **Tokens left** is the room in the context, as exact as the context's measurement, and 0 once it's full or the session has overflowed.
- **Turns left** estimates how many more requests fit at the average growth. There is none without a positive average, and none once the session has overflowed.
- The **overflow request** is the last request that started by the overflow, since the overflow doesn't say which one failed.

### The context bar

The context bar's ``SessionInsights/Share`` values sum to the context size, and are empty while the context or its size is unknown. In order:

1. the measured setup parts (instructions, tool definitions and output format), each capped by what the parts before it leave of the context used, and skipped when it comes to 0;
2. the rest of the context used, with the latest response apart when the context is the total of the request that completed last;
3. the free space.

Once the session has overflowed, the whole context counts as used, whatever it last measured.

### The timeline

``SessionTimeline`` holds what a chart of the session would draw:

- a ``SessionTimeline/Bar`` for each completed, measured request: its total, split bottom to top into the setup parts (each capped by the room the response leaves), the earlier turns (which hold this prompt and any unmeasured setup), and the response. Bars keep their request's number, so the numbers skip requests without one;
- a ``SessionTimeline/Turn`` for each completed request in the conversation list. One without counts is still a turn, as every request is on iOS 26; only the overflow request without counts ran out of context, and the timeline draws it as the **failed slot** when it has no bar. A turn's prompt is what the request added, its prompt and the framework's per-turn overhead; for the setup row, its input less the setup parts known so far. While the setup is unmeasured, the setup row's prompt may still hold setup;
- **long prompts**: a prompt is long at twice the median of the comparable prompts, and at least 50 tokens. The median is the upper middle and needs three prompts. A prompt holding unmeasured setup isn't comparable, nor is one that isn't positive;
- **projections**: from the last bar, the next requests at the average turn growth, rounded, up to 8 of them or until one would overflow. A projected total is capped at the context size, and the first projection to reach the warning or critical threshold, from below it, is marked.

### Comparing two runs

``SessionComparison`` compares run A, the baseline, with run B, the change. They are compared after the same number of measured requests, the shorter run's count, so a longer run doesn't look worse for being longer.

- There is a ``SessionComparison/Row`` for each measured request of either run: each run's input, and B's minus A's. Only the first rows, up to the shorter run's count, are compared.
- Each ``SessionComparison/Side`` describes one run at the compared request: its context (the compared request's total, or the session's newest measurement when no request is compared), fill, level and turns left. With no request compared, a side describes the whole run. A side says whether the run overflowed only when every measured request of that run is compared.
- Each ``SessionComparison/PartChange`` is a setup part either run has: each run's tokens, none when the run has no value for it and its setup isn't measured, and the delta, counting a part not measured as 0.
- A ``SessionComparison/SteadyChange`` is a run of equal deltas that ends at the last compared request, at least two long, with a last delta that's known and not 0.

The ``SessionComparison/Banner`` says the outcome as data, so a view can word it in any language. There's no banner until both runs have a measured request to compare. Its statement is one of:

- the steady change, after which B ends at a different total from A, when the totals moved the same way as the steady change (longer responses can outweigh it);
- both runs using the same context after the compared requests;
- the runs using different contexts after the compared requests.

Its clause, if any, says that B doesn't run out where A did, or runs out where A didn't. Otherwise, when both levels are known and differ, it names the threshold between them, critical when the higher level is critical or exceeded, else warning, and says whether B stays below it or crosses it. The banner also names the setup part that changed most, the first in order on a tie.
