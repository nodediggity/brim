# Testing

How Brim is tested, and the idioms the tests share.

## Overview

Brim is built test first. Every behaviour starts as a failing test. Every commit leaves the whole suite green with no warnings, and warnings are errors in every target.

| Target | Tests | With |
|---|---|---|
| `BrimCoreTests` | The core. It's black-box: it imports `BrimCore` without `@testable`, so it tests only what the app can use. | XCTest |
| `BrimProbeCoreTests` | The probe's frameworks, black-box too. It alone links both `BrimCore` and `BrimProbeCore`, for the contract test. Each of the probe's payloads encodes byte for byte as `BrimCore` encodes the same event, and decodes to that event. | XCTest |
| `BrimAppTests` | The app: its composition, its AppKit views, the popover end to end, and snapshots. | XCTest |

The `CI_macOS` scheme runs them all. The [testing guide](https://github.com/nodediggity/brim/blob/main/docs/development/testing.md) shows how.

### The idioms

| Idiom | What it does |
|---|---|
| `makeSUT` | Each test case builds its system under test, and the doubles it needs, in one `makeSUT(file:line:)`. A test therefore reads as what it checks. |
| Leak tracking | `trackForMemoryLeaks` fails a test when an object the test built outlives it, so retain cycles in closures show at once. |
| Spies and stubs | A spy records the messages it receives, and a stub answers with what the test set. Neither carries logic. |
| Specs for ports | What every ``EventStore`` must do is one spec, run against each implementation. A new store is therefore held to the same contract. |
| Fixed inputs | Clocks are injected and moved by the test, and so are the locale and the calendar. A test never depends on the machine's time, language or time zone. |
| One behaviour, one test | A test's name says what happens. When a test is written for an existing behaviour, breaking that behaviour in the code makes sure the test fails for the right reason. |
| Waits end on their condition | A test waits for what it expects on an expectation that its spy fulfils as soon as the spy records it, and gives up after 5 s. A test that passes therefore costs no more than it must, and a full run's load doesn't fail it. A wait on a child process allows 10 s. A test that expects nothing to happen says how long it waits. A test that waits for an animation to end waits for the animation to say so, rather than for its length. |

### Fixtures

**Real captures.** The log and probe fixtures were recorded from `SignalSample`, the app that `BrimDemo` was carried over from, running its scenarios. The logs come from iOS 26.5 and 27.1. The probe's events, and what Instruments recorded, come from 27.1. The parser is therefore tested against what the system actually writes. The golden files and their raw captures, in `BrimProbeCoreTests/Golden/Files`, were recorded from `BrimDemo` itself on iOS 27.2.

**The stored form.** One stored line for each payload is pinned, so a change to what the history writes or reads fails a test. Such a change needs a migration.

**Localisation.** Each string catalog is checked so that every key in one language exists in every other, plain or plural, ready for a second language.

### Integration

**The history.** The Core Data history is tested on a real store, saving in one history and restoring in another.

**The probe server.** ``ProbeServer`` is tested on real sockets, with real clients writing to them. The sockets are under `/tmp`, so their paths stay short. A test may need to show that nothing more came of a probe once the server has closed it or answered it. The test then sends an event on a new connection, and that event must be the next one the server yields, because the server reads its connections in turn. Only where that can't work does a test wait a moment instead.

**The probe's client.** The client is tested on real sockets too, against a listener that the tests control. The listener may not be there yet, may never accept, may accept late, or may close. Retries are a few milliseconds apart.

**The probe's C and assembly.** These are tested on the Mac, which is arm64 like the Simulator.

- The rebinder rewrites the test bundle's own imports of `getpgrp` and `getppid` to test functions, and puts them back.
- The trampolines are called through an assembly harness in the test target, because Swift can't set or read the indirect result, or Swift's self and error registers.
- The error hook goes in once per process. A shared fixture installs it once, with a stand-in for the runtime's handler.
- dyld's callback is installed for a bundle that doesn't exist, so it patches nothing.

**The probe's orchestration.** The orchestration runs against an `@Observable` stand-in for `LanguageModelSession`, with the real Observation, an injected clock and queue, and spies for the connection and the log. The spies record the queue that each call came from. A test suspends the probe's queue to show what happens on the app's thread before the queue runs.

**The embedded library.** `BrimAppTests` reads the library embedded in Brim as a Mach-O file. It checks the library's platform, architecture and oldest system, its one initialiser, that it loads only system libraries, and the symbol table it carries.

**A live run.** Some things only a real app shows: dyld patching the app's images, the trampolines called by Foundation Models, Observation of a real session, and the error hook seeing a real overflow. A live run of `BrimDemo` checks them.

**The golden test.** A golden test checks the probe's measurement of a real session. `scripts/probe-golden.sh` runs one of `BrimDemo`'s scenarios with the probe on a private socket. It compares the run's events with the scenario's golden file. A test also checks each golden file offline, against the raw capture it was recorded from. The [testing guide](https://github.com/nodediggity/brim/blob/main/docs/development/testing.md) says how to run and record the golden test, and `BrimProbeCore`'s catalogue says what it compares.

**The smoke test.** `scripts/probe-smoke.sh` launches `BrimDemo` with the probe on a simulator, without a request. It checks that the probe hooks its runtime, so it runs without the model. CI runs it on each iOS 27 runtime that its machines have. `scripts/probe-smoke-mac.sh` does the same for the macOS probe, with `BrimDemo` running on the Mac.

**The sanitizers.** `scripts/sanitize-with-probe.sh` runs a scenario with the probe under Thread Sanitizer and the Main Thread Checker. It's run by hand before a change to the probe is merged.

**Tracking.** ``Tracking`` is tested with its ports doubled, so its rules are checked together: the restore before the sources, retention on the tick, and the names' cut-off.

**The app.** The app delegate is tested on stubbed stores and sources. The popover is tested through its composer, from a click to what the views show.

**VoiceOver.** What VoiceOver reads is tested through the accessibility API, as an assistive app reads it. `spokenElements(in:)` hosts a view in a window that's ordered in but unseen, and reads the window's tree through the accessibility API. A view's own accessibility methods aren't enough, because AppKit serves a control through its cell, and drops an element that nothing keeps.

### Snapshots

The views are snapshot-tested in light and dark appearances, and the menu bar's glyph is snapshot-tested in every style. The app runs sandboxed, so its tests can't write to the source tree. Stored snapshots are read from the test bundle, which carries `BrimAppTests/snapshots`. When a snapshot doesn't match, or when a test records one, the new image is attached to the test's result, to be saved into that folder.

Snapshots draw views without their layers. Anything that a snapshot must show, such as a rounded background, is therefore drawn in `draw(_:)`.

A view drawn without a window takes the main display's scale, and no public API sets that scale. The view snapshots are made at 2×, so they need a 2× main display. They're in their own test plan, `Snapshots`. `scripts/view-snapshots.sh` runs that plan on a 2× display, and otherwise reports it as not run. On another display, each snapshot test skips, and says so. CI makes a 2× virtual display the main one first.

A snapshot matches when each colour channel is within one level of the stored one, because GPUs round a few pixels differently. Views are drawn with overlay scroll bars. A Mac without a trackpad always shows its scroll bars, and they would take room from the content. The glyph's snapshots are drawn as images, and run on any display.

### The display

The idle animations run only while their window is on screen. Their tests therefore host the views in a `ShownTestWindow`, which tells its views that it's on screen without ever being ordered in. The tests run whether or not the display is awake, and nothing appears.

The VoiceOver tests are different. The accessibility API lists a window only while the display is awake, so they fail when it sleeps, and their failure says so. Keep the display awake for a full run, for example with `caffeinate -d`.

A test never depends on the Mac's own Reduce Motion or screen size. GitHub's machines, which run Brim's CI, start with Reduce Motion on, and have a 1024 × 768 screen.

- A test that expects something to animate gives it a motion player with Reduce Motion off.
- The idle animations read the setting from the system in their views. Their tests therefore skip, and say so, when Reduce Motion is on.
- A test that places a window gives the window a frame that fits a 1024 × 768 screen, because AppKit moves a window that doesn't fit.
