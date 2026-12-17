# Hooking and measuring

What the probe decides before it hooks anything, how it measures each session, and the bookkeeping that turns what it sees into a session's numbers.

## Overview

The probe's library hooks the initialisers of `LanguageModelSession` and observes each session it's given, as <doc:ProbeInAnApp> explains, and measures each one after each request. What only the system knows comes through two ports: ``ProbeSession`` gives a session's usage so far, from iOS 27, and ``ProbeModel`` gives the model's context size and counts tokens, from iOS 26.4. The probe decides what to measure from what they give, so every rule is tested on the Mac.

### The symbol table

A ``ProbeSymbolTable`` lists, per simulator runtime, the initialisers the probe may rebind: each one's mangled name, whether it can throw, and whether it's hooked at all. It's JSON, with a schema number read before anything else, so a table in another layout is refused rather than misread.

``ProbeSymbolTable/select(runtime:)`` takes the entry for exactly the runtime's version, else the newest older one, else the oldest. Versions are compared by their numbers, `27` the same as `27.0`, and a build after them, as in `27.1 (24A94232)`, is ignored. A near match is safe as long as each symbol is looked up before anything is patched, and one that's missing is skipped.

### The guards

``ProbeGuard`` decides whether to hook the process at all, before anything is patched. A refusal carries its reason, for the probe to leave the app untouched and report itself disabled.

1. `BRIM_PROBE_DISABLED=1` turns the probe off.
2. A runtime whose version has no numbers, or one before iOS 26, which has no Foundation Models, is refused.
3. A major version newer than every entry in the table is refused unless `BRIM_PROBE_ALLOW_UNTESTED=1`: a new major can change what the hooks rely on.

### A request's usage

A session reports its usage only as a running total, which grows when a request completes. The probe reads it 20 ms after the request ends, on a serial queue of its own, as the total isn't final at the end itself, so the reads reach the probe's queue in the order the requests ended, and then takes how many of the session's requests have ended, so a read that came too late shows. Nothing that can wait sits between the end and the read, so a busy probe queue doesn't delay it; the read then goes back to the probe's queue. ``UsageLedger`` gives each request the difference from the snapshot before, cached tokens included, and `request.completed` carries it, marked exact.

- Nothing added means the request failed, as an overflow or a tool's error leaves usage as it was.
- A snapshot read after the next request has already ended holds both requests' usage. The ledger leaves the earlier request without numbers, and gives the combined usage to the next request whose snapshot is read in time, marked estimated. The session's total stays right, and later requests are exact again. The probe logs the late read as an error.

A request whose usage is unchanged failed, and unless it ran out of context its `request.completed` says `failed`. It captures no text: it added nothing to the transcript, and the next prompt there is the next request's.

### A tool loop

A request whose model calls a tool runs the model again with the tool's output, maybe several times, and the session's usage adds up every run, while the session holds only what the last run left. The probe reads the transcript before completing a request with usage, and where the request's entries hold a tool call, ``TranscriptRequest`` gives what the session held once it ended (every entry before the next prompt) and its final responses (those after its last tool output). The probe sends `request.completed` at once with the system's sum marked estimated, so the request keeps a number if no count comes, and ``ToolLoopMeter`` counts on the counting chain what the session held, and the same without the final responses, which keeps whatever a count adds of its own in the input. A second `request.completed` for the request then carries the first as the total and the difference as the output, marked counted, at the request's end and with the same duration; Brim prefers it, as counted is more exact than estimated. A count is skipped if the session is responding again by the time it would start, as its model is busy, and a failed count is logged as an error; either way the sum stays. The ledger still takes the whole sum, so the next request's usage is its own.

A tool that throws makes the framework roll the transcript back to before the request's prompt, though the usage still grows. So a request whose entries hold no response isn't taken as found: the next request's prompt may already be there. Its place stays where it was, and it's neither checked for a tool loop nor given text.

### A context overflow

The overflow error is seen when it's thrown, on whatever thread throws it, with no session attached. ``OverflowTracker`` keeps the newest one, while a request is in flight, and gives it to the next request that ends without usage, since the error comes before the request ends and leaves usage unchanged. A request with usage succeeded and leaves it for another. One from before the request started, or more than 5 seconds old, is dropped, and one thrown after the request ended is kept for a later one. The probe sends `context.exceeded` before the request's `request.completed`, at the request's end, with the error's context size, or the model's when the error has none.

### The context size

``ProbeModel/contextSize`` can block while the model loads, and is 0 until it has. The probe looks it up on a queue of its own when a request starts or ends and it doesn't know it yet, one lookup at a time; after a 0 it isn't looked up again for 2 seconds, doubling to at most a minute, and then only at the next request's start or end. Once known, it's on each later `request.completed`; `session.started` carries it only when it was already known.

### A session's setup

Where the model can count, ``SetupMeter`` measures what a session sends before its prompt. After each request it reads the session's transcript, on the transcript's queue, and counts:

- the instructions, once, without their tools, and the tools as the instructions with them less without, with how many there are;
- the output format of the first structured prompt, as the prompt with its format less without.

It sends `setup.measured` with what it counted. A session whose first look finds neither instructions nor a structured prompt gets one empty event, so Brim stops waiting for its setup. When the instructions' count fails, it sends nothing for that look and logs the error, as an empty event would read as no instructions; the instructions aren't looked for again, but a structured prompt found with them is. `BRIM_PROBE_MEASURE_SETUP=0` turns it off.

### One count at a time

Counting tokens runs the model, and takes seconds on the Mac's. The meters count on one ``CountingChain``, in detached tasks of utility priority, each after the one before has finished, so they never compete with each other or with the app's requests for the model. Each reports back on the probe's queue.

### Measuring transcripts

From iOS 26.4 up to 27 the model can count, but a session gives no usage. There, ``TranscriptMeter`` measures each session's transcript after each request instead, and sends `transcript.measured` with its tokens and entries. A session that's responding again when its measurement starts is skipped, as its transcript is changing. A failed count is logged as an error, and that transcript can be tried again.

``MeasurementQueue`` runs one measurement at a time, in order. A waiting session keeps only its newest snapshot, as an older one would be stale by the time it ran. A transcript already measured, or running, isn't measured again, since a failed request leaves it as it was; transcripts are told apart by how many entries they have and the last one's id. A measurement that failed can be tried again.

A session that ends still has its running or waiting snapshot measured, so the last request of a session the app dropped at once still gets its number, and is then forgotten.

### A session ending

``DeallocationObserver`` tells the probe when a session is deallocated, without polling: the session holds a sentinel as an associated object, which acts as it goes. The action runs during the deallocation, on the thread that let the session go, so it only hands off to the probe's queue and never touches the session.

### The probe's own cost

The probe times its work on the app's threads: registering a session, each request boundary and the hand-off at a session's deallocation. A ``ProbeStopwatch`` runs each and gives its wall time and the thread's CPU time; ``SignpostStopwatch`` reads the system's clocks inside an `app thread` signpost interval, in `sh.brim.probe`'s Points of Interest, so Instruments shows each one. The times go to the probe's queue afterwards, with whether the work ran on the main thread, into ``OverheadStatistics`` per section, which keep the most recent 1,000 and give nearest-rank percentiles. At each session's end the probe logs one line per section since the process started. Wall time far above CPU time means the thread was waiting, not working.

The probe's queue can hold up what waits behind it, so when a request's end keeps it more than 250 ms at a stretch, the probe logs how long each step took: the usage, or with capture on the text, sending the events, and handing the request to each meter. With capture on, the usage and the rest are two stretches, as the transcript is read in between.

### The golden test

A golden test checks the probe's events against real runs of BrimDemo's scenarios. `scripts/probe-golden.sh` runs one with the probe on a private socket, without Brim, and compares its events with the scenario's golden file in `BrimProbeCoreTests/Golden/Files`, or records it.

Two runs of a scenario differ in their timing and in what the model writes, so both are normalised first. The time, the pid and the durations become 0, the udid and both context sizes go, sessions are renamed `s1`, `s2`… in the order they start and their requests `s1-r1`…, and the events are put in an order that doesn't depend on timing: the statuses, then per session its start, its setup, each request's start, overflow, completion and transcript, then its end. A golden file is its own normalised form. A `transcript.measured` is placed after the last completion that arrived before it, which depends on timing, so golden files of runtimes that measure transcripts, iOS 26.4 to 26.x, may differ in its place from run to run.

The comparison then needs the same events in the same order. A session's first input, its setup and first prompt, must match exactly, unless it's counted, as a tool loop's holds what the model wrote for its tool calls; other counts within 16 tokens or a quarter, whichever is larger, as later inputs carry earlier outputs, which vary between runs. Exactness must match, each total must add up, and `setup.measured` must match exactly. With text captured, prompts and truncation must match, and a response must be there or not as in the golden file, whatever it says.

`BRIM_PROBE_TEST_STALL_MS`, read only by a Debug build, holds the probe's queue that long at each request's end. A run with it must still match, since usage is read apart from that queue.
