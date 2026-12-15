# Event sources

Where events come from: the simulators' unified log, read through processes Brim starts, probes in the apps themselves, and the simulators Brim watches.

## Overview

An ``EventSource`` produces events and reports its health, each as a stream with one consumer that finishes when the source goes away. Sources fail independently. Brim has two: ``LogStreamSource``, which reads every booted simulator's unified log, and ``ProbeServer``, which takes events from probes injected into the apps. The log source restarts its streams itself; the probe server keeps a failure until it's started again, by its switch or at launch.

### The intake

``EventIntake`` consumes the sources and is the only thing holding them. For each event, it:

1. drops it while Brim is paused, rather than holding it;
2. drops it, or removes its captured text, as the ``StoragePolicy`` says;
3. adds the time since the event happened to the ``LatencyStatistics``, which keep the latest 500 samples and give nearest-rank percentiles;
4. hands it on to be shown and to be saved.

A kind of source turned off in Settings is stopped, and isn't started at launch; turned on, it starts again. Turning sources on and off and changing the log's predicate run in the order they were asked for.

It keeps each source's ``SourceHealth``:

- **idle**: created but not started, or stopped;
- **running**: producing events, or ready to;
- **reconnecting**: lost its upstream and retrying, with the attempt's number;
- **degraded**: running, but seeing input it doesn't understand;
- **finished**: ended on its own;
- **failed**: gave up.

Degraded and failed carry a ``SourceHealth/Problem``, as data a view can word in any language. A source needs attention when it's reconnecting, degraded or failed; only degraded and failed have a problem to show.

### The log source

``LogStreamSource`` runs one `log stream` per booted simulator, opened when the simulator boots and stopped when it shuts down. Each stream's lines go through its own ``FoundationModelsLogParser``.

- **Restarts.** A stream that ends, cleanly or not, starts again with a new parser for as long as its simulator stays booted. It waits 1, 2, 4, 8 and 16 seconds, then 30 for every later attempt (``LogStreamBackoff``). A run of at least 10 seconds counts as having worked, so the attempts start again from the first. A restarted stream stays reconnecting until it gives a line.
- **Health.** The source's health is a failure to list the simulators first, then any stream's problem, then the highest reconnecting attempt.
- **The predicate.** ``LogStreamCommand`` picks the Foundation Models lines the parser reads and the lines that give the model's context size. Settings offers a replacement. ``LogPredicateChecker`` checks it first by running a booted simulator's `log show` with it, the same tool the streams use. The app counts a non-zero exit as a rejection, with what the tool wrote to standard error as the reason, unless a signal ended it. ``LogPredicateEditor`` applies a replacement only once it's accepted, keeps why one wasn't, and ignores another while a check runs; the built-in predicate needs no check, and choosing it while a check runs wins over that check. A changed predicate restarts every stream from the first attempt.
- **Context size.** A simulator's requests run against the Mac's model. Its context size, read through ``HostContextSizeReader``, is preferred over the size a process logs, which can be the model's full window rather than a session's. The model reads 0 until its metadata loads, so the reader tries up to 20 times. The size is read once and given to both sources through ``HostContextSizeReceiving``.

### The probe server

``ProbeServer`` listens on a Unix socket for probes, each sending its events one per line in the wire format, the one the history is saved and exported in.

- **The socket.** `Brim/probe.sock` in the home directory, which in the sandbox is the app's container: its Application Support is too deep for a socket's path, which may be at most 103 bytes. The directory is made private to the user, and the socket readable and writable by the user alone. A directory named by `BRIM_SOCKET`, for development, is made private only when Brim creates it. A socket left by a Brim that crashed is replaced; one something accepts on belongs to another Brim, and the server fails rather than cut it off, as it does when something other than a socket is at the path. Stopping removes the socket.
- **Who connects.** Only the user's own processes: the private directory is the first check, and the peer's user, asked of the system, the second. Any other connection is closed unread. Out of file descriptors, the server waits a second before accepting again, rather than retry at once.
- **Reading.** Each connection is read as its bytes arrive. Lines are split at the last newline, and an unfinished one waits for the rest, or is dropped when its probe closes. A line that doesn't decode is skipped and counted against its connection. A probe never sends a line of more than 1 MiB, so a connection is closed as soon as a line passes that, without reading on. A probe's health is published once for each read.
- **Sessions ended for the app.** A connection keeps the origin of its last event and the sessions started on it and not yet ended. Once it closes nothing will report them, so each gets a `session.ended` from the probe source, at the server's time: when the app exits, when the server closes it for a line too long, and when the probe is turned off or the server restarts. Quitting stops the server at once, through ``ProbeServer/stopNow()``, so the socket goes with Brim; the sessions that ends come too late to be saved.
- **Context size.** A `request.completed` without a context size gets the host's, since the probe's own lookup in the app can come up empty; one with its own keeps it.
- **Health.** A failure to listen first, then a connected probe whose last `probe.status` is degraded, then one that is disabled, the earliest connected named by its process or bundle identifier, then the unreadable lines of the connections still open. A probe's trouble and its unreadable lines go with its connection, so the source recovers when that app goes away.

### Reading the log

The parser reads `log stream --style ndjson` one line at a time, and most lines are skipped without being decoded.

- `Instrument` messages of the form `REQ|RSP,<event id>,<request id>,<turn id>,<session id>::{…}` give sessions, requests and their token counts. Their numbers arrive as strings, and the turn id is the request.
- On iOS 26, `PromptCompletion` signposts give only `SessionID=<session> RequestID=<request>` and timing, so that runtime logs no token counts.
- `Fetched context size: <n>` gives no event; the size is kept for the process's later requests.
- A request's start replaces any left by an earlier attempt of it, and at most 512 unfinished requests are remembered when their processes end first.
- A process's bundle identifier comes from its executable's path through ``BundleIdentifierResolver``.

``LogTimestamp`` reads the log's timestamps, such as `2026-10-11 17:44:44.112215+0100`, keeping the fraction, and rejects any field out of range.

### When the log changes

The log's format is private, so the parser's ``FoundationModelsLogParser/Diagnostics`` count what it reads, and ``LogStreamProblem`` turns them into the stream's problem after each line:

- a line that gives an event clears the problem, since the log still parses;
- an `Instrument` message outside its format, or a signpost without both ids, is unrecognised, and the stream is degraded with the count and the start of the latest;
- 20 lines naming the Foundation Models subsystem without any of them decoding means the format is no longer understood. Those lines are found in the raw text, so they count even when a format change stops them decoding.

A change is reported at once, except a growing unrecognised count, at most once a second.

### Processes

``ProcessRunner`` is the one way Brim starts child processes: an absolute executable and an array of arguments, never a shell.

- A child gets Brim's environment, with what it's given over it, but none of Brim's own `SIMCTL_CHILD_` variables: `simctl` would hand them to what it launches in a simulator.
- A command run to the end reads its standard input from the null device. When it times out or its caller is cancelled, the child is sent SIGTERM, and SIGKILL after a second if it's still running; the call throws at once. A failure reports the last 4 KiB of standard error.
- A streamed command's standard input stays open. When its consumer stops, standard input is closed and the child is sent SIGTERM, then SIGKILL.
- Each output stream ends at end of file, or shortly after the child exits, so a grandchild holding a pipe open can't hold up the caller.
- Every running child is ended when Brim quits, including on SIGTERM.

In the App Sandbox, `xcrun` refuses to run, so Brim runs CoreSimulator's own `simctl`. A sandboxed `simctl` can't pass a signal on to the process it spawned, so `log stream` runs under the simulator's shell, which ends it once its standard input reaches end of file. Closing standard input is how a stream is stopped. The predicate is the shell's first argument, never part of the script.

### Simulators

``SimulatorMonitor`` polls for simulators every 2 seconds and emits the list when it changes; all its subscribers share one poll, which runs while any of them listens. A subscriber can see only the booted simulators, so only boots and shutdowns reach it. A run of failed polls emits one failure. The app passes only the lists to ``SimulatorList``, so it keeps the last list through failures.

Listing with `simctl` costs too much CPU to poll, so ``DeviceSetReader`` reads each simulator's `device.plist` from CoreSimulator's device set, under the real home directory rather than the sandbox's container, re-reading only the files that changed. The format is private to CoreSimulator. When the device set can't be read, the monitor falls back to `simctl list devices -j`.

A ``SimulatorDevice`` has its ``SimulatorRuntime``, and a ``RuntimeNote`` flags what's worth telling the developer: a runtime whose major version differs from the Mac's, where some features such as tool calling fail, and iOS 26, which logs no token counts. ``HostModel`` is the Mac's model and whether it can be used.
