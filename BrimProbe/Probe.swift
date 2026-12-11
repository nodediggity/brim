import BrimProbeCore
import BrimProbeHooks
import Foundation

/// Starts the probe in the app it was injected into.
@_cdecl("brim_probe_start")
func brimProbeStart() {
    let environment = ProcessInfo.processInfo.environment
    let version = ProcessInfo.processInfo.operatingSystemVersion
    let status = ProbeStartup.start(
        environment: environment,
        systemVersion: "\(version.majorVersion).\(version.minorVersion)",
        symbolTable: embeddedSymbolTable,
        bundlePath: Bundle.main.bundlePath,
        hooks: RebindingHooks()
    )
    let origin = ProbeEvent.Origin(
        udid: environment["SIMULATOR_UDID"],
        pid: Int(ProcessInfo.processInfo.processIdentifier),
        bundleID: Bundle.main.bundleIdentifier,
        process: ProcessInfo.processInfo.processName
    )
    probe = Probe(environment: environment, origin: origin)
    probe?.start(status)
}

/// Kept for the life of the app.
nonisolated(unsafe) private var probe: Probe?
