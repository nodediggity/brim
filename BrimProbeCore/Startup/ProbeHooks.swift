/// What the probe patches in the process it was injected into.
public protocol ProbeHooks {
    /// How many symbols `rebind` can take: one trampoline each.
    var slotCount: Int { get }

    /// Rebinds the app's imports of `symbols`, one trampoline each in order, in the images under `bundlePath`.
    /// Returns what became of each symbol, in the same order.
    func rebind(_ symbols: [ProbeSymbolTable.Symbol], inImagesUnder bundlePath: String) -> [ProbeRebinding]

    /// Installs the Swift error hook; false when the runtime has none the probe can use.
    func installThrowHook() -> Bool
}

/// What became of one symbol the probe rebound.
public enum ProbeRebinding: Equatable, Sendable {
    /// The runtime doesn't export it.
    case notFound
    /// The probe couldn't take it on: its slot was taken, or the hooks were already installed.
    case refused
    /// The pointers to it in the app's images now lead to its trampoline.
    case patched(pointers: Int)

    var pointers: Int {
        if case .patched(let pointers) = self { pointers } else { 0 }
    }
}
