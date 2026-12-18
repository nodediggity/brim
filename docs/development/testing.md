# Testing

## Test plans

The `CI_macOS` scheme's tests are split into three test plans, in `TestPlans/`:

- **`CI_macOS`,** the default: every test that runs on any Mac.
- **`Snapshots`:** the view snapshots, which need a 2× main display. `scripts/view-snapshots.sh` runs them, or says they were not run and why.
- **`Golden`:** the golden test, which needs the model and is run by `scripts/probe-golden.sh`.

A test that needs a 2× display, as a view snapshot does, goes in `Snapshots` and is skipped from `CI_macOS`; a test checks they agree.

## The probe's golden test

```sh
scripts/probe-golden.sh [--record] [--stall <ms>] [--capture-text] <udid> <scenario>
```

It runs one of `BrimDemo`'s scenarios on a simulator with the probe, rebuilt first, sending to a private socket rather than to Brim, and compares the events with `BrimProbeCoreTests/Golden/Files/golden-<runtime>-<run>.ndjson`. It exits 1 when they differ, and prints each difference. The model can fail a scenario's request on its own; the script then says the scenario didn't end as expected in `BrimDemo`, compares nothing and exits 1, and the run is simply tried again. It installs `BrimDemo` when the simulator hasn't got it; set `BRIM_DEMO_REINSTALL=1` to install it again. A scenario takes from seconds to a few minutes.

There are golden files for five runs on iOS 27.2: `multi-turn`, `overflow`, `tool-call`, `structured-schema-in-prompt`, and `multi-turn` with `--capture-text`, the run `multi-turn-captured`. Check a change to the probe against each, and `multi-turn` with `--stall 6000` too, which holds the probe's queue 6 s at each request's end. `scripts/model-integration.sh [udid]` runs all of them, trying a failed run once more, on the given simulator or an iPhone on that runtime, a booted one first, and says it didn't run them when this Mac can't run the model.

When the probe's events change on purpose, re-record the runs it affects with `--record`, which writes the golden file and copies the raw capture beside it, as `capture-<runtime>-<run>.ndjson`. Check each new file by reading it, run the scenario again without `--record` to see that it matches, and commit both files. A new runtime gets its own files the same way.

## The sanitizers

```sh
scripts/sanitize-with-probe.sh <udid> <scenario> [app arguments…]
```

It builds `BrimDemo` and the probe with Thread Sanitizer, installs that `BrimDemo`, runs the scenario with the probe and the Main Thread Checker, and prints the number of reports from each, exiting 1 on any. Have Brim running, or `nc -lkU <path>` with `BRIM_SOCKET=<path>`, to take the probe's events. Run it before merging a change to the probe, then put the normal `BrimDemo` back, as with `BRIM_DEMO_REINSTALL=1` on the next golden run.
