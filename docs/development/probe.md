# The probe

## Running an app with the probe

```sh
scripts/launch-with-probe.sh <bundle-id> [udid|booted] [-- app arguments…]
```

It builds the probe's library if needed and launches the installed app on a booted simulator with the probe injected, for that launch only. With Brim running, its sessions appear there; the script's usage lists its options. Set `BRIM_CAPTURE_TEXT=1` to have the probe send each request's prompt and response; Brim shows and stores them only while its capture setting is on.

An app already running can be relaunched with the probe from Brim's popover instead: the button on its app card, or Relaunch \<app\> with Probe in a session's ⋯ menu. Brim passes its capture setting as it is then. It can't pass the app's launch arguments, as the sandbox can't read them, so an app that needs them is launched with the script or from its scheme. Only simulator apps can be relaunched. `BrimCore`'s catalogue describes the relaunch and the capture in full, in *Relaunching with the probe and capturing text*.

## Supporting a new runtime

The probe rebinds `LanguageModelSession`'s initialisers by their mangled names, listed per runtime in `BrimProbe/SymbolTable.json`.

1. Run `scripts/dump-fm-symbols.sh`. It writes Foundation Models' exported symbols, raw and demangled, to `traces/`: from each installed simulator runtime that has the framework as its own file, and from the Simulator SDK.
2. Add the runtime's entry to the table, with each initialiser's mangled name, whether it throws, whether it's generic, and whether it's hooked.
3. Extend `ShippedSymbolTableTests` so the new entry is selected.
4. Check the probe hooks it with `scripts/probe-smoke.sh <udid>`, on a simulator of that runtime; CI does the same on each iOS 27 runtime its machines have.
5. Record the golden runs on the new runtime.

A new major version also needs the trampolines and the error hook checked on it, with a live run of `BrimDemo`, before the probe's guard lets it run there. `BrimProbeCore`'s catalogue explains why.
