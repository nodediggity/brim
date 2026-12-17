# Events and the wire format

What a source reports, how it's written down, and what Brim keeps of it.

## Overview

Every source reports what it sees as ``Event`` values. An event is an envelope (when, which source, which process) around one payload. Everything Brim shows is folded from events, and the history stores nothing else, so events are the one record of what happened.

### The envelope

- `timestamp` is in milliseconds since the Unix epoch, and may be fractional.
- `source` is an ``Event/SourceKind``: `probe` for a probe injected into the app under test, received by ``ProbeServer``, `log` for the unified log, and `trace`, kept for an Instruments trace import. The set is open, so a kind this build doesn't know is kept as it is.
- `origin` is the process the event is about: its pid, the simulator's UDID (absent for a process on the Mac itself), and the executable's name when known. ``ProcessID`` identifies a process the same way, and describes itself as `<udid>/<pid>`, or `host/<pid>` on the Mac.
- `sessionID` is the session the payload names, if any. A process's implicit session, `<pid>-implicit`, takes what can't be put in a named one.

### Payloads

``Event/Payload`` is one of eight known types, or `unknown` for a type from a newer producer, of which only the name is kept.

- `session.started`: a language model session was created, with its model, context size in tokens, tool count and instructions' tokens when known.
- `session.ended`: the session ended, or the probe connection that reported it closed.
- `request.started` and `request.completed`: a `respond` or `streamResponse` call began and ended, successfully or not. The completion carries the ``Event/TokenUsage`` (absent when the source saw the request end but no counts), the ``Event/RequestTiming`` (the duration and the time to first token, in milliseconds), the context size the request ran against, the captured text, if any, and `failed` when the request ended with an error other than running out of context, which `context.exceeded` reports. The log gives every such error; the probe sees one only where it can read the session's usage, as a request that leaves usage unchanged.
- `transcript.measured`: the token count of the session's whole transcript, and how many entries were measured.
- `setup.measured`: the fixed parts of the context in tokens, each absent when not measured: the instructions, the tool definitions, and the output format, which is what a structured response's schema adds to a prompt.
- `context.exceeded`: a request failed because the context overflowed, with the tokens the framework said it needed. Its session is absent when the source couldn't attribute the overflow.
- `probe.status`: a probe's own health (loaded, hooked, degraded or disabled), the simulator runtime, and how many events it dropped from its buffer since its last report.

### Exactness

Each token count says how it was obtained, as an ``Event/Exactness``: `estimated` is not a direct reading, `counted` was measured in the app with `tokenCount(for:)`, which may leave out the framework's overhead, and `exact` was reported by the framework itself. They are ordered from least to most trustworthy, so a value derived from several counts is as exact as the least exact of them.

A request's effective total is its `total`, or `input + output` when the producer left the total out but sent both parts. The counts come from an untrusted producer, so a sum that would overflow gives no total at all. Cached input tokens are shown with each request, but no derived value uses them.

### The privacy gate

``StoragePolicy`` decides what of each event Brim keeps, before it is shown, stored or restored. It drops unknown types, since a newer producer might put the app's text in a type this build can't vet, and removes captured text unless capture is on. Capture is off by default; <doc:Relaunch> describes the setting.

Captured text (``Event/RequestText``) holds a request's prompt and response, each cut to 4,096 characters so a captured request stays small, and marked truncated when either was cut. Only `request.completed` carries text.

### The wire format

Events travel and are stored as NDJSON: one JSON object per line, with the keys `v`, `ts`, `source`, `origin`, `type` and `data`.

- The schema version `v` is `1`, the only version this build reads and writes. It is read first, so a line at another version is reported as unsupported even if the rest is malformed.
- ``EventEncoder`` writes keys sorted, slashes unescaped, and absent values left out, and ends every line with `\n`, the last included. An unknown type is written without `data`, since its payload was never kept. `truncated` and `failed` are written only when true, so lines written before `failed` existed read as they did.
- ``EventMapper`` reads one line. It rejects text that isn't UTF-8, including UTF-16 and UTF-32, whose NUL bytes would otherwise pass as UTF-8. A negative count, or an unknown probe state or exactness, makes the line malformed; the error names the missing or bad key and its path.
- ``EventStreamMapper`` reads a whole file, numbering lines from 1. Lines holding only whitespace are skipped but still counted, and a bad line becomes an error while the rest are read.

The domain types aren't `Codable`. One internal set of wire types, shared by the mapper and the encoder, spells each key once. The history stores this same JSON, so a change to the wire format changes what is stored; fixtures pin one stored line per payload, and such a change is made on purpose, with a migration.
