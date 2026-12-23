# The probe in an app

How the probe's library starts in an app, finds its sessions, and follows their requests without holding up the app.

## Overview

The probe is `libBrimProbe.dylib`, a dynamic library for the iOS Simulator. It's built for arm64 only, and for iOS 26 at the oldest. Brim carries it at `Contents/Resources/Probe`, with its own signature. An app launched with the library in `DYLD_INSERT_LIBRARIES` loads it before the app's own code runs. The library absorbs `BrimProbeCore` and `BrimProbeHooks`, which are both static, so the app loads one self-contained file that links only system libraries.

The work is split three ways:

| Part | Holds |
|---|---|
| `BrimProbeHooks` | The rebinding of the app's imports, the trampolines and the Swift error hook, in C and assembly. |
| `BrimProbeCore` | Start-up, the status, the probe's orchestration and its measurements. They're written against small ports: ``ProbeHooks``, ``ProbeSession``, ``ProbeModel``, ``ProbeLog``, ``ProbeStopwatch``, the clock, the queues and the connection. All of it is therefore tested on the Mac. |
| The library itself | `LanguageModelSession`'s conformance to ``ProbeSession``, `SystemProbeModel` (which adapts `SystemLanguageModel.default` to ``ProbeModel``), the constructor and the composition. These are left to a live run. |

### Start-up

A C constructor runs before the app's code, because dyld runs it first. It calls ``ProbeStartup/start(environment:platform:systemVersion:symbolTable:bundlePath:hooks:log:)`` on the main thread. Start-up takes the runtime from `SIMULATOR_RUNTIME_VERSION`, or from the system's version without it. It decodes the symbol table that was embedded in the library at build time, and it asks ``ProbeGuard``. On a refusal, nothing is patched, and the probe reports itself `disabled` with the reason.

Otherwise, start-up rebinds the selected entry's hooked initialisers, at most one per trampoline. It installs the error hook unless `BRIM_PROBE_THROW_HOOK=0`. The status it returns is one of two:

- `hooked` names the initialisers it patched and the table entry, as `table 27.0` or `table 27.0 used for 27.1`.
- `degraded` says what went wrong: a symbol wasn't found, a symbol was refused a trampoline, nothing was patched, the table had no runtimes or was unreadable, or the error hook isn't in.

A degraded probe still follows the sessions it can.

A ``Probe`` is then made for the life of the app. The probe connects to Brim through a ``ProbeClient``, and sends `loaded` and then the status. The client also opens each later connection with the status.

### Rebinding

The app calls `LanguageModelSession`'s initialisers through pointers in its own images. For each hooked symbol, the probe looks the symbol up with `dlsym` and routes a trampoline to it. dyld then calls the probe back for each image already loaded and for each image loaded later. Only images under the app's bundle are patched, never a system image or the probe's own. Each pointer that holds the symbol is checked again just before it's rewritten to the trampoline. `__DATA_CONST` is made read-only again afterwards.

### The trampolines

There are eight trampolines, in arm64 assembly, one per slot. Each trampoline calls its slot's original with every argument register, the indirect result, and Swift's self and error registers as they came. The trampoline then hands the new session and the slot to a callback. It returns the original's result, either in x0 or written through the indirect result. The callback may change x1 to x7, so a function that returns more than x0 in registers is never routed through a trampoline. A throwing initialiser that threw reports nothing and keeps its error. The callback is a function pointer, set before anything is routed. The tests set it to their own function.

### The error hook

The probe sees a context overflow only as an error thrown, before the request ends. The probe installs itself once as the Swift runtime's `_swift_willThrow` handler. The hook is chained to the handler before it, which is called first. The hook runs on every throw in the app, so it compares the error's type and does nothing more unless the error is Foundation Models' overflow. For an overflow, ``OverflowRecogniser`` takes the error's counts, and the probe's queue is handed the overflow. Without a usable `_swift_willThrow`, the hook stays out, and the status says that overflows aren't reported.

### Sessions

The trampoline's callback runs inside the initialiser, on the thread that made the session. ``Probe/register(_:slot:)`` holds the session weakly, so only the app's references decide the session's life. It hands the rest to the probe's queue: the next ID, `<pid>-<n>`, and `session.started`. Before it returns to the app, it attaches a ``DeallocationObserver`` sentinel and starts observing the session, so the session's first request can't be missed.

### Requests

Each change of `isResponding` is a boundary. The probe doesn't read the new value. Instead, it counts the changes, because the value alternates:

- An odd change starts request `(n + 1) / 2`.
- An even change ends request `n / 2`.

The count is kept on the thread that makes the change, under the session's own lock, because the probe's queue may be behind. That thread takes the time, hands off, and observes again at once, because a request can end and the next one start within milliseconds.

`request.started` carries the time of its change. `request.completed` carries the request's duration, with its usage, its context size and any overflow, as <doc:Measurement> describes. The session is held strongly from its request's end until the completion is sent, because an app often drops a session as soon as its last response returns. Each request is in flight on the probe's queue from its start to its end. The requests in flight are therefore counted in step with the overflows handed over between them. An overflow is recorded with that count in an ``OverflowTracker``.

### A session's end

When the app releases a session, the session's sentinel queues the end, which runs once. The end removes the session and sends `session.ended`. Each request's completion holds the session, so the end follows the session's last `request.completed`. Brim ends a session the app never releases when the app's connection closes.

### Captured text

`BRIM_CAPTURE_TEXT=1` turns capture on for the probe's life, and no other value does. Brim passes it when it relaunches an app while Brim's capture setting is on. The status then says so: it ends with `; text capture on`, or is just that when there's no other detail.

With capture on, a request's end reads its session's transcript on a queue of its own, because the read can take a while. The work then goes back to the probe's queue. ``TextCapture`` takes the request's text by position:

| Rule | Detail |
|---|---|
| Where a request starts | At the first prompt at or after where the last request's text ended. |
| Where it stops | At the next prompt. |
| The first request | It starts after whatever transcript the session was made with (see ``TranscriptRequest``), because those earlier requests aren't the session's own. |
| What it takes | The prompt, and the responses joined by newlines. Tool calls, tool output and reasoning are left out. |
| Segments | Text segments are joined by newlines. A structured segment is its JSON. Any other segment is empty. |
| Length | Each field is cut to 4,096 characters, and marked truncated when cut. |
| Empty | An empty field is left out. A request with neither field has no text. A request whose entries hold no response has none either, as <doc:Measurement> explains. |

`request.completed` then carries the text, at the time of the change that ended the request. The session is held until its transcript is read. By then the send is already queued, so the session's end still follows it. A failed request reads nothing. Its completion and any overflow still go through the transcript's queue, so they can't overtake the request before them.

With capture off, a request with usage still reads the transcript this way, because only the transcript shows that the request called a tool (see <doc:Measurement>). That request carries no text. With neither capture nor usage, nothing is read.

### What may run where

| Where | What may run |
|---|---|
| The constructor, on the main thread | The guards, the table, `dlsym`, patching and installing the error hook, then one hand-off. Nothing that waits on the model, the socket or the queue. |
| The trampoline's callback and Observation's change, on the app's threads | The tracking record, the count under its lock, the time, the sentinel and observation, and hand-offs. The callback also reads how long the new session's transcript is, before the app can add a prompt to it. Never a send, and never a wait. |
| The sentinel, during the deallocation | One hand-off, never touching the session. |
| The error hook, on every throw | At most two type comparisons. For an overflow alone, a cast and one hand-off. Never throwing, locking or logging. |
| The usage queue | Only the read of a session's usage, 20 ms after a request ends. |
| The transcript's queue | Only the read of a session's transcript, for its text or a meter. |
| The context size's queue | Only the lookup of the model's context size. |
| The counting chain | One token count at a time, in a detached task of utility priority. |
| The probe's queue | All the probe's state, every send and every log line. |

Nothing in the probe force-unwraps, uses `try!` or calls `fatalError`.

### Log lines

``SystemProbeLog`` writes the probe's lines to the unified log, subsystem `bar.brim.probe`, category `probe`, as public. They carry identifiers, states and reasons, never the app's text.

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
| `<request> usage Δ input=<n> output=<n> <exactness> (cumulative input=<n> output=<n>; read +<ms> ms, queued <ms> ms)` | A request's usage was read. `read` is the time after the request's end, and `queued` is how long the read then waited for the probe's queue. |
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
| `<request> held the probe queue for <ms> ms: usage <ms>, events <ms>, transcript meter <ms>, setup meter <ms>` | An error: a request's end kept the queue over 250 ms. With capture on, the line has `text <ms>` in place of the usage, or the usage alone, because the two are timed apart. |
| `session <id> ended (<n> live)` | A session ended. |
| `overhead <section>: n=<n> wall p50/p95/max=<ms>/<ms>/<ms>ms cpu=<ms>/<ms>/<ms>ms main-thread=<n>` | After each session's end, per section timed since the process started. |

Read the lines with this command:

```sh
xcrun simctl spawn booted log stream --level info --predicate 'subsystem == "bar.brim.probe"'
```

Use `--level debug` to see the debug line.

### A new runtime

The symbol table lists the initialisers' mangled names for each runtime. Supporting a new runtime is a data change:

1. Run `scripts/dump-fm-symbols.sh`. It writes Foundation Models' exported symbols, raw and demangled, to `traces/`, from each installed runtime that has a standalone binary and from the Simulator SDK.
2. Add the runtime's entry to `BrimProbe/SymbolTable.json`, with each initialiser's mangled name, whether it throws, whether it's generic, and whether it's hooked.
3. Extend `ShippedSymbolTableTests` to select the new entry.

A new major version also needs the trampolines and the error hook checked live on it before the guard lets the probe run there. A major version can change the calling conventions and the errors that they rely on.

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
