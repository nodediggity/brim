import BrimProbeCore
import BrimProbeHooks
import Foundation
import FoundationModels

/// Starts the probe in the app it was injected into.
@_cdecl("brim_probe_start")
func brimProbeStart() {
    brim_probe_set_create_callback(sessionCreated)
    brim_probe_set_throw_callback(errorThrown)
    let environment = ProcessInfo.processInfo.environment
    let version = ProcessInfo.processInfo.operatingSystemVersion
    let status = ProbeStartup.start(
        environment: environment,
        platform: platform,
        systemVersion: "\(version.majorVersion).\(version.minorVersion)",
        symbolTable: embeddedSymbolTable,
        bundlePath: Bundle.main.bundlePath,
        hooks: RebindingHooks(),
        log: SystemProbeLog()
    )
    let origin = ProbeEvent.Origin(
        udid: environment["SIMULATOR_UDID"],
        pid: Int(ProcessInfo.processInfo.processIdentifier),
        bundleID: Bundle.main.bundleIdentifier,
        process: ProcessInfo.processInfo.processName
    )
    probe = Probe(environment: environment, origin: origin, model: SystemProbeModel())
    probe?.start(status)
}

#if os(macOS)
    private let platform = ProbePlatform.macOS
#else
    private let platform = ProbePlatform.iOS
#endif

/// Kept for the life of the app; set before the app's own code runs.
nonisolated(unsafe) private var probe: Probe?

/// Called by a trampoline with the session an initialiser returned, which the caller owns.
private let sessionCreated: brim_probe_create_callback = { object, slot in
    guard let object else { return }
    probe?.register(Unmanaged<LanguageModelSession>.fromOpaque(object).takeUnretainedValue(), slot: slot)
}

/// Called by the error hook on every throw, so it hands off only Foundation Models' overflows.
private let errorThrown: brim_probe_throw_callback = { error in
    guard let error, let overflow = OverflowRecogniser.overflow(inErrorBox: error, at: Date()) else { return }
    probe?.sawOverflow(overflow)
}
