import Foundation
import FoundationModels

/// Counts what a request that called a tool left its session holding, as the system reports the usage of each time the
/// model ran summed.
///
/// Used on the probe's queue, where it reports.
public final class ToolLoopMeter: Sendable {
    public typealias Report = @Sendable (ProbeEvent.Usage) -> Void

    /// Held weakly, to see whether it's responding again.
    private struct WeakSession: @unchecked Sendable {
        weak var session: (any ProbeSession)?
    }

    private let queue: DispatchQueue
    private let chain: CountingChain
    private let model: any ProbeModel
    private let log: any ProbeLog

    public init(queue: DispatchQueue, chain: CountingChain, model: any ProbeModel, log: any ProbeLog) {
        self.queue = queue
        self.chain = chain
        self.model = model
        self.log = log
    }

    /// Counts what `entries` held as the total, and the same without its final responses as the input. Reports nothing
    /// if a count fails, or if `session` is responding again by the time the count would start, as its model is busy and
    /// the request already went with the system's `summed` usage.
    public func count(
        _ request: String, of entries: TranscriptRequest, session: any ProbeSession, summed: ProbeEvent.Usage, report: @escaping Report
    ) {
        let weak = WeakSession(session: session)
        chain.run { [self] in
            guard weak.session?.isResponding != true else {
                queue.async { [log] in log.notice("\(request) tool loop count skipped: the session is responding again; the sum stays, estimated") }
                return
            }
            let counted: Result<ProbeEvent.Usage, any Error>
            do {
                let total = try await model.tokenCount(for: Array(entries.held))
                let finalResponses = entries.finalResponses
                // Counting what comes before them keeps whatever a count adds of its own in the input.
                let input = finalResponses.isEmpty ? total : min(try await model.tokenCount(for: entries.heldBeforeFinalResponses), total)
                counted = .success(ProbeEvent.Usage(input: input, cached: 0, output: total - input, total: total, exactness: .counted))
            } catch {
                counted = .failure(error)
            }
            queue.async { [self] in
                switch counted {
                case .success(let usage):
                    log.notice(
                        "\(request) tool loop counted: input=\(usage.input) output=\(usage.output) total=\(usage.total) (sum input=\(summed.input) output=\(summed.output))"
                    )
                    report(usage)
                case .failure(let error):
                    log.error("\(request) tool loop count failed: \(error); the sum stays, estimated")
                }
            }
        }
    }
}
