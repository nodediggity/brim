import Foundation

/// What each meter measures with: the probe's queue it reports on, the queue it reads transcripts on, the chain that runs
/// one count at a time, the model, the clock and the log.
public struct MeterContext: Sendable {
    let queue: DispatchQueue
    let transcriptQueue: DispatchQueue
    let chain: CountingChain
    let model: any ProbeModel
    let clock: @Sendable () -> Date
    let log: any ProbeLog

    public init(
        queue: DispatchQueue, transcriptQueue: DispatchQueue, chain: CountingChain, model: any ProbeModel, clock: @escaping @Sendable () -> Date,
        log: any ProbeLog
    ) {
        self.queue = queue
        self.transcriptQueue = transcriptQueue
        self.chain = chain
        self.model = model
        self.clock = clock
        self.log = log
    }
}
