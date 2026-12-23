# Privacy

Brim measures token counts and timings, not what you or your app write, and everything it records stays on your Mac.

## What Brim reads

While it runs, Brim reads Foundation Models' lines from the logs of the booted iOS simulators on your Mac, and the events of apps you relaunch with its probe. The [`brim` command](command-line.md) also reads those lines from your Mac's own log, for Mac apps, leaving out macOS's own apps and services. It never reads anything from physical devices.

## Prompt and response text

Off by default. With **Capture prompt and response text** on in **Settings › Privacy & data**, apps you relaunch with the probe also send each prompt and response, so you can read them in the Inspector. Turning it off deletes captured text, including from history. An exported session includes it only if you tick **Include captured text**. The [`brim` command](command-line.md) captures and prints it only with `--include-text`, and stores nothing itself.

## What Brim stores, and for how long

Brim keeps the events it reads in a database in its own folder, inside its App Sandbox container. **Settings › Privacy & data** shows where, and keeps them for 7 days by default, for between 1 and 90 days. **Delete all data…** deletes every stored event at once. Session names and settings are kept separately, in Brim's preferences. Brim 0.9.1 and earlier kept all of this in a folder under another name, `sh.brim.app`. A newer Brim copies it over on its first launch, and leaves that folder as it was.

## What leaves your Mac

Nothing. Brim makes no network connections at all: no update checks, no crash reports, no analytics. The app's sandbox doesn't let it reach the network. The `brim` command runs outside the sandbox, but makes no connections either. Both are open source, so you can check.
