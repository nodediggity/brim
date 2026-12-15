import BrimProbeCore
import FoundationModels
import Synchronization

/// A model whose context size is each of `sizes` in turn, then the last, 0 before any, and which counts with `counts`, keeping
/// what it was asked to count and how many counts ran at once.
final class FakeModel: ProbeModel {
    private let state = Mutex<(sizes: [Int], reads: [String], whileReading: (@Sendable () -> Void)?)>(([], [], nil))

    var sizes: [Int] {
        get { state.withLock { $0.sizes } }
        set { state.withLock { $0.sizes = newValue } }
    }
    var whileReadingContextSize: (@Sendable () -> Void)? {
        get { state.withLock { $0.whileReading } }
        set { state.withLock { $0.whileReading = newValue } }
    }
    var contextSizeReadQueues: [String] { state.withLock { $0.reads } }
    let countsTokens: Bool
    private let counts: @Sendable ([Transcript.Entry]) throws -> Int
    private let counting = Mutex<(asked: [[Transcript.Entry]], running: Int, mostAtOnce: Int)>(([], 0, 0))

    init(countsTokens: Bool = true, counts: @escaping @Sendable ([Transcript.Entry]) throws -> Int = { _ in 0 }) {
        self.countsTokens = countsTokens
        self.counts = counts
    }

    var countsAsked: [[Transcript.Entry]] { counting.withLock { $0.asked } }
    var mostCountsAtOnce: Int { counting.withLock { $0.mostAtOnce } }

    func tokenCount(for entries: [Transcript.Entry]) async throws -> Int {
        counting.withLock {
            $0.asked.append(entries)
            $0.running += 1
            $0.mostAtOnce = max($0.mostAtOnce, $0.running)
        }
        try? await Task.sleep(for: .milliseconds(2))
        counting.withLock { $0.running -= 1 }
        return try counts(entries)
    }

    var contextSize: Int {
        let queue = currentQueueLabel()
        let whileReading = state.withLock {
            $0.reads.append(queue)
            return $0.whileReading
        }
        whileReading?()
        return state.withLock { $0.sizes.count > 1 ? $0.sizes.removeFirst() : $0.sizes.first ?? 0 }
    }
}
