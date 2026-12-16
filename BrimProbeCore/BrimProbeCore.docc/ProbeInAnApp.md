# The probe in an app

How the probe's library starts in an app, finds its sessions, and follows their requests without holding up the app.

## Overview

The probe is `libBrimProbe.dylib`, a dynamic library for the iOS Simulator, arm64 only and iOS 26 at the oldest, which Brim carries at `Contents/Resources/Probe` with its own signature. An app launched with it in `DYLD_INSERT_LIBRARIES` loads it before its own code runs. It absorbs `BrimProbeCore` and `BrimProbeHooks`, both static, so the app loads one self-contained file that links only system libraries.

The work is split three ways:

- `BrimProbeHooks`, in C and assembly: rebinding the app's imports, the trampolines and the Swift error hook.
- `BrimProbeCore`: start-up, the status, the probe's orchestration and its measurements, written against small ports (``ProbeHooks``, ``ProbeSession``, ``ProbeModel``, ``ProbeLog``, ``ProbeStopwatch``, the clock, the queues and the connection), so all of it is tested on the Mac.
- The library itself: `LanguageModelSession`'s conformance to ``ProbeSession``, `SystemProbeModel`, which adapts `SystemLanguageModel.default` to ``ProbeModel``, the constructor and the composition, left to a live run.

### Start-up

A C constructor, which dyld runs before the app's code, calls ``ProbeStartup/start(environment:systemVersion:symbolTable:bundlePath:hooks:log:)`` on the main thread. It takes the runtime from `SIMULATOR_RUNTIME_VERSION`, else the system's version, decodes the symbol table embedded in the library at build time, and asks ``ProbeGuard``. On a refusal nothing is patched, and the probe reports itself `disabled` with the reason.

Otherwise it rebinds the selected entry's hooked initialisers, at most one per trampoline, and installs the error hook unless `BRIM_PROBE_THROW_HOOK=0`. The status it returns is `hooked`, naming the initialisers it patched and the table entry, as `table 27.0` or `table 27.0 used for 27.1`; or `degraded`, with what went wrong: a symbol not found, one refused a trampoline, nothing patched, a table without runtimes or unreadable, or the error hook not in. A degraded probe still follows the sessions it can.

A ``Probe`` is then made for the life of the app. It connects to Brim through a ``ProbeClient``, sends `loaded` and then the status, which the client also opens each later connection with.

### Rebinding

The app calls `LanguageModelSession`'s initialisers through pointers in its own images. For each hooked symbol the probe looks it up with `dlsym`, routes a trampoline to it, and has dyld call it back for each image already loaded and each one loaded later. Only images under the app's bundle are patched, never a system image or the probe's own. Each pointer that holds the symbol is re-checked just before it's rewritten to the trampoline, and `__DATA_CONST` is made read-only again after.

### The trampolines

Eight trampolines, in arm64 assembly, one per slot. Each calls its slot's original with every argument register, the indirect result and Swift's self and error registers as they came, then hands the new session and the slot to a callback, and returns the original's result: in x0, or written through the indirect result. The callback may change x1 to x7, so a function returning more than x0 in registers is never routed through one. A throwing initialiser that threw reports nothing and keeps its error. The callback is a function pointer set before anything is routed, which the tests set to their own.

### The error hook

A context overflow is seen only as an error thrown, before the request ends. The probe installs itself as the Swift runtime's `_swift_willThrow` handler, once, chained to the handler before it, which is called first. It runs on every throw in the app, so it compares the error's type and does nothing more unless it's Foundation Models' overflow: then ``OverflowRecogniser`` takes its counts, and the probe's queue is handed the overflow. Without a usable `_swift_willThrow`, the hook stays out and the status says overflows aren't reported.

### Sessions

The trampoline's callback runs inside the initialiser, on the thread that made the session. ``Probe/register(_:slot:)`` holds the session weakly, so only the app's references decide its life, and hands the rest to the probe's queue: the next id, `<pid>-<n>`, and `session.started`. Before returning to the app it attaches a ``DeallocationObserver`` sentinel and starts observing the session, so its first request can't be missed.

### Requests

Each change of `isResponding` is a boundary. The probe doesn't read the new value; it counts the changes, as the value alternates: an odd change starts request `(n + 1) / 2`, an even one ends request `n / 2`. The count is kept on the thread making the change, under the session's own lock, as the probe's queue may be behind. That thread takes the time, hands off, and observes again at once, since a request can end and the next start within milliseconds.

`request.started` carries the time of its change, and `request.completed` the request's duration, with its usage, its context size and any overflow as <doc:Measurement> describes. The session is held strongly from its request's end until the completion is sent, as an app often drops a session as soon as its last response returns. Each request is in flight on the probe's queue from its start to its end, so the requests in flight are counted in step with the overflows handed over between them; an overflow is recorded with that count in an ``OverflowTracker``.

### A session's end

When the app releases a session, its sentinel queues the end, which runs once: the session is removed, and `session.ended` sent. As each request's completion holds the session, the end follows its last `request.completed`. A session the app never releases is ended by Brim when the app's connection closes.

### Captured text

`BRIM_CAPTURE_TEXT=1`, and no other value, turns capture on for the probe's life; Brim passes it when it relaunches an app while its capture setting is on. The status then says so, ending with `; text capture on`, or being just that without another detail.

With capture on, a request's end reads its session's transcript on a queue of its own, as the read can take a while, then goes back to the probe's queue. ``TextCapture`` takes the request's text by position, from the first prompt at or after where the last request's text ended up to the next prompt, the first request starting after whatever transcript the session was made with (see ``TranscriptRequest``), as its earlier requests aren't the session's own: the prompt, and the responses joined by newlines. Tool calls, tool output and reasoning are left out. Text segments are joined by newlines, a structured segment is its JSON, and any other segment is empty. Each field is cut to 4,096 characters and marked truncated when cut, an empty field is left out, and a request with neither has no text, nor has one whose entries hold no response, as <doc:Measurement> explains. `request.completed` then carries it, at the time of the change that ended the request; the session is held until its transcript is read, by when the send is already queued, so its end still follows. A failed request reads nothing, but its completion, and any overflow, still goes through the transcript's queue, so it can't overtake the request before it. With capture off, a request with usage still reads the transcript this way, as only the transcript shows that it called a tool (see <doc:Measurement>), but carries no text; with neither capture nor usage nothing is read.

### What may run where

- The constructor, on the main thread: the guards, the table, `dlsym`, patching and installing the error hook, then one hand-off. Nothing that waits on the model, the socket or the queue.
- The trampoline's callback and Observation's change, on the app's threads: the tracking record, the count under its lock, the time, the sentinel and observation, and hand-offs; the callback also reads how long the new session's transcript is, before the app can add a prompt to it. Never a send, and never a wait.
- The sentinel, during the deallocation: one hand-off, never touching the session.
- The error hook, on every throw: at most two type comparisons, and for an overflow alone, a cast and one hand-off. Never throwing, locking or logging.
- The usage queue: only the read of a session's usage, 20 ms after a request ends.
- The transcript's queue: only the read of a session's transcript, for its text or a meter.
- The context size's queue: only the lookup of the model's context size.
- The counting chain: one token count at a time, in a detached task of utility priority.
- The probe's queue: all its state, every send and every log line.

Nothing in the probe force-unwraps, uses `try!` or calls `fatalError`.

### Log lines

``SystemProbeLog`` writes the probe's lines to the unified log, subsystem `sh.brim.probe`, category `probe`, as public. They carry identifiers, states and reasons, never the app's text.

| Line | When |
|---|---|
| `Brim probe disabled: <reason>` | A guard refused. |
| `rebind <name>: <n> pointer(s)` | Each symbol rebound, 0 for one not found or refused. |
| `throw hook off (BRIM_PROBE_THROW_HOOK=0): overflows aren't reported` | The error hook was turned off. |
| `Brim probe loaded pid=<pid> udid=<udid or -> socket=<path or -> <state>[: <detail>]` | The probe started. |
| `connected to Brim: <n> dropped` / `disconnected from Brim: <reason>` | The connection came up or went down. |
| `session <id> created via slot <n> (main thread: <bool>)` | A session was registered. |
| `<request> started (change on main thread: <bool>)` | A request started. |
| `context overflow thrown: tokenCount=<n or -1> contextSize=<n or -1> (<k> request(s) in flight)` | An overflow was handed to the probe. |
| `<request> usage Δ input=<n> output=<n> <exactness> (cumulative input=<n> output=<n>; read +<ms> ms, queued <ms> ms)` | A request's usage was read; `read` is after its end, `queued` how long it then waited for the probe's queue. |
| `<request> usage unchanged (cumulative …; read …, queued …)` | A request added no usage: it failed. |
| `<request> usage read +<ms> ms, after request <n> ended: its share goes to a later request as estimated` | An error: the read came too late. |
| `<request> ended with a context overflow` | An overflow was given to the request. |
| `context size lookup: <n> after <ms> ms` | The model's context size was looked up, 0 while it loads. |
| `session <id> setup: instructions=<n> tools=<n> (<count>) outputFormat=<n> took <s>s` | A session's setup was counted, -1 for what wasn't. |
| `session <id> transcript read took <ms> ms` | Reading a transcript for the setup took over 250 ms. |
| `tokenCount(<what>) failed: <error>` | An error: a setup count failed. |
| `<request> tokenCount(transcript)=<n> entries=<n> took <s>s` | A transcript was measured. |
| `<request> transcript queued or unchanged (<n> waiting)` | At debug level: a transcript is waiting, or was measured already. |
| `<request> measurement skipped: the session is responding again` | A transcript wasn't measured. |
| `<request> tokenCount failed: <error>` | An error: a transcript's count failed. |
| `<request> held the probe queue for <ms> ms: usage <ms>, events <ms>, transcript meter <ms>, setup meter <ms>` | An error: a request's end kept the queue over 250 ms; with capture on, `text <ms>` in place of the usage, or the usage alone, as the two are timed apart. |
| `session <id> ended (<n> live)` | A session ended. |
| `overhead <section>: n=<n> wall p50/p95/max=<ms>/<ms>/<ms>ms cpu=<ms>/<ms>/<ms>ms main-thread=<n>` | After each session's end, per section timed since the process started. |

Read them with:

```sh
xcrun simctl spawn booted log stream --level info --predicate 'subsystem == "sh.brim.probe"'
```

with `--level debug` for the debug line.

### A new runtime

The symbol table lists, per runtime, the initialisers' mangled names. Supporting a new runtime is a data change:

1. Run `scripts/dump-fm-symbols.sh`. It writes Foundation Models' exported symbols, raw and demangled, to `traces/`, from each installed runtime that has a standalone binary and from the Simulator SDK.
2. Add the runtime's entry to `BrimProbe/SymbolTable.json`, with each initialiser's mangled name, whether it throws, whether it's generic, and whether it's hooked.
3. Extend `ShippedSymbolTableTests` to select the new entry.

A new major version also needs the trampolines and the error hook checked live on it before the guard lets the probe run there, as a major can change the calling conventions and errors they rely on.

## Topics

### Starting

- ``ProbeStartup``
- ``ProbeHooks``
- ``ProbeRebinding``

### Following sessions

- ``Probe``
- ``ProbeSession``
- ``ProbeModel``
- ``OverflowRecogniser``

### Logging

- ``ProbeLog``
- ``SystemProbeLog``
