import BrimProbeCore
import BrimProbeHooks

/// Routes the app's calls to the hooked functions through the trampolines.
struct RebindingHooks: ProbeHooks {
    var slotCount: Int { Int(BRIM_PROBE_SLOTS) }

    func rebind(_ symbols: [ProbeSymbolTable.Symbol], inImagesUnder bundlePath: String) -> [ProbeRebinding] {
        let rebinder = brim_probe_process_rebinder()
        let hooked = symbols.enumerated().map { slot, symbol in
            brim_probe_hook(rebinder, symbol.mangled, slot, symbol.canThrow ? 1 : 0)
        }
        let installed = brim_probe_install(bundlePath) == 0
        return hooked.enumerated().map { slot, result -> ProbeRebinding in
            switch result {
            case 0: installed ? .patched(pointers: brim_probe_patched(rebinder, slot)) : .refused
            case -2: .notFound
            default: .refused
            }
        }
    }

    func installThrowHook() -> Bool {
        brim_probe_install_throw_hook(brim_probe_swift_throw_hook()) == 0
    }
}
