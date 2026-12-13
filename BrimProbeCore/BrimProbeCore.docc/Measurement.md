# Hooking and measuring

What the probe decides before it hooks anything, and the bookkeeping that turns what it sees into a session's numbers.

## Overview

The probe's library hooks the initialisers of `LanguageModelSession` and observes each session it's given, as <doc:ProbeInAnApp> explains; it's to measure each one after each request. These types hold the rules it applies to the real sessions.

### The symbol table

A ``ProbeSymbolTable`` lists, per simulator runtime, the initialisers the probe may rebind: each one's mangled name, whether it can throw, and whether it's hooked at all. It's JSON, with a schema number read before anything else, so a table in another layout is refused rather than misread.

``ProbeSymbolTable/select(runtime:)`` takes the entry for exactly the runtime's version, else the newest older one, else the oldest. Versions are compared by their numbers, `27` the same as `27.0`, and a build after them, as in `27.1 (24A94232)`, is ignored. A near match is safe as long as each symbol is looked up before anything is patched, and one that's missing is skipped.

### The guards

``ProbeGuard`` decides whether to hook the process at all, before anything is patched. A refusal carries its reason, for the probe to leave the app untouched and report itself disabled.

1. `BRIM_PROBE_DISABLED=1` turns the probe off.
2. A runtime whose version has no numbers, or one before iOS 26, which has no Foundation Models, is refused.
3. A major version newer than every entry in the table is refused unless `BRIM_PROBE_ALLOW_UNTESTED=1`: a new major can change what the hooks rely on.

### A request's usage

A session reports its usage only as a running total, which grows when a request completes. ``UsageLedger`` gives each request the difference from the snapshot before, cached tokens included.

- Nothing added means the request failed, as an overflow or a tool's error leaves usage as it was.
- A snapshot read after the next request has already ended holds both requests' usage. The ledger leaves the earlier request without numbers, and gives the combined usage to the next request whose snapshot is read in time, marked estimated. The session's total stays right, and later requests are exact again.

### A context overflow

The overflow error is seen when it's thrown, on whatever thread throws it, with no session attached. ``OverflowTracker`` keeps the newest one, while a request is in flight, and gives it to the next request that ends without usage, since the error comes before the request ends and leaves usage unchanged. A request with usage succeeded and leaves it for another. One from before the request started, or more than 5 seconds old, is dropped, and one thrown after the request ended is kept for a later one.

### Measuring transcripts

Measuring a transcript's tokens takes seconds on the Mac's model, so ``MeasurementQueue`` runs one measurement at a time, in order. A waiting session keeps only its newest snapshot, as an older one would be stale by the time it ran. A transcript already measured, or running, isn't measured again, since a failed request leaves it as it was. A measurement that failed can be tried again.

A session that ends still has its running or waiting snapshot measured, so the last request of a session the app dropped at once still gets its number, and is then forgotten.

### A session ending

``DeallocationObserver`` tells the probe when a session is deallocated, without polling: the session holds a sentinel as an associated object, which acts as it goes. The action runs during the deallocation, on the thread that let the session go, so it only hands off to the probe's queue and never touches the session.

### The probe's own cost

``OverheadStatistics`` keep the probe's most recent timings of its own work, 1,000 by default, and give nearest-rank percentiles, so the probe can say what it costs the app.
