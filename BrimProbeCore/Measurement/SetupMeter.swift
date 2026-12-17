import Foundation
import FoundationModels

/// Measures the fixed part of each session's context: its instructions, its tools and its output format.
///
/// Used on the probe's queue, where it reports.
public final class SetupMeter: @unchecked Sendable {
    public typealias Report = (ProbeEvent.SetupMeasured) -> Void

    /// What's still to be looked for in a session's transcript.
    private struct Pending {
        var instructions = true
        var outputFormat = true
    }

    private let queue: DispatchQueue
    private let transcriptQueue: DispatchQueue
    private let chain: CountingChain
    private let model: any ProbeModel
    private let clock: @Sendable () -> Date
    private let log: any ProbeLog
    private let report: Report
    private var pending: [String: Pending] = [:]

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

    /// Measures what the session's transcript now shows, as a request of session `id` has ended.
    public func requestEnded(_ id: String, session: any ProbeSession) {
        let state = pending[id] ?? Pending()
        guard state.instructions || state.outputFormat else { return }
        pending[id] = state
        nonisolated(unsafe) let session = session
        // The transcript can take seconds to read; reading it holds the session, so its end comes after.
        transcriptQueue.async { [self] in
            let began = clock()
            var instructions: Transcript.Instructions?
            var structured: Transcript.Prompt?
            for entry in session.transcript {
                switch entry {
                case .instructions(let entry) where instructions == nil: instructions = entry
                case .prompt(let entry) where structured == nil && entry.responseFormat != nil: structured = entry
                default: break
                }
            }
            let took = clock().timeIntervalSince(began)
            let found = (instructions, structured)
            queue.async { [self] in
                if took > 0.25 { log.notice("session \(id) transcript read took \(Int((took * 1_000).rounded())) ms") }
                measure(id, instructions: found.0, structured: found.1)
            }
        }
    }

    /// Measures nothing more for session `id`; a count already started still reports.
    public func sessionEnded(_ id: String) {
        pending[id] = nil
    }

    private func measure(_ id: String, instructions found: Transcript.Instructions?, structured: Transcript.Prompt?) {
        guard var state = pending[id] else { return }
        let lookedForInstructions = state.instructions
        let instructions = state.instructions ? found : nil
        state.instructions = false
        let prompt = state.outputFormat ? structured : nil
        if prompt != nil { state.outputFormat = false }
        pending[id] = state
        guard instructions != nil || prompt != nil else {
            // Brim reads it as no instructions or tools, so it stops waiting for their measurement.
            if lookedForInstructions { report(.init(session: id)) }
            return
        }
        chain.run { [self] in
            let began = clock()
            guard let measured = await count(id, instructions: instructions, prompt: prompt) else { return }
            let took = clock().timeIntervalSince(began)
            queue.async { [self] in
                log.notice(
                    "session \(id) setup: instructions=\(measured.instructions ?? -1) tools=\(measured.toolDefinitions ?? -1) (\(measured.toolCount ?? -1)) outputFormat=\(measured.outputFormat ?? -1) took \(String(format: "%.1f", took))s"
                )
                report(measured)
            }
        }
    }

    /// The parts counted, or `nil` when the instructions' count failed, as their absence would read as none.
    private func count(_ id: String, instructions: Transcript.Instructions?, prompt: Transcript.Prompt?) async -> ProbeEvent.SetupMeasured? {
        var measured = ProbeEvent.SetupMeasured(session: id)
        if let instructions {
            var bare = instructions
            bare.toolDefinitions = []
            // Only the instructions' look is lost, so a structured prompt in it is looked for again.
            let lookAgain: @Sendable () -> Void = { [weak self] in
                if prompt != nil { self?.pending[id]?.outputFormat = true }
            }
            guard let withoutTools = await count(.instructions(bare), "instructions", failing: lookAgain) else { return nil }
            measured.instructions = withoutTools
            if !instructions.toolDefinitions.isEmpty {
                measured.toolCount = instructions.toolDefinitions.count
                measured.toolDefinitions = await count(.instructions(instructions), "instructions + tools").map { max(0, $0 - withoutTools) }
            }
        }
        if let prompt {
            var plain = prompt
            plain.responseFormat = nil
            if let withFormat = await count(.prompt(prompt), "prompt + format"), let withoutFormat = await count(.prompt(plain), "prompt") {
                measured.outputFormat = max(0, withFormat - withoutFormat)
            }
        }
        return measured
    }

    /// `failing` runs on the queue before the failure is logged.
    private func count(_ entry: Transcript.Entry, _ what: String, failing: (@Sendable () -> Void)? = nil) async -> Int? {
        do {
            return try await model.tokenCount(for: [entry])
        } catch {
            queue.async { [log] in
                failing?()
                log.error("tokenCount(\(what)) failed: \(error)")
            }
            return nil
        }
    }
}
