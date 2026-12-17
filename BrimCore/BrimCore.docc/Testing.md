# Testing

How Brim is tested, and the idioms the tests share.

## Overview

Brim is built test first. Every behaviour starts as a failing test, and every commit leaves the whole suite green with no warnings; warnings are errors in every target.

- **`BrimCoreTests`** tests the core with XCTest. It's black-box: it imports `BrimCore` without `@testable`, so it tests only what the app can use.
- **`BrimProbeCoreTests`** tests the probe's frameworks with XCTest, black-box too. It alone links both `BrimCore` and `BrimProbeCore`, for the contract test: each of the probe's payloads encodes byte for byte as `BrimCore` encodes the same event, and decodes to it.
- **`BrimAppTests`** tests the app: its composition, its AppKit views, the popover end to end, and snapshots. It uses XCTest and Swift Testing.

Run them all with the `CI_macOS` scheme, as `CONTRIBUTING.md` shows.

### The idioms

- **`makeSUT`.** Each test case builds its system under test, and the doubles it needs, in one `makeSUT(file:line:)`, so a test reads as what it checks.
- **Leak tracking.** `trackForMemoryLeaks` fails a test when an object it built outlives it, so retain cycles in closures show at once.
- **Spies and stubs.** A spy records the messages it receives, and a stub answers with what the test set. Neither carries logic.
- **Specs for ports.** What every ``EventStore`` must do is one spec, run against each implementation, so a new store is held to the same contract.
- **Fixed inputs.** Clocks are injected and moved by the test, and so are the locale and the calendar, so a test never depends on the machine's time, language or time zone.
- **One behaviour, one test.** A test name says what happens, and when a test is written for an existing behaviour, breaking that behaviour in the code makes sure the test fails for the right reason.
- **Waits end on their condition.** A test waits for what it expects with `eventually`, which checks every few milliseconds and gives up after 5 s, so a test that passes costs no more than it must and a full run's load doesn't fail it. A wait on a child process allows 10 s. A test that expects nothing to happen says how long it waits, and a test waiting for an animation to end waits for it to say so rather than for its length.

### Fixtures

- **Real captures.** The log and probe fixtures were recorded from `SignalSample`, the app `BrimDemo` was carried over from, running its scenarios: logs on iOS 26.5 and 27.1, and the probe's events and what Instruments recorded on 27.1. So the parser is tested against what the system actually writes. The golden files and their raw captures, in `BrimProbeCoreTests/Golden/Files`, were recorded from `BrimDemo` itself on iOS 27.2.
- **The stored form.** One stored line per payload is pinned, so a change to what the history writes or reads fails a test. Such a change needs a migration.
- **Localisation.** Each string catalog is checked so that every key in one language exists in every other, plain or plural, ready for a second language.

### Integration

- The Core Data history is tested on a real store, saving in one history and restoring in another.
- ``ProbeServer`` is tested on real sockets, under `/tmp` so their paths stay short, with real clients writing to them. To show nothing more came of a probe once the server has closed it or answered it, a test sends an event on a new connection, which must be the next the server yields, since it reads its connections in turn; only where that can't work does a test wait a moment instead.
- The probe's client is tested on real sockets too, against a listener the tests control: one that isn't there yet, never accepts, accepts late or closes, with retries a few milliseconds apart.
- The probe's C and assembly are tested on the Mac, which is arm64 like the Simulator. The rebinder rewrites the test bundle's own imports of `getpgrp` and `getppid` to test functions and puts them back. The trampolines are called through an assembly harness in the test target, as Swift can't set or read the indirect result or Swift's self and error registers. The error hook, which goes in once per process, is installed once by a shared fixture with a stand-in for the runtime's handler; dyld's callback is installed for a bundle that doesn't exist, so it patches nothing.
- The probe's orchestration runs against an `@Observable` stand-in for `LanguageModelSession`, with the real Observation, an injected clock and queue, and spies for the connection and the log, which record the queue each call came from. A test suspends the probe's queue to show what happens on the app's thread before it runs.
- `BrimAppTests` reads the library embedded in Brim as a Mach-O file: its platform, architecture and oldest system, its one initialiser, that it loads only system libraries, and the symbol table it carries.
- What only a real app shows, dyld patching the app's images, the trampolines called by Foundation Models, Observation of a real session and the error hook seeing a real overflow, is checked with a live run of `BrimDemo`.
- The probe's measurement of a real session is checked by a golden test: `scripts/probe-golden.sh` runs one of `BrimDemo`'s scenarios with the probe on a private socket and compares its events with the scenario's golden file, which a test also checks offline against the raw capture it was recorded from. `CONTRIBUTING.md` says how to run and record it, and `BrimProbeCore`'s catalogue what it compares.
- `scripts/probe-smoke.sh` launches `BrimDemo` with the probe on a simulator, without a request, and checks that the probe hooks its runtime, so it runs without the model. CI runs it on each iOS 27 runtime its machines have.
- `scripts/sanitize-with-probe.sh` runs a scenario with the probe under Thread Sanitizer and the Main Thread Checker, by hand before a change to the probe is merged.
- ``Tracking`` is tested with its ports doubled, so its rules (the restore before the sources, retention on the tick, the names cutoff) are checked together.
- The app delegate is tested on stubbed stores and sources, and the popover through its composer, from a click to what the views show.
- What VoiceOver reads is tested through the accessibility API, as an assistive app reads it: `spokenElements(in:)` hosts a view in a window off every screen and reads its tree from another thread. A view's own accessibility methods aren't enough, since AppKit serves a control through its cell and drops an element nothing keeps.

### Snapshots

The views are snapshot-tested in light and dark appearances, and the menu bar's glyph in every style. The app runs sandboxed, so its tests can't write to the source tree. Stored snapshots are read from the test bundle, which carries `BrimAppTests/snapshots`. When a snapshot doesn't match, or when a test records one, the new image is attached to the test's result, to be saved into that folder.

Snapshots draw views without their layers, so anything a snapshot must show, such as a rounded background, is drawn in `draw(_:)`.

A view drawn without a window takes the main display's scale, which no public API sets, so the view snapshots, made at 2×, need a 2× main display. They're in their own test plan, `Snapshots`, which `scripts/view-snapshots.sh` runs on a 2× display and otherwise reports as not run; on another display each skips, saying so. CI makes a 2× virtual display the main one first. A snapshot matches when each colour channel is within one level of the stored one, as GPUs round a few pixels differently, and views are drawn with overlay scroll bars, as a Mac without a trackpad shows them always, taking room from the content. The glyph's snapshots are drawn as images and run on any display.

### The display

A window is on screen only while the display is awake, so the tests of the idle animations, which run only on screen, carry the `.displayAwake` trait: it declares the user active, as `caffeinate -u` does, and skips the test when the display stays asleep, as with the lid closed.

A test never depends on the Mac's own Reduce Motion or screen size, as GitHub's machines, which run Brim's CI, start with Reduce Motion on and have a 1024 × 768 screen. A test that expects something to animate gives it a motion player with Reduce Motion off. The idle animations read the setting from the system in their views, so their tests also carry `.reduceMotionOff`, which skips them when it's on. A test that places a window gives it a frame that fits a 1024 × 768 screen, as AppKit moves a window that doesn't fit.
