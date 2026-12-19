# Sessions

How events become sessions, and how full a session's context is.

## Overview

``SessionAggregator`` folds events into ``Session`` values, one at a time in arrival order. The aggregator is pure. The caller runs the ``StoragePolicy`` first, and gives the aggregator the time when it asks which sessions to show. ``ContextBudget`` then says how full each session's context is. ``ThresholdAlerts`` says which notifications would be due.

All times are milliseconds since the Unix epoch.

### What a session is

A ``Session`` is one language model session of one app process. Session IDs are unique only within the process that created them, so a session's ``Session/Key`` is the ID with its process. The key's text is `<udid>/<pid>/<session>`, with `host` in place of the UDID on the Mac. The text breaks ties when sorting, and it keys the names that the user gives sessions.

An overflow that names no session can fall to the process's implicit session (see below). An event of another type that names no session touches no session. A session created by any event other than `session.started` is implicit until a `session.started` arrives.

A session keeps these:

**Its setup.** The session keeps what `session.started` and `setup.measured` reported: the model, the context size, the tool count and the setup parts. The setup parts are the instructions, the tool definitions, and the output format that a structured response's schema adds. Once a setup measurement has arrived, a part without a value is zero rather than unknown.

**Its times.** The session keeps when it started, and its last activity, which never moves back.

**Its requests.** Requests are always in start order. An update that lowers a request's start moves the request. Requests with equal starts keep their arrival order. A completion that arrives alone is taken to have started its duration earlier. A negative duration counts as none.

A source that completes a request again reports the request as it now stands. The log does this for each inference of a tool loop. A strictly later completion from the source whose usage is held replaces that usage, whatever its exactness. The duration then runs from the request's start to that completion, and the first time to first token is kept.

**Its context measurement.** The session keeps the newest ``Session/ContextMeasurement``, whatever its exactness. The measurement is based on a completed request's usage, a count of the transcript, or the count that the framework gave when the context overflowed. A completion with a total offers its request as merged, stamped with the request's latest completion, so the result doesn't depend on which source arrived first. The measurement names its request, and that request's ID may since have become an alias of it. On equal times, the later arrival wins.

**Its overflow.** The session keeps its ``Session/Overflow``, which is never cleared, so a session that overflowed stays overflowed. A later overflow replaces the record, but keeps the earlier token count and context size where the later one has none. An overflow names no request, because the event carries no request ID.

### Activity

| State | Holds |
|---|---|
| Active | Until the session ends, or has had no activity for the idle timeout of 10 minutes. |
| Live | While the session's last activity is within the timeout, exclusive. A request that never completed therefore stops showing as in flight once its session is that old. |
| Responding | While a request waits for its response and the session is live. |

Brim shows the active sessions. For 8 seconds after the last one ended, Brim shows that one, so a run of sessions carries on from one to the next instead of flashing idle between them.

A session that only the log has reported, in a process that the probe reports, waits a second before it's shown. The log's report of a request can arrive just before the probe's, and the probe's report folds the log's session into its own. Shown at once, the log's session would be counted and listed for a moment.

Recent activity orders sessions by their last activity. On a tie, the session whose latest activity arrived last is more recent. An event that arrived late doesn't count as more recent.

### Overflows without a session

A `context.exceeded` that names no session goes to its process's most recently active session. When the process has none, the overflow goes to the process's implicit session.

### Relaunches

A simulator runs one instance of an app. When a new process of an app appears on a simulator, the old process was therefore relaunched or killed. The old process's sessions end, unless they were active after the new process's event. This rule applies on simulators only. On the Mac, helpers, test hosts and second instances can share an app's bundle ID while it runs.

### Two sources, one session

Two sources can report one real session under different IDs, as the log and a probe would. Two reports of a request are the same request when all of these hold:

- no source reported both
- they started or completed within 300 milliseconds of each other
- their totals don't disagree

The request just reported may match exactly one request of exactly one other session of the process, one that no source of this session reported. The two sessions are then folded into one.

Within a folded session, a source's report can come too late to be close. A report that matches no request closely is therefore also matched to the one request it overlaps in time, because a session runs one request at a time. The same rules on sources and totals apply. A fold takes the close matches first.

The session kept is the one the probe reported. Failing that, it's the one that a `session.started` announced, then the one that started first, then the one whose key sorts first. The kept session keeps what it holds, and fills what it lacks from the other.

When two reports of a request merge, the earlier start and the latest completion are kept, and what's missing is filled. The other report's usage replaces the kept one's when it's strictly more exact. On equal exactness, a usage with a total is kept over one without, and then the log's usage is kept. In a tool loop, the framework's usage, which the probe reports, adds up every inference's input. The log's last inference is what the session holds.

The probe completes such a request twice. It completes it first at once, with the framework's sum marked estimated. Once it has counted the transcript, it completes it again with what the session held, marked counted, at the same end and with the same duration. The second completion is more exact, so it replaces the sum without moving the request's end. The log's exact usage, where there is one, stays.

A folded session's request measurement is offered again through the request it merged into. Two completed reports of a tool loop that first meet after both completed don't match, because their totals disagree. A matched request is stored under the ID reported under the kept session's own key, so stored IDs don't depend on arrival order. The other ID becomes an alias. The aggregator remembers which keys it folded into which, so later events under either key reach the same session.

### Grouping and numbering

``SessionAggregator/groupedBySimulator`` groups sessions by simulator (``SimulatorGroup``), then by app process (``AppGroup``). Every level is newest first by when it first appeared, and a group appears with its earliest session's start. Ties are broken by identifier, so later activity never moves a session or a group.

Each process's sessions are numbered from 1 by when they started, then by key.

### The context budget

The fill is the context's tokens over its size. The fill goes past 1 when the context overflows. It's unknown when either value is unknown, or when the size isn't positive. ``ContextBudget`` maps the fill to a ``ContextBudget/Level``:

| Level | From |
|---|---|
| `warning` | 60%, unless the settings move it. |
| `critical` | 85%, unless the settings move it. |
| `exceeded` | Past 100%, or once the session has overflowed, whatever the numbers. |

``ThresholdAlerts`` decides when a session is worth a notification. A session is worth one when it reaches `critical`, and when it overflows. Each alert comes at most once per session, and only as the level rises. A session that overflows straight past critical alerts once. History restored at launch is acknowledged without alerting. What a folded copy had reached moves to the session it was folded into. A session that goes away and comes back alerts again.
