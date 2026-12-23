# Continuous integration

Every pull request, and every push to `main`, runs `.github/workflows/ci.yml`. Three of its jobs run on GitHub's `xcode-27` machines (macOS 27, Apple silicon). The rest run on Linux.

| Job | What it checks |
|---|---|
| Versions | Which Xcode and iOS runtime the jobs use: the machine's default Xcode and its newest runtime. It runs on Linux. Only the nightly asks a Mac for the full list. |
| Build and test | `CI_macOS` builds with warnings as errors, and its default test plan passes, with the machine's default Xcode. When a test fails, the result bundle is kept as the run's artifact. |
| Probe on the newest iOS | The probe loads into `BrimDemo`, connects and hooks the runtime (`scripts/probe-smoke.sh`), on the newest iOS 27 runtime the machine has. On a major version newer than its symbol table, the job passes if the probe turns itself off and says so. |
| Probe on macOS | The same for the macOS probe, with `BrimDemo` running on the machine itself (`scripts/probe-smoke-mac.sh`). |
| Checks | The short checks, as steps on one machine. Each step runs even when one before it failed, and the job fails if any did. |
| Scripts | ShellCheck passes on `scripts/`, and every relative link in the markdown works (`scripts/check-links.sh`). It runs on Linux. |
| test | Every job above passed. This is the check a pull request needs. |
| Pages | Publishes the site the Docs step built to GitHub Pages, on `main` once `test` has passed. It's skipped otherwise, and isn't part of `test`. |

The Checks job runs these steps, in order:

| Step | What it checks |
|---|---|
| Format | Every Swift file is formatted, by the machine's swift-format (`scripts/format.sh --check`). |
| Docs | The website and the DocC catalogues build as one site, the catalogues with warnings as errors (`scripts/site.sh`). The site is kept as the run's Pages artifact. |
| Entitlements | Brim, built for release, is signed with exactly the entitlements it ships with (`scripts/check-entitlements.sh`). |
| Model integration | The golden runs match, each tried twice at most (`scripts/model-integration.sh`). On a machine that can't run the model, the step passes and says it didn't run them, and why. |
| View snapshots | The `Snapshots` plan passes on a 2× display. The step before it makes one (see [GitHub's machines](#githubs-machines)), so it goes last. On a machine without a 2× display, `scripts/view-snapshots.sh` passes and says it didn't run them, in the run's summary and as a notice. When a snapshot fails, the result bundle is kept as the run's artifact. |

A pull request also runs `.github/workflows/pull-request.yml`. Its Title check holds the title to [the guide](../../CONTRIBUTING.md#pull-requests-and-issues), and runs again when the title is edited.

## When GitHub has no machine

When GitHub finds no machine for a job within 15 minutes, it cancels the job with "not acquired by Runner", and `test` fails without it. If that's the only reason a CI or nightly run failed, `.github/workflows/retry.yml` reruns the failed jobs, up to three attempts in all (`scripts/retry-cancelled.sh`). A run with any other failure is left for you. Use **Re-run failed jobs** on the run's page.

## GitHub's machines

GitHub's machines are virtual Macs, and they can't run the model. On GitHub, the Model integration step always says it was not run, so make the golden runs on a Mac: run `scripts/model-integration.sh` before you merge a change to the probe. A Mac with Apple Intelligence, added as a runner, could run them in a job of its own. The live runs, with Brim's window, stay by hand.

The machines have a 1024 × 768 screen at 1×, with no 2× mode. That's why Checks makes its own display before View snapshots. `scripts/virtual-display.sh` uses `CGVirtualDisplay`, a private API, only in CI. Brim itself doesn't use it. Don't run it on your own Mac, where the virtual display would become your main display.

The virtual display's GPU rounds a few pixels differently, so a snapshot matches when each colour channel is within one level of the stored one. Views are drawn with overlay scroll bars, whatever the Mac's setting.

The machines also start with Reduce Motion on. The idle animations' tests skip when it's on, so Build and test turns it off first. Under Display, a run's log shows the screen and the Reduce Motion setting it ran with.

## The nightly

`.github/workflows/nightly.yml` runs every day, and you can run it from the Actions tab. It catches a new Xcode, iOS runtime or macOS update on GitHub's machines before a pull request meets it. It runs the same jobs as CI on the newest image, with these differences:

- Versions runs on a Mac, to list every Xcode the image has.
- Build and test runs with each of those Xcodes, not only the default.
- The probe is checked on every iOS runtime from 27.1, two at a time.
- `scripts/check-xcode-images.sh` fails when GitHub has an Xcode image newer than the one the nightly runs on. Add that image to the workflow's `image` list, and it runs beside the current one.

A failing run opens an issue labelled `nightly`, or comments on the open one. The next passing run closes it (`scripts/report-nightly.sh`).

A new iOS can change Foundation Models' log lines or the model's behaviour, and nothing on GitHub's machines can see that. Run `scripts/model-integration.sh` on a Mac with each new iOS and Xcode.

## The published site

The Pages job publishes [brim.bar](https://brim.bar). The website is the static pages in `site/`: plain HTML and one stylesheet, with no build step and nothing loaded from other sites. Its pictures come from `docs/images`, so `scripts/doc-images.sh` updates them too. The DocC catalogues are published under [brim.bar/reference](https://brim.bar/reference/). To see the site as it's published:

```sh
scripts/site.sh .build/pages
python3 -m http.server --directory .build/pages 8000   # then open http://localhost:8000/
```

Keep the website's claims in step with the app and the README: its requirements, install commands, settings and privacy promises. A test checks that every local link on its pages works.

## Releases

`.github/workflows/release.yml` releases Brim when a `v<version>` tag is pushed. See [Releasing](releasing.md).
