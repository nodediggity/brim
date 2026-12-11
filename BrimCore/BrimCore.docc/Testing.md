# Testing

How Brim is tested, and the idioms the tests share.

## Overview

Brim is built test first. Every behaviour starts as a failing test, and every commit leaves the whole suite green with no warnings; warnings are errors in every target.

- **`BrimCoreTests`** tests the core with XCTest. It's black-box: it imports `BrimCore` without `@testable`, so it tests only what the app can use.
- **`BrimProbeCoreTests`** tests the probe's framework with XCTest, black-box too. It alone links both frameworks, for the contract test: each of the probe's payloads encodes byte for byte as `BrimCore` encodes the same event, and decodes to it.
- **`BrimAppTests`** tests the app: its composition, its AppKit views, the popover end to end, and snapshots. It uses XCTest and Swift Testing.

Run them all with the `CI_macOS` scheme, as `CONTRIBUTING.md` shows.

### The idioms

- **`makeSUT`.** Each test case builds its system under test, and the doubles it needs, in one `makeSUT(file:line:)`, so a test reads as what it checks.
- **Leak tracking.** `trackForMemoryLeaks` fails a test when an object it built outlives it, so retain cycles in closures show at once.
- **Spies and stubs.** A spy records the messages it receives, and a stub answers with what the test set. Neither carries logic.
- **Specs for ports.** What every ``EventStore`` must do is one spec, run against each implementation, so a new store is held to the same contract.
- **Fixed inputs.** Clocks are injected and moved by the test, and so are the locale and the calendar, so a test never depends on the machine's time, language or time zone.
- **One behaviour, one test.** A test name says what happens, and when a test is written for an existing behaviour, breaking that behaviour in the code makes sure the test fails for the right reason.

### Fixtures

- **Real captures.** The log and probe fixtures were recorded from `SignalSample`, the app `BrimDemo` was carried over from, running its scenarios: logs on iOS 26.5 and 27.1, and the probe's events and what Instruments recorded on 27.1. So the parser is tested against what the system actually writes.
- **The stored form.** One stored line per payload is pinned, so a change to what the history writes or reads fails a test. Such a change needs a migration.
- **Localisation.** Each string catalog is checked so that every key in one language exists in every other, plain or plural, ready for a second language.

### Integration

- The Core Data history is tested on a real store, saving in one history and restoring in another.
- ``ProbeServer`` is tested on real sockets, under `/tmp` so their paths stay short, with real clients writing to them. To show nothing more came of a probe once the server has closed it or answered it, a test sends an event on a new connection, which must be the next the server yields, since it reads its connections in turn; only where that can't work does a test wait a moment instead.
- The probe's client is tested on real sockets too, against a listener the tests control: one that isn't there yet, never accepts, accepts late or closes, with retries a few milliseconds apart.
- ``Tracking`` is tested with its ports doubled, so its rules (the restore before the sources, retention on the tick, the names cutoff) are checked together.
- The app delegate is tested on stubbed stores and sources, and the popover through its composer, from a click to what the views show.

### Snapshots

The views are snapshot-tested in light and dark appearances, and the menu bar's glyph in every style. The app runs sandboxed, so its tests can't write to the source tree. Stored snapshots are read from the test bundle, which carries `BrimAppTests/snapshots`. When a snapshot doesn't match, or when a test records one, the new image is attached to the test's result, to be saved into that folder.

Snapshots draw views without their layers, so anything a snapshot must show, such as a rounded background, is drawn in `draw(_:)`.
