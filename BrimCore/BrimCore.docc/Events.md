# Events and the wire format

What a source reports, how it's written down, and what Brim keeps of it.

## Overview

Every source reports what it sees as ``Event`` values. An event is an envelope (when, which source, which process) around one payload. Everything Brim shows is folded from events, and the history stores nothing else. Events are therefore the one record of what happened.

### The envelope

| Field | Holds |
|---|---|
| `timestamp` | Milliseconds since the Unix epoch. It may be fractional. |
| `source` | An ``Event/SourceKind``. `probe` is a probe injected into the app under test, received by ``ProbeServer``. `log` is the unified log. The set is open, so a kind that this build doesn't know is kept as it is. |
| `origin` | The process that the event is about: its pid, the simulator's UDID, and the executable's name when it's known. The UDID is absent for a process on the Mac itself. ``ProcessID`` identifies a process the same way. It describes itself as `<udid>/<pid>`, or as `host/<pid>` on the Mac. |
| `sessionID` | The session that the payload names, if any. A process's implicit session, `<pid>-implicit`, takes what can't be put in a named one. |

### Payloads

``Event/Payload`` is one of eight known types, or `unknown` for a type from a newer producer. Only an unknown type's name is kept.

| Type | Reports |
|---|---|
| `session.started` | A language model session was created. It carries the model, the context size in tokens, the tool count, and the instructions' tokens when they're known. |
| `session.ended` | The session ended, or the probe connection that reported it closed. |
| `request.started` | A `respond` or `streamResponse` call began. |
| `request.completed` | The call ended, successfully or not. See below. |
| `transcript.measured` | The token count of the session's whole transcript, and how many entries were measured. |
| `setup.measured` | The fixed parts of the context in tokens: the instructions, the tool definitions, and the output format, which is what a structured response's schema adds to a prompt. Each part is absent when it wasn't measured. |
| `context.exceeded` | A request failed because the context overflowed. It carries the tokens that the framework said the request needed. Its session is absent when the source couldn't attribute the overflow. |
| `probe.status` | A probe's own health (loaded, hooked, degraded or disabled), the simulator runtime, and how many events the probe dropped from its buffer since its last report. |

A completion carries these:

- the ``Event/TokenUsage``, which is absent when the source saw the request end but saw no counts
- the ``Event/RequestTiming``: the duration and the time to first token, in milliseconds
- the context size that the request ran against
- the captured text, if any
- `failed`, when the request ended with an error other than running out of context, which `context.exceeded` reports

The log gives every such error. The probe sees an error only where it can read the session's usage, as a request that leaves the usage unchanged.

### Exactness

Each token count says how it was obtained, as an ``Event/Exactness``:

| Exactness | Means |
|---|---|
| `estimated` | Not a direct reading. |
| `counted` | Measured in the app with `tokenCount(for:)`, which may leave out the framework's overhead. |
| `exact` | Reported by the framework itself. |

The cases are ordered from least to most trustworthy. A value derived from several counts is as exact as the least exact of them.

A request's effective total is its `total`. When the producer left the total out but sent both parts, the effective total is `input + output`. The counts come from an untrusted producer, so a sum that would overflow gives no total at all. Cached input tokens are shown with each request, but no derived value uses them.

### The privacy gate

``StoragePolicy`` decides what of each event Brim keeps, before the event is shown, stored or restored. The policy drops unknown types, because a newer producer might put the app's text in a type that this build can't vet. It removes captured text unless capture is on. Capture is off by default, and <doc:Relaunch> describes the setting.

Captured text (``Event/RequestText``) holds a request's prompt and response. Each is cut to 4,096 characters, so a captured request stays small. The text is marked truncated when either was cut. Only `request.completed` carries text.

### The wire format

Events travel and are stored as NDJSON: one JSON object per line, with the keys `v`, `ts`, `source`, `origin`, `type` and `data`.

- The schema version `v` is `1`, the only version that this build reads and writes. The version is read first, so a line at another version is reported as unsupported even if the rest of the line is malformed.
- ``EventEncoder`` writes the keys sorted and the slashes unescaped, and leaves absent values out. It ends every line with `\n`, the last line included. An unknown type is written without `data`, because its payload was never kept. `truncated` and `failed` are written only when they're true, so lines written before `failed` existed read as they did.
- ``EventMapper`` reads one line. It rejects text that isn't UTF-8, including UTF-16 and UTF-32, whose NUL bytes would otherwise pass as UTF-8. A negative count, an unknown probe state or an unknown exactness makes the line malformed. The error names the missing or bad key and its path.

The domain types aren't `Codable`. One internal set of wire types, shared by the mapper and the encoder, spells each key once. The history stores this same JSON, so a change to the wire format changes what's stored. Fixtures pin one stored line for each payload. A change to the wire format is therefore made on purpose, with a migration.
