import Foundation
import os

/// Times the probe's work on the app's threads.
public protocol ProbeStopwatch: Sendable {
    /// Runs `work` on the calling thread, giving how long it took in wall time and in that thread's CPU time, in milliseconds.
    func time(_ section: String, _ work: () -> Void) -> (wall: Double, cpu: Double)
}

/// Times each section with the system's clocks, inside a signpost interval for Instruments.
public struct SignpostStopwatch: ProbeStopwatch {
    private let signposter = OSSignposter(subsystem: "bar.brim.probe", category: .pointsOfInterest)

    public init() {}

    public func time(_ section: String, _ work: () -> Void) -> (wall: Double, cpu: Double) {
        let interval = signposter.beginInterval("app thread", "\(section, privacy: .public)")
        let wallStart = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let cpuStart = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        work()
        let cpu = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - cpuStart
        let wall = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - wallStart
        signposter.endInterval("app thread", interval)
        return (Double(wall) / 1_000_000, Double(cpu) / 1_000_000)
    }
}
