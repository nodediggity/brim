# Hooking and measuring

What the probe decides before it hooks anything, how it measures each session, and the bookkeeping that turns what it sees into a session's numbers.

## Overview

The probe's library hooks the initialisers of `LanguageModelSession`, as <doc:ProbeInAnApp> explains. The probe observes each session it's given, and measures each session after each request. What only the system knows comes through two ports:

| Port | Gives | From |
|---|---|---|
| ``ProbeSession`` | A session's usage so far. | iOS 27 |
| ``ProbeModel`` | The model's context size, and token counts. | iOS 26.4 |

The probe decides what to measure from what the ports give, so every rule is tested on the Mac.

### The symbol table

A ``ProbeSymbolTable`` lists the initialisers that the probe may rebind on each simulator runtime. Each initialiser has its mangled name, whether it can throw, and whether it's hooked at all. The table is JSON, with a schema number that's read before anything else. A table in another layout is therefore refused rather than misread.

``ProbeSymbolTable/select(runtime:)`` takes the entry for exactly the runtime's version. Without one, it takes the newest older entry, and without that, the oldest entry. Versions are compared by their numbers, so `27` is the same as `27.0`. A build after the numbers, as in `27.1 (24A94232)`, is ignored. A near match is safe as long as each symbol is looked up before anything is patched, and a symbol that's missing is skipped.

### The guards

``ProbeGuard`` decides whether to hook the process at all, before anything is patched. A refusal carries its reason, so the probe can leave the app untouched and report itself disabled.

1. `BRIM_PROBE_DISABLED=1` turns the probe off.
2. A runtime whose version has no numbers is refused. So is a runtime before iOS 26, which has no Foundation Models.
3. A major version newer than every entry in the table is refused unless `BRIM_PROBE_ALLOW_UNTESTED=1`. A new major version can change what the hooks rely on.

### A request's usage

A session reports its usage only as a running total, which grows when a request completes. The total isn't final at the request's end itself, so the probe reads it 20 ms after the request ends. The probe reads it on a serial queue of its own, so the reads reach the probe's queue in the order the requests ended. With the total, the probe takes how many of the session's requests have ended, so a read that came too late shows. Nothing that can wait sits between the end and the read, so a busy probe queue doesn't delay the read. The read then goes back to the probe's queue. ``UsageLedger`` gives each request the difference from the snapshot before, cached tokens included. `request.completed` carries the difference, marked exact.

- Nothing added means that the request failed, because an overflow or a tool's error leaves the usage as it was.
- A snapshot read after the next request has already ended holds both requests' usage. The ledger leaves the earlier request without numbers. It gives the combined usage to the next request whose snapshot is read in time, marked estimated. The session's total stays right, and later requests are exact again. The probe logs the late read as an error.

A request whose usage is unchanged failed. Unless the request ran out of context, its `request.completed` says `failed`. The request captures no text, because it added nothing to the transcript, and the next prompt in the transcript is the next request's.

### A tool loop

A request whose model calls a tool runs the model again with the tool's output, maybe several times. The session's usage adds up every run, but the session holds only what the last run left. The probe reads the transcript before it completes a request with usage. Where the request's entries hold a tool call, ``TranscriptRequest`` gives two things:

- what the session held once the request ended, which is every entry before the next prompt
- the request's final responses, which are those after its last tool output

The probe sends `request.completed` at once with the system's sum, marked estimated, so the request keeps a number if no count comes. ``ToolLoopMeter`` then counts, on the counting chain, what the session held, and the same without the final responses. Counting both keeps whatever a count adds of its own in the input. A second `request.completed` for the request then carries the first count as the total and the difference as the output, marked counted. It has the request's end as its time, and the same duration. Brim prefers the second event, because counted is more exact than estimated.

A count is skipped if the session is responding again by the time the count would start, because the session's model is busy. A failed count is logged as an error. Either way, the sum stays. The ledger still takes the whole sum, so the next request's usage is its own.

A tool that throws makes the framework roll the transcript back to before the request's prompt, though the usage still grows. A request whose entries hold no response therefore isn't taken as found, because the next request's prompt may already be there. The request's place stays where it was. The request is neither checked for a tool loop nor given text.

### A context overflow

The probe sees the overflow error when it's thrown, on whatever thread throws it, with no session attached. ``OverflowTracker`` keeps the newest overflow while a request is in flight. The tracker gives it to the next request that ends without usage, because the error comes before the request ends and leaves the usage unchanged. A request with usage succeeded, and it leaves the overflow for another request. An overflow from before the request started, or one more than 5 seconds old, is dropped. An overflow thrown after the request ended is kept for a later request. The probe sends `context.exceeded` before the request's `request.completed`, at the request's end. The event carries the error's context size, or the model's when the error has none.

### The context size

``ProbeModel/contextSize`` can block while the model loads, and it's 0 until the model has loaded. The probe looks the size up on a queue of its own when a request starts or ends and the size isn't known yet. It makes one lookup at a time. After a 0, the size isn't looked up again for 2 seconds. That wait doubles to at most a minute, and the next lookup then waits for the next request's start or end. Once the size is known, it's on each later `request.completed`. `session.started` carries the size only when it was already known.

### A session's setup

Where the model can count, ``SetupMeter`` measures what a session sends before its prompt. After each request, the meter reads the session's transcript on the transcript's queue, and counts these:

- The instructions, once, without their tools.
- The tools, as the instructions with them less the instructions without them, with how many tools there are.
- The output format of the first structured prompt, as the prompt with its format less the prompt without it.

The meter sends `setup.measured` with what it counted. A session whose first look finds neither instructions nor a structured prompt gets one empty event, so Brim stops waiting for its setup. When the instructions' count fails, the meter sends nothing for that look and logs the error, because an empty event would read as no instructions. The instructions aren't looked for again, but a structured prompt found with them is. `BRIM_PROBE_MEASURE_SETUP=0` turns the setup meter off.

### One count at a time

Counting tokens runs the model, and it takes seconds on the Mac's model. The meters count on one ``CountingChain``, in detached tasks of utility priority. Each task starts after the one before has finished. The meters therefore never compete with each other, or with the app's requests, for the model. Each meter reports back on the probe's queue.

### Measuring transcripts

From iOS 26.4 up to iOS 27, the model can count, but a session gives no usage. On those runtimes, ``TranscriptMeter`` measures each session's transcript after each request instead. It sends `transcript.measured` with the transcript's tokens and entries. A session that's responding again when its measurement starts is skipped, because its transcript is changing. A failed count is logged as an error, and that transcript can be tried again.

``MeasurementQueue`` runs one measurement at a time, in order. A waiting session keeps only its newest snapshot, because an older one would be stale by the time it ran. A transcript that's already measured, or running, isn't measured again, because a failed request leaves the transcript as it was. Transcripts are told apart by how many entries they have and by the last entry's ID. A measurement that failed can be tried again.

A session that ends still has its running or waiting snapshot measured. The last request of a session that the app dropped at once therefore still gets its number. The session is then forgotten.

### A session ending

``DeallocationObserver`` tells the probe when a session is deallocated, without polling. The session holds a sentinel as an associated object, and the sentinel acts as it goes. The action runs during the deallocation, on the thread that let the session go. The action therefore only hands off to the probe's queue, and never touches the session.

### The probe's own cost

The probe times its work on the app's threads: registering a session, each request boundary, and the hand-off at a session's deallocation. A ``ProbeStopwatch`` runs each piece of work and gives its wall time and the thread's CPU time. ``SignpostStopwatch`` reads the system's clocks inside an `app thread` signpost interval, in `bar.brim.probe`'s Points of Interest, so Instruments shows each piece of work. The times go to the probe's queue afterwards, with whether the work ran on the main thread. They go into ``OverheadStatistics`` for each section, which keep the most recent 1,000 times and give nearest-rank percentiles. At each session's end, the probe logs one line for each section since the process started. Wall time far above CPU time means that the thread was waiting, not working.

The probe's queue can hold up what waits behind it. When a request's end keeps the queue for more than 250 ms at a stretch, the probe logs how long each step took. The steps are reading the usage (or the text, with capture on), sending the events, and handing the request to each meter. With capture on, the usage and the rest are two stretches, because the transcript is read in between.

### The golden test

A golden test checks the probe's events against real runs of BrimDemo's scenarios. `scripts/probe-golden.sh` runs a scenario with the probe on a private socket, without Brim. The script compares the run's events with the scenario's golden file in `BrimProbeCoreTests/Golden/Files`, or records them.

Two runs of a scenario differ in their timing and in what the model writes, so both runs are normalised first:

- The time, the pid and the durations become 0.
- The udid and both context sizes go.
- Sessions are renamed `s1`, `s2`… in the order they start, and their requests `s1-r1`….
- The events are put in an order that doesn't depend on timing. The statuses come first. Then each session has its start, its setup, each request's start, overflow, completion and transcript, and then its end.

A golden file is its own normalised form. A `transcript.measured` is placed after the last completion that arrived before it, which depends on timing. Golden files of the runtimes that measure transcripts, iOS 26.4 to 26.x, may therefore differ in that event's place from run to run.

The comparison then needs the same events in the same order:

| What | Must |
|---|---|
| A session's first input, its setup and first prompt | Match exactly, unless it's counted, because a tool loop's input holds what the model wrote for its tool calls. |
| Other counts | Be within 16 tokens or a quarter, whichever is larger, because later inputs carry earlier outputs, and those vary between runs. |
| Exactness | Match. |
| Each total | Add up. |
| `setup.measured` | Match exactly. |
| Captured prompts and truncation | Match. |
| A captured response | Be there or not as in the golden file, whatever it says. |

`BRIM_PROBE_TEST_STALL_MS`, which only a Debug build reads, holds the probe's queue for that long at each request's end. A run with it must still match, because usage is read apart from that queue.
