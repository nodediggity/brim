# Sessions

How events become sessions, and how full a session's context is.

## Overview

``SessionAggregator`` folds events, one at a time in arrival order, into ``Session`` values. It is pure: the caller runs the ``StoragePolicy`` first, and gives it the time when it asks which sessions to show. ``ContextBudget`` then says how full each session's context is, and ``ThresholdAlerts`` which notifications would be due.

All times are milliseconds since the Unix epoch.

### What a session is

A ``Session`` is one language model session of one app process. Session ids are unique only within the process that created them, so a session's ``Session/Key`` is the id with its process. The key's text, `<udid>/<pid>/<session>` (`host` in place of the udid on the Mac), breaks ties when sorting and keys the names the user gives sessions.

An overflow that names no session can fall to the process's implicit session (see below); an event of another type that names no session touches none. A session created by any event other than `session.started` is implicit until a `session.started` arrives.

A session keeps:

- what `session.started` and `setup.measured` reported: the model, the context size, the tool count and the setup parts (instructions, tool definitions, and the output format a structured response's schema adds). Once a setup measurement has arrived, a part without a value is zero rather than unknown;
- when it started, and its last activity, which never moves back;
- its requests, always in start order. An update that lowers a request's start moves it, and requests with equal starts keep their arrival order. A completion that arrives alone is taken to have started its duration earlier; a negative duration counts as none. A source that completes a request again, as the log does for each inference of a tool loop, reports the request as it now stands: a strictly later completion from the source whose usage is held replaces that usage, whatever its exactness, and the duration then runs from the request's start to it, keeping the first time to first token;
- the newest ``Session/ContextMeasurement``, whatever its exactness. It is based on a completed request's usage, a count of the transcript, or the count the framework gave when the context overflowed. A completion with a total offers its request as merged, stamped with the request's latest completion, so the result doesn't depend on which source arrived first. The measurement names its request; the id may since have become an alias of it. On equal times the later arrival wins;
- its ``Session/Overflow``, which is never cleared: a session that overflowed stays overflowed. A later overflow replaces the record but keeps the earlier token count and context size where it has none. An overflow names no request, since the event carries no request id.

### Activity

- A session is **active** until it ends or has had no activity for the idle timeout, 10 minutes.
- It is **live** while its last activity is within the timeout, exclusive. So a request that never completed stops showing as in flight once its session is that old.
- It is **responding** while a request waits for its response and the session is live.
- Brim shows the active sessions, or, for 8 seconds after the last one ended, that one, so a run of sessions carries on from one to the next instead of flashing idle between them. A session only the log has reported, in a process the probe reports, waits a second before it's shown: the log's report of a request can arrive just before the probe's, and the probe's folds the log's session into its own, so shown at once it would be counted and listed for a moment.

Recent activity orders sessions by their last activity, and on a tie by which one's latest activity arrived last. An event that arrived late doesn't count as more recent.

### Overflows without a session

A `context.exceeded` that names no session goes to its process's most recently active session, or to the process's implicit session when it has none.

### Relaunches

A simulator runs one instance of an app, so when a new process of an app appears on a simulator, the old one was relaunched or killed: its sessions end, unless they were active after the new process's event. This applies on simulators only. On the Mac, helpers, test hosts and second instances can share an app's bundle id while it runs.

### Two sources, one session

Two sources can report one real session under different ids, as the log and a probe would. Two reports of a request are the same request when no source reported both, they started or completed within 300 milliseconds of each other, and their totals don't disagree. When the request just reported matches exactly one request of exactly one other session of the process, one that no source of this session reported, the two sessions are folded into one.

The session kept is the one the probe reported, else the one a `session.started` announced, else the one that started first, else the one whose key sorts first. It keeps what it holds and fills what it lacks from the other. When two reports of a request merge, the earlier start and the latest completion are kept, what's missing is filled, and the other report's usage replaces the kept one's when it is strictly more exact. On equal exactness a usage with a total is kept over one without, then the log's: in a tool loop the framework's usage, which the probe reports, adds up every inference's input, while the log's last inference is what the session holds. The probe completes such a request twice: at once with the framework's sum marked estimated, then, once it has counted the transcript, with what the session held, marked counted, at the same end and with the same duration, so the second replaces the sum, being more exact, without moving the request's end, and the log's exact usage, where there is one, stays. A folded session's request measurement is offered again through the request it merged into. Two completed reports of a tool loop that first meet after both completed don't match, since their totals disagree. A matched request is stored under the id reported under the kept session's own key, so stored ids don't depend on arrival order; the other id becomes an alias. The aggregator remembers which keys it folded into which, so later events under either key reach the same session.

### Grouping and numbering

``SessionAggregator/groupedBySimulator`` groups sessions by simulator (``SimulatorGroup``), then by app process (``AppGroup``). Every level is newest first by when it first appeared (a group by its earliest session's start), with ties broken by identifier, so later activity never moves a session or a group.

Each process's sessions are numbered from 1 by when they started, then by key.

### The context budget

The fill is the context's tokens over its size; it goes past 1 when the context overflows, and is unknown when either is unknown or the size isn't positive. ``ContextBudget`` maps the fill to a ``ContextBudget/Level``: `warning` from 60% and `critical` from 85% unless the settings move them, and `exceeded` past 100% or once the session has overflowed, whatever the numbers.

``ThresholdAlerts`` decides when a session is worth a notification: when it reaches `critical`, and when it overflows, each at most once per session and only as the level rises. A session that overflows straight past critical alerts once. History restored at launch is acknowledged without alerting, what a folded copy had reached moves to the session it was folded into, and a session that goes away and comes back alerts again.
