import BrimProbeCore
import Foundation

/// One run's probe events, normalised so two runs of a scenario on the same runtime compare equal.
enum ProbeGolden {
    struct Tolerance {
        /// Absolute slack, in tokens.
        var tokens: Int
        /// Relative slack, as a fraction of the golden value.
        var fraction: Double

        static let standard = Tolerance(tokens: 16, fraction: 0.25)

        func accepts(_ actual: Int, golden: Int) -> Bool {
            abs(actual - golden) <= max(tokens, Int((Double(golden) * fraction).rounded(.up)))
        }
    }

    /// Masks what differs per run, renames sessions and requests in the order they start, and puts the events
    /// in an order that doesn't depend on timing.
    static func normalize(_ events: [ProbeEvent]) -> [ProbeEvent] {
        var names = Names()
        var keyed: [(key: [Int], event: ProbeEvent)] = []
        var lastCompleted: [Int: Int] = [:]
        // An overflow is sent before the request it ended completes, so it waits for that request's number.
        var overflowsWaiting: [Int: [Int]] = [:]

        for (arrival, original) in events.enumerated() {
            var event = original
            event.time = Date(timeIntervalSince1970: 0)
            event.origin.pid = 0
            event.origin.udid = nil
            let key: [Int]
            switch original.payload {
            case .status:
                key = [0, arrival]
            case .sessionStarted(let session, let model, _):
                let s = names.session(session)
                // Looked up on its own queue, so whether a session's start has it depends on timing.
                event.payload = .sessionStarted(session: "s\(s)", model: model, contextSize: nil)
                key = [1, s, 0, 0]
            case .setupMeasured(var measured):
                let s = names.session(measured.session)
                measured.session = "s\(s)"
                event.payload = .setupMeasured(measured)
                key = [1, s, 0, 1]
            case .requestStarted(let session, let request):
                let (s, n) = names.request(request, of: session)
                event.payload = .requestStarted(session: "s\(s)", request: "s\(s)-r\(n)")
                key = [1, s, n, 0]
            case .contextExceeded(let session, let tokenCount, let contextSize):
                let s = names.session(session)
                event.payload = .contextExceeded(session: "s\(s)", tokenCount: tokenCount, contextSize: contextSize)
                overflowsWaiting[s, default: []].append(keyed.count)
                key = [1, s, .max - 1, 0]
            case .requestCompleted(var completed):
                let (s, n) = names.request(completed.request, of: completed.session)
                completed.session = "s\(s)"
                completed.request = "s\(s)-r\(n)"
                completed.durationMs = 0
                completed.contextSize = nil
                event.payload = .requestCompleted(completed)
                key = [1, s, n, 2]
                lastCompleted[s] = n
                for index in overflowsWaiting.removeValue(forKey: s) ?? [] {
                    keyed[index].key = [1, s, n, 1]
                }
            case .transcriptMeasured(let session, let tokens, let entries):
                let s = names.session(session)
                event.payload = .transcriptMeasured(session: "s\(s)", tokens: tokens, entries: entries)
                key = [1, s, lastCompleted[s] ?? 0, 3]
            case .sessionEnded(let session):
                let s = names.session(session)
                event.payload = .sessionEnded(session: "s\(s)")
                key = [1, s, .max, 0]
            }
            keyed.append((key, event))
        }
        // Equal keys keep their arrival order.
        return keyed.enumerated()
            .sorted { ($0.element.key + [$0.offset]).lexicographicallyPrecedes($1.element.key + [$1.offset]) }
            .map(\.element.event)
    }

    /// Differences between a normalised run and its golden events, one line each; empty when they match.
    static func compare(_ actual: [ProbeEvent], golden: [ProbeEvent], tolerance: Tolerance = .standard) -> [String] {
        (0..<max(actual.count, golden.count)).flatMap { index -> [String] in
            let line = index + 1
            guard index < actual.count else { return ["line \(line): missing \(describe(golden[index]))"] }
            guard index < golden.count else { return ["line \(line): unexpected \(describe(actual[index]))"] }
            return differences(actual[index], golden[index], tolerance).map { "line \(line)\($0)" }
        }
    }

    private static func differences(_ actual: ProbeEvent, _ golden: ProbeEvent, _ tolerance: Tolerance) -> [String] {
        let mismatch = [": expected \(describe(golden)), got \(describe(actual))"]
        switch (actual.payload, golden.payload) {
        case (.requestCompleted(let a), .requestCompleted(let g)):
            var found =
                withPayload(.requestCompleted(comparable(a)), of: actual) == withPayload(.requestCompleted(comparable(g)), of: golden)
                ? [] : mismatch
            if let au = a.usage, let gu = g.usage {
                // A counted first input holds whatever the model wrote for its tool calls, too.
                let first = g.request.hasSuffix("-r1") && gu.exactness != .counted
                found += usageDifferences(au, golden: gu, first: first, tolerance).map { " (\(a.request)): \($0)" }
            }
            found += textDifferences(a.text, golden: g.text).map { " (\(a.request)): \($0)" }
            return found
        case (.contextExceeded(let aSession, let aTokens, let aSize), .contextExceeded(let gSession, let gTokens, let gSize)):
            let matches = aSession == gSession && aSize == gSize && actual.origin == golden.origin && countMatches(aTokens, gTokens, tolerance)
            return matches ? [] : mismatch
        case (.transcriptMeasured(let aSession, let aTokens, let aEntries), .transcriptMeasured(let gSession, let gTokens, let gEntries)):
            let matches =
                aSession == gSession && aEntries == gEntries && actual.origin == golden.origin
                && tolerance.accepts(aTokens, golden: gTokens)
            return matches ? [] : mismatch
        default:
            return actual == golden ? [] : mismatch
        }
    }

    /// Without what's compared on its own: the counts, which vary between runs, and the text.
    private static func comparable(_ completed: ProbeEvent.RequestCompleted) -> ProbeEvent.RequestCompleted {
        var comparable = completed
        comparable.usage = completed.usage.map { _ in .init(input: 0, cached: 0, output: 0, total: 0, exactness: .exact) }
        comparable.text = nil
        return comparable
    }

    private static func withPayload(_ payload: ProbeEvent.Payload, of event: ProbeEvent) -> ProbeEvent {
        var event = event
        event.payload = payload
        return event
    }

    /// Only a session's first input, its setup and prompt, is the same in every run; later inputs carry earlier outputs.
    private static func usageDifferences(_ actual: ProbeEvent.Usage, golden: ProbeEvent.Usage, first: Bool, _ tolerance: Tolerance) -> [String] {
        var differences: [String] = []
        if actual.exactness != golden.exactness {
            differences.append("exactness \(actual.exactness.rawValue), expected \(golden.exactness.rawValue)")
        }
        if first, actual.input != golden.input {
            differences.append("input \(actual.input), expected exactly \(golden.input)")
        }
        let counts: [(String, KeyPath<ProbeEvent.Usage, Int>)] = [("input", \.input), ("cached", \.cached), ("output", \.output), ("total", \.total)]
        for (name, count) in counts where !(first && name == "input") && !tolerance.accepts(actual[keyPath: count], golden: golden[keyPath: count]) {
            differences.append("\(name) \(actual[keyPath: count]), expected \(golden[keyPath: count]) ± tolerance")
        }
        if actual.total != actual.input + actual.output {
            differences.append("total \(actual.total) ≠ input \(actual.input) + output \(actual.output)")
        }
        return differences
    }

    /// Prompts are the demo's own, so they're compared exactly; a response only by whether there is one.
    private static func textDifferences(_ actual: ProbeEvent.Text?, golden: ProbeEvent.Text?) -> [String] {
        switch (actual, golden) {
        case (nil, nil):
            return []
        case (nil, _?):
            return ["no text, expected some"]
        case (_?, nil):
            return ["text, expected none"]
        case (let a?, let g?):
            var differences: [String] = []
            if a.prompt != g.prompt {
                differences.append("prompt \(quoted(a.prompt)), expected \(quoted(g.prompt))")
            }
            switch (a.response, g.response) {
            case (nil, _?): differences.append("no response, expected one")
            case (_?, nil): differences.append("a response, expected none")
            default: break
            }
            if a.truncated != g.truncated {
                differences.append(a.truncated ? "truncated, expected not" : "not truncated, expected so")
            }
            return differences
        }
    }

    private static func countMatches(_ actual: Int?, _ golden: Int?, _ tolerance: Tolerance) -> Bool {
        switch (actual, golden) {
        case (nil, nil): true
        case (let a?, let g?): tolerance.accepts(a, golden: g)
        default: false
        }
    }

    private static func quoted(_ text: String?) -> String {
        text.map { "\"\($0)\"" } ?? "none"
    }

    private static func describe(_ event: ProbeEvent) -> String {
        guard let line = try? ProbeEventEncoder.encode(event) else { return "\(event.payload)" }
        return String(decoding: line, as: UTF8.self).trimmingCharacters(in: .newlines)
    }
}

/// Sessions numbered in the order they're first seen, and each session's requests likewise.
private struct Names {
    private var sessions: [String: Int] = [:]
    private var requests: [String: Int] = [:]
    private var requestCounts: [Int: Int] = [:]

    mutating func session(_ id: String) -> Int {
        if let number = sessions[id] { return number }
        let number = sessions.count + 1
        sessions[id] = number
        return number
    }

    mutating func request(_ id: String, of session: String) -> (session: Int, request: Int) {
        let s = self.session(session)
        if let number = requests[id] { return (s, number) }
        let number = requestCounts[s, default: 0] + 1
        requestCounts[s] = number
        requests[id] = number
        return (s, number)
    }
}
