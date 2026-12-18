# ``BrimProbeCore``

The probe's code that needs no app: its start-up and orchestration, the events it sends Brim, its connection, and the bookkeeping behind its measurements.

## Overview

The probe is a library injected into an app in the iOS Simulator. The probe hooks the app's Foundation Models sessions and reports them to Brim. Brim shows them beside what it reads from the log. `BrimProbeCore` holds the parts of the probe that need no app. Where a part would need one, it works behind a small port, so the parts are tested on the Mac without injecting anything. The framework uses only Foundation Models' error types, to recognise an overflow, and the Mac has those types too.

`BrimProbeCore` is a static framework, built for macOS and the iOS Simulator. It links nothing of Brim's, so an app gets no `BrimCore`. The probe's library, `BrimProbe`, absorbs the framework together with `BrimProbeHooks`, the probe's C and assembly. An injected app therefore loads one self-contained file.

### The events

A ``ProbeEvent`` is what the probe sends: a payload, the time, and the event's origin (the simulator, the process and the app). There are eight payloads:

- the probe's status
- a session starting, and a session ending
- a request starting, and a request completing
- a context overflow
- the measured transcript, and the measured setup

``ProbeEventEncoder`` writes each event as one line of JSON, with sorted keys and unescaped slashes, as `BrimCore` writes its own events. The two frameworks don't share the code, so a contract test pins the wire. Every payload the probe encodes is byte for byte what `BrimCore` encodes for the same event, and it decodes to that event.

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
