import Foundation
import FoundationModels

/// Counts what a request that called a tool left its session holding, as the system reports the usage of each time the
/// model ran summed.
///
/// Used on the probe's queue, where it reports.
public final class ToolLoopMeter: Sendable {
    public typealias Report = @Sendable (ProbeEvent.Usage) -> Void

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

    /// Counts `held` as the total and `finalResponses` as the output, reporting the system's `summed` usage as estimated if
    /// either count fails.
    public func count(
        _ request: String, held: [Transcript.Entry], finalResponses: [Transcript.Entry], summed: ProbeEvent.Usage, report: @escaping Report
    ) {
        chain.run { [self] in
            let counted: Result<ProbeEvent.Usage, any Error>
            do {
                let total = try await model.tokenCount(for: held)
                let output = finalResponses.isEmpty ? 0 : try await model.tokenCount(for: finalResponses)
                counted = .success(ProbeEvent.Usage(input: total - output, cached: 0, output: output, total: total, exactness: .counted))
            } catch {
                counted = .failure(error)
            }
            queue.async { [self] in
                switch counted {
                case let .success(usage):
                    log.notice(
                        "\(request) tool loop counted: input=\(usage.input) output=\(usage.output) total=\(usage.total) (sum input=\(summed.input) output=\(summed.output))")
                    report(usage)
                case let .failure(error):
                    log.error("\(request) tool loop count failed: \(error); sending the sum as estimated")
                    var estimated = summed
                    estimated.exactness = .estimated
                    report(estimated)
                }
            }
        }
    }
}
