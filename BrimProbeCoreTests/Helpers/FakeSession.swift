import BrimProbeCore
import FoundationModels
import Observation
import Synchronization

/// A session whose transcript and usage the test sets, recording the queue of each read.
@Observable
final class FakeSession: ProbeSession, @unchecked Sendable {
    var isResponding = false
    @ObservationIgnored private let state = Mutex<(transcript: Transcript, reads: [String], whileReading: (@Sendable () -> Void)?)>(
        (Transcript(), [], nil))
    @ObservationIgnored private let usage = Mutex<(soFar: UsageLedger.Cumulative?, reads: [String], whileReading: (@Sendable () -> Void)?)>(
        (nil, [], nil))

    var transcript: Transcript {
        get {
            let queue = currentQueueLabel()
            let whileReading = state.withLock {
                $0.reads.append(queue)
                return $0.whileReading
            }
            whileReading?()
            return state.withLock { $0.transcript }
        }
        set { state.withLock { $0.transcript = newValue } }
    }

    var transcriptReadQueues: [String] { state.withLock { $0.reads } }

    /// Runs as the transcript is read, before it's returned.
    var whileReadingTranscript: (@Sendable () -> Void)? {
        get { state.withLock { $0.whileReading } }
        set { state.withLock { $0.whileReading = newValue } }
    }

    var usageSoFar: UsageLedger.Cumulative? {
        get {
            let queue = currentQueueLabel()
            let whileReading = usage.withLock {
                $0.reads.append(queue)
                return $0.whileReading
            }
            whileReading?()
            return usage.withLock { $0.soFar }
        }
        set { usage.withLock { $0.soFar = newValue } }
    }

    /// Runs as usage is read, before it's returned.
    var whileReadingUsage: (@Sendable () -> Void)? {
        get { usage.withLock { $0.whileReading } }
        set { usage.withLock { $0.whileReading = newValue } }
    }

    var usageReadQueues: [String] { usage.withLock { $0.reads } }
}
