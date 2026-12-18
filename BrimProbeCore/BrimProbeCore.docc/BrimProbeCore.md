# ``BrimProbeCore``

The probe's code that needs no app: its start-up and orchestration, the events it sends Brim, its connection, and the bookkeeping behind its measurements.

## Overview

The probe is a library injected into an app in the iOS Simulator. It hooks the app's Foundation Models sessions and reports them to Brim, which shows them beside what it reads from the log. `BrimProbeCore` holds the parts of the probe that need no app, behind small ports where they would, so they're tested on the Mac without injecting anything. Of Foundation Models it uses only its error types, to recognise an overflow, which the Mac has too.

It's a static framework, built for macOS and the iOS Simulator, and it links nothing of Brim's: an app gets no `BrimCore`. The probe's library, `BrimProbe`, absorbs it with `BrimProbeHooks`, the probe's C and assembly, so that an injected app loads one self-contained file.

### The events

A ``ProbeEvent`` is what the probe sends: a payload, the time, and its origin (the simulator, the process and the app). There are eight payloads: the probe's status, a session starting and ending, a request starting and completing, a context overflow, and the measured transcript and setup.

``ProbeEventEncoder`` writes each as one line of JSON, with sorted keys and unescaped slashes, as `BrimCore` writes its own. The two frameworks don't share the code, so a contract test pins the wire: every payload the probe encodes is byte for byte what `BrimCore` encodes for the same event, and decodes to it.

## Topics

### Essentials

- <doc:ProbeInAnApp>
- <doc:Connection>
- <doc:Measurement>

### Events

- ``ProbeEvent``
- ``ProbeEventEncoder``

### The connection

- ``ProbeClient``
- ``ProbeConnection``
- ``ProbeConnectionFailure``
- ``ProbeSocketPath``
- ``DropOldestBuffer``

### Captured text

- ``TextCapture``
- ``TranscriptRequest``

### Hooking

- ``ProbeSymbolTable``
- ``ProbeGuard``

### Measurement

- ``UsageLedger``
- ``OverflowTracker``
- ``SetupMeter``
- ``TranscriptMeter``
- ``ToolLoopMeter``
- ``MeterContext``
- ``CountingChain``
- ``MeasurementQueue``
- ``DeallocationObserver``

### The probe's cost

- ``ProbeStopwatch``
- ``SignpostStopwatch``
- ``OverheadStatistics``
