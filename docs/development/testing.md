# Testing

## Test plans

The `CI_macOS` scheme's tests are split into four test plans, in `TestPlans/`. `BrimApp`, the scheme for everyday work, has only the default.

| Plan | What it runs |
|---|---|
| `CI_macOS` | The default: every test that runs on any Mac. |
| `Snapshots` | The view snapshots, which need a 2× main display. `scripts/view-snapshots.sh` runs them, or says they weren't run and why. |
| `Golden` | The golden test, which needs the model. `scripts/probe-golden.sh` runs it. |
| `DocImages` | Not a test: it draws the pictures in `docs/images`. `scripts/doc-images.sh` runs it. |

A test that needs a 2× display goes in `Snapshots`, and `CI_macOS` skips it. A test checks that the two plans agree.

## The probe's golden test

```sh
scripts/probe-golden.sh [--record] [--stall <ms>] [--capture-text] <udid> <scenario>
```

The script rebuilds the probe and runs one of `BrimDemo`'s scenarios with it on a simulator. The probe sends its events to a private socket rather than to Brim, and the script compares them with `BrimProbeCoreTests/Golden/Files/golden-<runtime>-<run>.ndjson`. When they differ, it prints each difference and exits 1. A scenario takes from a few seconds to a few minutes.

The model can fail a scenario's request on its own. The script then says the scenario didn't end as expected, compares nothing and exits 1. Run it again.

The script installs `BrimDemo` if the simulator doesn't have it. Set `BRIM_DEMO_REINSTALL=1` to install it again.

### The golden runs

There are golden files for five runs on iOS 27.2:

- `multi-turn`
- `overflow`
- `tool-call`
- `structured-schema-in-prompt`
- `multi-turn-captured`, which is `multi-turn` with `--capture-text`

Check a change to the probe against each of them. Also run `multi-turn` with `--stall 6000`, which holds the probe's queue for 6 seconds at the end of each request.

`scripts/model-integration.sh [udid]` runs all five, and tries a failed run once more. It uses the given simulator, or else an iPhone on that runtime, preferring a booted one. On a Mac that can't run the model, it says it didn't run them.

### Recording

When the probe's events change on purpose, re-record the runs the change affects with `--record`. The script writes the golden file and copies the raw capture beside it, as `capture-<runtime>-<run>.ndjson`. Read each new file to check it. Then run the scenario again without `--record` to see that it matches, and commit both files. A new runtime gets its own files the same way.

## The sanitizers

```sh
scripts/sanitize-with-probe.sh <udid> <scenario> [app arguments…]
```

The script builds `BrimDemo` and the probe with Thread Sanitizer and installs that `BrimDemo`. It runs the scenario with the probe and the Main Thread Checker, prints the number of reports from each, and exits 1 if there are any.

The probe's events need somewhere to go. Have Brim running, or run `nc -lkU <path>` and set `BRIM_SOCKET=<path>`.

Run the sanitizers before you merge a change to the probe. Afterwards, put the normal `BrimDemo` back, for example with `BRIM_DEMO_REINSTALL=1` on the next golden run.

## The doc images

```sh
scripts/doc-images.sh
```

The pictures in `docs/images` are drawn from the app's own views, in light and dark, by `DocImageTests`. The sessions come from `DocSamples`, with apps a reader would recognise, and `DocFrame` puts each view on a backdrop, in a window or below a menu bar. The script runs the `DocImages` plan on a 2× display and saves every picture the tests attach, the website's link preview among them.

Run it after a change to a view the docs show, and commit the pictures with the change.
