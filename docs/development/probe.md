# The probe

## Running an app with the probe

```sh
scripts/launch-with-probe.sh <bundle-id> [udid|booted] [-- app arguments…]
```

The script builds the probe's library if it needs to. Then it launches the installed app on a booted simulator, with the probe injected for that launch only. With Brim running, the app's sessions appear in Brim. The script's usage lists its options.

Set `BRIM_CAPTURE_TEXT=1` to have the probe send each request's prompt and response. Brim shows and stores them only while its capture setting is on.

You can also relaunch an app that's already running from Brim's popover. Use the button on its app card, or **Relaunch \<app\> with Probe** in a session's ⋯ menu. Brim passes its capture setting as it is at that moment.

Brim can relaunch only simulator apps. It can't pass the app's launch arguments, because the sandbox can't read them. Launch an app that needs its arguments with the script, or from its scheme. *Relaunching with the probe and capturing text*, in `BrimCore`'s catalogue, describes the relaunch and the capture in full.

## Supporting a new runtime

The probe rebinds `LanguageModelSession`'s initialisers by their mangled names. `BrimProbe/SymbolTable.json` lists them for each runtime.

1. Run `scripts/dump-fm-symbols.sh`. It writes Foundation Models' exported symbols, raw and demangled, to `traces/`. It reads them from the Simulator SDK, and from each installed simulator runtime that has the framework as its own file.
2. Add the runtime's entry to the table. Give each initialiser's mangled name, and say whether it throws, whether it's generic and whether it's hooked.
3. Extend `ShippedSymbolTableTests` so that the new entry is selected.
4. Run `scripts/probe-smoke.sh <udid>` on a simulator with that runtime, to check that the probe hooks it. CI does the same on each iOS 27 runtime its machines have. For a new macOS, run `scripts/probe-smoke-mac.sh` on a Mac with it.
5. Record the [golden runs](testing.md#the-golden-runs) on the new runtime.

A new major version needs more. Before the probe's guard lets it run there, check the trampolines and the error hook with a live run of `BrimDemo`. `BrimProbeCore`'s catalogue explains why.
