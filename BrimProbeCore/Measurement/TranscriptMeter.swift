import Foundation
import FoundationModels

/// Measures a session's transcript after each request, where the system gives no usage, so its requests still have a number.
///
/// Used on the probe's queue, where it reports.
public final class TranscriptMeter: @unchecked Sendable {
    public typealias Report = (_ session: String, _ tokens: Int, _ entries: Int) -> Void

    /// A failed request leaves the transcript as it was, so it isn't measured again.
    private struct Fingerprint: Hashable {
        var entries: Int
        var lastEntryID: String?
    }

    /// The transcript as a request left it, with its session held weakly to see whether it's responding again.
    private struct Snapshot {
        weak var session: (any ProbeSession)?
        var transcript: Transcript
        var request: String
    }

    private let queue: DispatchQueue
    private let transcriptQueue: DispatchQueue
    private let chain: CountingChain
    private let model: any ProbeModel
    private let clock: @Sendable () -> Date
    private let log: any ProbeLog
    private let report: Report
    private var jobs = MeasurementQueue<String, Snapshot, Fingerprint>()

    public init(
        queue: DispatchQueue, transcriptQueue: DispatchQueue, chain: CountingChain, model: any ProbeModel, clock: @escaping @Sendable () -> Date,
        log: any ProbeLog, report: @escaping Report
    ) {
        self.queue = queue
        self.transcriptQueue = transcriptQueue
        self.chain = chain
        self.model = model
        self.clock = clock
        self.log = log
        self.report = report
    }

    /// Measures the transcript `request` of session `id` left.
    public func requestEnded(_ id: String, session: any ProbeSession, request: String) {
        nonisolated(unsafe) let session = session
        // Reading it holds the session, so its end comes after.
        transcriptQueue.async { [self] in
            let transcript = session.transcript
            queue.async { [self] in
                let snapshot = Snapshot(session: session, transcript: transcript, request: request)
                let fingerprint = Fingerprint(entries: transcript.count, lastEntryID: transcript.last?.id)
                guard let job = jobs.submit(id, item: snapshot, fingerprint: fingerprint) else {
                    log.debug("\(request) transcript queued or unchanged (\(jobs.waitingCount) waiting)")
                    return
                }
                start(job)
            }
        }
    }

    /// Forgets session `id` once what's running or waiting for it is measured.
    public func sessionEnded(_ id: String) {
        jobs.forget(id)
    }

    private func start(_ job: MeasurementQueue<String, Snapshot, Fingerprint>.Job) {
        let (id, request, transcript) = (job.key, job.item.request, job.item.transcript)
        // A request that started since is measured when it ends.
        guard job.item.session?.isResponding != true else {
            log.notice("\(request) measurement skipped: the session is responding again")
            if let next = jobs.finish(measured: false) { start(next) }
            return
        }
        chain.run { [self] in
            let began = clock()
            let tokens: Int?
            do {
                tokens = try await model.tokenCount(for: Array(transcript))
            } catch {
                tokens = nil
                queue.async { [log] in log.error("\(request) tokenCount failed: \(error)") }
            }
            let took = clock().timeIntervalSince(began)
            queue.async { [self] in
                if let tokens {
                    log.notice("\(request) tokenCount(transcript)=\(tokens) entries=\(transcript.count) took \(String(format: "%.1f", took))s")
                    report(id, tokens, transcript.count)
                }
                if let next = jobs.finish(measured: tokens != nil) { start(next) }
            }
        }
    }
}
