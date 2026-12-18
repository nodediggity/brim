# Event sources

Where events come from: the simulators' unified log, read through processes Brim starts, probes in the apps themselves, and the simulators Brim watches.

## Overview

An ``EventSource`` produces events and reports its health. Each is a stream with one consumer, and the stream finishes when the source goes away. Sources fail independently. Brim has two sources:

| Source | Reads | After a failure |
|---|---|---|
| ``LogStreamSource`` | Every booted simulator's unified log. | It restarts its streams itself. |
| ``ProbeServer`` | Events from probes injected into the apps. | It keeps the failure until it's started again, by its switch or at launch. |

### The intake

``EventIntake`` consumes the sources, and it's the only thing that holds them. The intake handles each event in four steps:

1. It drops the event while Brim is paused, rather than holding it.
2. It drops the event, or removes its captured text, as the ``StoragePolicy`` says.
3. It adds the time since the event happened to the ``LatencyStatistics``. The statistics keep the latest 500 samples and give nearest-rank percentiles.
4. It hands the event on to be shown and to be saved.

A kind of source that's turned off in Settings is stopped, and it isn't started at launch. When it's turned on, it starts again. Turning sources on and off, and changing the log's predicate, run in the order they were asked for.

The intake keeps each source's ``SourceHealth``:

| Health | Means |
|---|---|
| idle | The source is created but not started, or it's stopped. |
| running | The source is producing events, or is ready to. |
| reconnecting | The source lost its upstream and is retrying. The health carries the attempt's number. |
| degraded | The source is running, but is seeing input it doesn't understand. |
| failed | The source gave up. |

Degraded and failed carry a ``SourceHealth/Problem``, as data that a view can word in any language. A source needs attention when it's reconnecting, degraded or failed. Only degraded and failed have a problem to show.

### The log source

``LogStreamSource`` runs one `log stream` for each booted simulator. A stream is opened when its simulator boots, and stopped when the simulator shuts down. Each stream's lines go through the stream's own ``FoundationModelsLogParser``.

**Restarts.** A stream that ends, cleanly or not, starts again with a new parser for as long as its simulator stays booted. The stream waits 1, 2, 4, 8 and 16 seconds, then 30 seconds for every later attempt (``LogStreamBackoff``). A run of at least 10 seconds counts as having worked, so the attempts start again from the first. A restarted stream stays reconnecting until it gives a line.

**Health.** The source's health is, in order of precedence, a failure to list the simulators, then any stream's problem, then the highest reconnecting attempt.

**The predicate.** ``LogStreamCommand`` picks the Foundation Models lines that the parser reads, and the lines that give the model's context size. Settings offers a replacement predicate. ``LogPredicateChecker`` checks the replacement first, by running a booted simulator's `log show` with it. That's the same tool the streams use. The app counts a non-zero exit as a rejection, with what the tool wrote to standard error as the reason, unless a signal ended the tool.

``LogPredicateEditor`` applies a replacement only once it's accepted, and keeps the reason why one wasn't. The editor ignores another replacement while a check runs. The built-in predicate needs no check, and choosing it while a check runs wins over that check. A changed predicate restarts every stream from the first attempt.

**Context size.** A simulator's requests run against the Mac's model. The Mac model's context size is read through ``HostContextSizeReader``. That size is preferred over the size a process logs, because a process can log the model's full window rather than a session's. The model reads 0 until its metadata loads, so the reader tries up to 20 times. The size is read once, and given to both sources through ``HostContextSizeReceiving``.

### The probe server

``ProbeServer`` listens on a Unix socket for probes. Each probe sends its events one per line in the wire format, which is the format that the history is saved and exported in.

**The socket.** The socket is `Brim/probe.sock` in the home directory. In the sandbox, the home directory is the app's container. The container's Application Support is too deep for a socket's path, which may be at most 103 bytes. The directory is made private to the user, and the socket is readable and writable by the user alone. A directory named by `BRIM_SOCKET`, for development, is made private only when Brim creates it.

A socket left by a Brim that crashed is replaced. A socket that something accepts on belongs to another Brim, and the server fails rather than cut that Brim off. The server also fails when something other than a socket is at the path. Stopping removes the socket.

**Who connects.** Only the user's own processes connect. The private directory is the first check, and the peer's user, asked of the system, is the second. Any other connection is closed unread. When the server is out of file descriptors, it waits a second before accepting again, rather than retrying at once.

**Reading.** Each connection is read as its bytes arrive. Lines are split at the last newline. An unfinished line waits for the rest, or is dropped when its probe closes. A line that doesn't decode is skipped, and counted against its connection. A probe never sends a line of more than 1 MiB, so a connection is closed as soon as a line passes that size, without reading on. A probe's health is published once for each read.

**Sessions ended for the app.** A connection keeps the origin of its last event, and the sessions started on it and not yet ended. Once the connection closes, nothing will report those sessions. Each one therefore gets a `session.ended` from the probe source, at the server's time. That happens in these cases:

- when the app exits
- when the server closes the connection for a line that's too long
- when the probe is turned off, or the server restarts

Quitting stops the server at once, through ``ProbeServer/stopNow()``, so the socket goes with Brim. The sessions that the stop ends come too late to be saved.

**Context size.** A `request.completed` without a context size gets the host's size, because the probe's own lookup in the app can come up empty. A completion with its own size keeps it.

**Health.** The server's health is, in order of precedence:

1. a failure to listen
2. a connected probe whose last `probe.status` is degraded
3. a connected probe whose last `probe.status` is disabled
4. the unreadable lines of the connections still open

For the second and third, the earliest connected probe is named, by its process or bundle identifier. A probe's trouble and its unreadable lines go with its connection, so the source recovers when that app goes away.

### Reading the log

The parser reads `log stream --style ndjson` one line at a time. Most lines are skipped without being decoded.

| Line | Gives |
|---|---|
| `Instrument` messages of the form `REQ\|RSP,<event id>,<request id>,<turn id>,<session id>::{…}` | Sessions, requests and their token counts. Their numbers arrive as strings, and the turn ID is the request. |
| `PromptCompletion` signposts, on iOS 26 | Only `SessionID=<session> RequestID=<request>` and timing. That runtime therefore logs no token counts. |
| `Fetched context size: <n>` | No event. The size is kept for the process's later requests. |

A request's start replaces any start left by an earlier attempt of the request. At most 512 unfinished requests are remembered when their processes end first. A process's bundle identifier comes from its executable's path, through ``BundleIdentifierResolver``.

``LogTimestamp`` reads the log's timestamps, such as `2026-10-11 17:44:44.112215+0100`. It keeps the fraction, and rejects any field that's out of range.

### When the log changes

The log's format is private. The parser's ``FoundationModelsLogParser/Diagnostics`` therefore count what it reads, and ``LogStreamProblem`` turns them into the stream's problem after each line:

- A line that gives an event clears the problem, because the log still parses.
- An `Instrument` message outside its format, or a signpost without both IDs, is unrecognised. The stream is then degraded, with the count and the start of the latest such line.
- 20 lines that name the Foundation Models subsystem, without any of them decoding, mean that the format is no longer understood. Those lines are found in the raw text, so they count even when a format change stops them decoding.

A change is reported at once. The exception is a growing unrecognised count, which is reported at most once a second.

### Processes

``ProcessRunner`` is the one way that Brim starts child processes. It takes an absolute executable and an array of arguments, and never uses a shell.

- A child gets Brim's environment, with what it's given laid over it. It gets none of Brim's own `SIMCTL_CHILD_` variables, because `simctl` would hand them to what it launches in a simulator.
- A command that's run to the end reads its standard input from the null device. When the command times out, or its caller is cancelled, the child is sent SIGTERM. If the child is still running after a second, it's sent SIGKILL. The call throws at once. A failure reports the last 4 KiB of standard error.
- A streamed command's standard input stays open. When the command's consumer stops, standard input is closed, and the child is sent SIGTERM, then SIGKILL.
- Each output stream ends at end of file, or shortly after the child exits. A grandchild that holds a pipe open therefore can't hold up the caller.
- Every running child is ended when Brim quits, including on SIGTERM.

In the App Sandbox, `xcrun` refuses to run, so Brim runs CoreSimulator's own `simctl`. A sandboxed `simctl` can't pass a signal on to the process it spawned. `log stream` therefore runs under the simulator's shell, which ends it once its standard input reaches end of file. Closing standard input is how a stream is stopped. The predicate is the shell's first argument, never part of the script.

### Simulators

``SimulatorMonitor`` polls for simulators every 2 seconds, and emits the list when it changes. All its subscribers share one poll, which runs while any of them listens. A subscriber can see only the booted simulators, so only boots and shutdowns reach it. A run of failed polls emits one failure. The app passes only the lists to ``SimulatorList``, so the list keeps the last list through failures.

Listing with `simctl` costs too much CPU to poll. ``DeviceSetReader`` therefore reads each simulator's `device.plist` from CoreSimulator's device set, and reads again only the files that changed. The device set is under the real home directory, rather than the sandbox's container. The format is private to CoreSimulator. When the device set can't be read, the monitor falls back to `simctl list devices -j`.

A ``SimulatorDevice`` has its ``SimulatorRuntime``. A ``RuntimeNote`` flags what's worth telling the developer:

- a runtime whose major version differs from the Mac's, where some features, such as tool calling, fail
- iOS 26, which logs no token counts

``HostModel`` is the Mac's model, and whether it can be used.
