# Continuous integration

Every pull request, and every push to `main`, runs `.github/workflows/ci.yml`. Three of its jobs run on GitHub's `xcode-27` machines (macOS 27, Apple silicon), and the rest on Linux:

| Job | What it checks |
|---|---|
| Versions | Says which Xcode and iOS runtime the jobs use: the machine's default Xcode and its newest runtime. Runs on Linux; only the nightly asks a Mac for its full list. |
| Build and test | `CI_macOS` builds and its default test plan passes, with warnings as errors, with the machine's default Xcode. When a test fails, the result bundle is kept as the run's artifact. |
| Probe on the newest iOS | On the newest iOS 27 runtime the machine has (the nightly tries each from 27.1), the probe loads into `BrimDemo`, connects and hooks the runtime (`scripts/probe-smoke.sh`). On a major newer than its symbol table, the probe turning itself off and saying so passes. |
| Checks | The short checks, as steps on one machine. Each runs even when one before it failed, and the job fails if any did. |
| Scripts | ShellCheck passes on `scripts/`. Runs on Linux. |
| test | Every job above passed. It's the check a pull request needs. |
| Pages | On `main`, once `test` passed and the repository is public, publishes the site the Docs step built to GitHub Pages. Skipped otherwise; not part of `test`. |

The Checks job's steps, in order:

| Step | What it checks |
|---|---|
| Format | Every Swift file is formatted, by the machine's swift-format (`scripts/format.sh --check`). |
| Docs | The DocC catalogues build with warnings as errors, as one site (`scripts/docs-site.sh`), kept as the run's Pages artifact when they do. |
| Entitlements | Brim, built for release, is signed with exactly the entitlements it ships with (`scripts/check-entitlements.sh`). |
| Model integration | The golden runs match, each tried twice at most, when the machine can run the model (`scripts/model-integration.sh`). On a machine that can't, it passes and says it didn't run them, and why. |
| View snapshots | The `Snapshots` plan passes on a 2× display. GitHub's machines have only a 1× one, so the step before it makes a 2× virtual display the main one (`scripts/virtual-display.sh`); it goes last for that reason. On a machine without a 2× display, `scripts/view-snapshots.sh` passes and says it didn't run them, in the run's summary and as a notice. When a snapshot fails, the result bundle is kept as the run's artifact. |

When GitHub finds no machine for a job within 15 minutes, it cancels the job with "not acquired by Runner", and `test` fails for want of it. `.github/workflows/retry.yml` then reruns the failed jobs, up to three attempts in all, when that is the only reason a CI or nightly run failed (`scripts/retry-cancelled.sh`); a run with any other failure is left for you. Otherwise, use Re-run failed jobs on the run's page.

A pull request also runs `.github/workflows/pull-request.yml`, whose Title check holds its title to [the guide](../../CONTRIBUTING.md#pull-requests-and-issues). It runs again when the title is edited.

GitHub's machines are virtual Macs, which can't run the model, so on GitHub the Model integration step always says it was not run, and the golden runs are made on a Mac: run `scripts/model-integration.sh` before merging a change to the probe. A Mac with Apple Intelligence, added as a runner, could run them, with Model integration moved back into a job of its own on that runner. The live runs, with Brim's window, stay by hand.

GitHub's machines have a 1024 × 768 screen at 1×, with no 2× mode, which is why Checks makes its own display before View snapshots. `scripts/virtual-display.sh` uses `CGVirtualDisplay`, a private API, only in CI; Brim doesn't use it. Don't run it on your own Mac, where the virtual display would become your main display. A snapshot matches when each colour channel is within one level of the stored one, as the virtual display's GPU rounds a few pixels differently, and views are drawn with overlay scroll bars, whatever the Mac's setting.

The machines also start with Reduce Motion on, so Build and test turns it off first, for the idle animations, which skip with it on. A run's log says, under Display, the screen and Reduce Motion it ran with.

## Nightly

`.github/workflows/nightly.yml` runs the same jobs on the newest image, with Versions on a Mac to list every Xcode it has, and builds and tests with each, not only the default, and the probe on every iOS runtime from 27.1, two at a time, so a new Xcode, iOS runtime or macOS update on GitHub's machines shows here before a pull request meets it. It also checks GitHub's list of images (`scripts/check-xcode-images.sh`) and fails when there's an Xcode image newer than the one it runs on: add that image to its `image` list, where it runs beside the current one. It runs daily, and by hand from the Actions tab. A failing run opens an issue labelled `nightly`, or comments on the one that's open, and the next passing run closes it (`scripts/report-nightly.sh`).

A new iOS can change Foundation Models' log lines or the model's behaviour, which nothing on GitHub's machines can see. Run `scripts/model-integration.sh` on a Mac with each new iOS and Xcode.

## Releases

`.github/workflows/release.yml` releases Brim when a `v<version>` tag is pushed; see [Releasing](releasing.md).

