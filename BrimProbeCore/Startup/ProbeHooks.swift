/// What the probe patches in the process it was injected into.
public protocol ProbeHooks {
    /// Rebinds the app's imports of `symbols`, one trampoline each in order, in the images under `bundlePath`.
    func rebind(_ symbols: [ProbeSymbolTable.Symbol], inImagesUnder bundlePath: String)
}
