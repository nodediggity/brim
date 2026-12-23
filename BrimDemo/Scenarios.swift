import Foundation
import FoundationModels
import Synchronization

// This app stands in for an unmodified customer app: it must never import or reference BrimCore or the probe.
// Prompts are fixed and temperature is low so token counts stay stable on a given host model.

/// What a scenario run produced, for display and for headless logs.
struct ScenarioResult: Sendable {
    enum Outcome: Sendable, Equatable {
        case completed
        /// The context window overflowed. Counts are only reported on iOS 27+.
        case contextExceeded(tokenCount: Int?, contextSize: Int?)
        case failed(String)
    }

    var outcome: Outcome
    var turns: [String]
    var duration: Duration
    /// With `-measureTranscript YES`: `tokenCount(for:)` of each session's transcript after the run, the
    /// reference the probe's `transcript.measured` must equal.
    var measurements: [String] = []
}

enum Scenario: String, CaseIterable, Identifiable, Sendable {
    case singleTurn = "single-turn"
    case multiTurn = "multi-turn"
    case structuredWithSchema = "structured-schema-in-prompt"
    case structuredWithoutSchema = "structured-schema-omitted"
    case toolCall = "tool-call"
    case longInstructions = "long-instructions"
    case overflow = "overflow"
    case demo = "demo"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .singleTurn: "Single turn"
        case .multiTurn: "Multi-turn (5)"
        case .structuredWithSchema: "Structured (schema in prompt)"
        case .structuredWithoutSchema: "Structured (schema omitted)"
        case .toolCall: "Tool call"
        case .longInstructions: "Long instructions"
        case .overflow: "Overflow"
        case .demo: "Demo"
        }
    }

    var exercises: String {
        switch self {
        case .singleTurn: "Baseline request: instructions + prompt + response"
        case .multiTurn: "Context growth across turns"
        case .structuredWithSchema: "@Generable schema overhead"
        case .structuredWithoutSchema: "Saving from includeSchemaInPrompt: false"
        case .toolCall: "Tool definition overhead + tool output in transcript"
        case .longInstructions: "Instructions dominating the window"
        case .overflow: "Drives the session past the context size; expects a context-size error"
        case .demo: "Three sessions at once: a chat, a tagging session that ends, and one that overflows"
        }
    }

    var expectsOverflow: Bool { self == .overflow || self == .demo }

    func isExpected(_ outcome: ScenarioResult.Outcome) -> Bool {
        switch outcome {
        case .completed: !expectsOverflow
        case .contextExceeded: expectsOverflow
        case .failed: false
        }
    }

    func run(measureTranscripts: Bool = false) async -> ScenarioResult {
        let clock = ContinuousClock()
        let start = clock.now
        var turns: [String] = []
        let kept = Mutex<[LanguageModelSession]>([])
        let outcome: ScenarioResult.Outcome
        do {
            try await body(
                record: { turns.append($0) },
                keep: { session in
                    if measureTranscripts { kept.withLock { $0.append(session) } }
                })
            outcome = .completed
        } catch {
            outcome = Self.outcome(for: error)
        }
        let duration = clock.now - start
        var measurements: [String] = []
        if measureTranscripts {
            for (index, session) in kept.withLock({ $0 }).enumerated() {
                measurements.append("session \(index + 1): " + (await Self.measure(session.transcript)))
            }
        }
        return ScenarioResult(outcome: outcome, turns: turns, duration: duration, measurements: measurements)
    }

    private static func measure(_ transcript: Transcript) async -> String {
        guard #available(iOS 26.4, *) else { return "tokenCount(for:) needs iOS 26.4" }
        do {
            let tokens = try await SystemLanguageModel.default.tokenCount(for: transcript)
            return "tokenCount(transcript)=\(tokens) entries=\(transcript.count)"
        } catch {
            return "tokenCount failed: \(error)"
        }
    }

    // MARK: Scenario bodies

    private static let options = GenerationOptions(temperature: 0.1)

    /// `keep` gets every session the scenario creates, holding it until measured when measuring.
    private func body(record: (String) -> Void, keep: @escaping @Sendable (LanguageModelSession) -> Void) async throws {
        switch self {
        case .singleTurn:
            let session = LanguageModelSession(instructions: "You are a concise cooking assistant. Answer in two sentences.")
            keep(session)
            let response = try await session.respond(to: "How long should I rest a steak after grilling it?", options: Self.options)
            record(response.content)

        case .multiTurn:
            let session = LanguageModelSession(
                instructions: "You are a travel assistant helping plan a weekend in Lisbon. Keep answers under 80 words.")
            keep(session)
            for prompt in Self.multiTurnPrompts {
                let response = try await session.respond(to: prompt, options: Self.options)
                record(response.content)
            }

        case .structuredWithSchema:
            let session = LanguageModelSession(instructions: "You write recipes for home cooks.")
            keep(session)
            let response = try await session.respond(
                to: "Create a simple weeknight pasta recipe for two people.",
                generating: Recipe.self,
                includeSchemaInPrompt: true,
                options: Self.options
            )
            record(response.content.summary)

        case .structuredWithoutSchema:
            // Same request as above; the schema is still enforced during decoding but not sent as tokens.
            let session = LanguageModelSession(instructions: "You write recipes for home cooks.")
            keep(session)
            let response = try await session.respond(
                to: "Create a simple weeknight pasta recipe for two people.",
                generating: Recipe.self,
                includeSchemaInPrompt: false,
                options: Self.options
            )
            record(response.content.summary)

        case .toolCall:
            let session = LanguageModelSession(
                tools: [WeatherTool(), ConversionTool()],
                instructions: "You help people plan outdoor activities. Use the tools for weather and unit conversions."
            )
            keep(session)
            let response = try await session.respond(
                to: "Is tomorrow a good day for a picnic in Lisbon? Give the temperature in Fahrenheit.",
                options: Self.options
            )
            record(response.content)

        case .longInstructions:
            let session = LanguageModelSession(instructions: Self.supportPolicy)
            keep(session)
            let response = try await session.respond(to: "A customer asks: can I return opened headphones after 20 days?", options: Self.options)
            record(response.content)

        case .overflow:
            let session = LanguageModelSession(instructions: Self.archivistInstructions)
            keep(session)
            // Each turn adds a long prompt and asks for a long answer; the 4,096-token window fills in a few turns.
            for index in 1...20 {
                let prompt = "Entry \(index). Summarise this log in detail, then restate every line verbatim:\n" + Self.filler
                let response = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0.1, maximumResponseTokens: 400))
                record("turn \(index): \(response.content.prefix(60))…")
            }

        case .demo:
            try await Self.demo(record: record, keep: keep)
        }
    }

    // MARK: Demo

    /// The sessions start a few seconds apart and wait between turns, so each step can be watched.
    private static let demoPause = Duration.seconds(4)

    private static func demo(record: (String) -> Void, keep: @escaping @Sendable (LanguageModelSession) -> Void) async throws {
        async let chat = converse("chat", after: .zero, prompts: demoChatPrompts, keep: keep) {
            LanguageModelSession(instructions: "You are a friendly cooking assistant. Keep answers under 60 words.")
        }
        // Released once its last request returns, so it ends partway through the run.
        async let tagging = converse("tagging", after: demoPause * 2, prompts: demoReviews, keep: keep) {
            LanguageModelSession(model: SystemLanguageModel(useCase: .contentTagging), instructions: "Tag each review with up to three topics.")
        }
        // Grows through the warning and critical levels into an overflow, the run's expected outcome.
        async let archive = converse(
            "archive", after: demoPause * 3, prompts: demoArchivePrompts,
            options: GenerationOptions(temperature: 0.1, maximumResponseTokens: 250), keep: keep
        ) {
            LanguageModelSession(instructions: archivistInstructions)
        }
        let results = await [chat, tagging, archive]
        results.flatMap(\.turns).forEach(record)
        if let error = results.lazy.compactMap(\.error).first { throw error }
    }

    /// Sends `prompts` in turn to a session made after `delay`, pausing between turns. An error ends it and is
    /// returned with the answers so far, so the other sessions carry on.
    private static func converse(
        _ label: String, after delay: Duration, prompts: [String], options: GenerationOptions = options,
        keep: @Sendable (LanguageModelSession) -> Void, session makeSession: () -> LanguageModelSession
    ) async -> (turns: [String], error: (any Error)?) {
        var turns: [String] = []
        do {
            try await Task.sleep(for: delay)
            let session = makeSession()
            keep(session)
            for (index, prompt) in prompts.enumerated() {
                if index > 0 { try await Task.sleep(for: demoPause) }
                let response = try await session.respond(to: prompt, options: options)
                turns.append("\(label) \(index + 1): \(response.content.prefix(60))…")
            }
            return (turns, nil)
        } catch {
            return (turns, error)
        }
    }

    private static let demoChatPrompts = [
        "I have chicken thighs, lemons and rosemary. What can I make tonight?",
        "Which vegetables could roast in the same tray?",
        "What side dish goes with it?",
        "Can I prepare any of this ahead of time?",
        "What simple dessert would follow it?",
        "Leftovers: how should I use them tomorrow?",
    ]

    private static let demoReviews = [
        "Review: The pasta was perfectly al dente and the sauce was rich, but the service was slow.",
        "Review: Lovely terrace with a view of the river. The desserts were the highlight.",
        "Review: Too noisy for a quiet dinner, though the grilled fish was excellent value.",
    ]

    private static let demoArchivePrompts = (1...30).map {
        "Entry \($0). Summarise this log, then restate every line verbatim:\n" + filler.split(separator: "\n").prefix(6).joined(separator: "\n")
    }

    private static let archivistInstructions = "You are a meticulous archivist. Always answer in full detail."

    // MARK: Errors

    private static func outcome(for error: any Error) -> ScenarioResult.Outcome {
        if #available(iOS 27.0, *), let error = error as? LanguageModelError,
            case .contextSizeExceeded(let info) = error
        {
            return .contextExceeded(tokenCount: info.tokenCount, contextSize: info.contextSize)
        }
        #if !os(macOS)
            // The Mac build starts at macOS 27, where `LanguageModelError` replaces this.
            if let error = error as? LanguageModelSession.GenerationError,
                case .exceededContextWindowSize = error
            {
                return .contextExceeded(tokenCount: nil, contextSize: nil)
            }
        #endif
        return .failed(String(describing: error))
    }

    // MARK: Fixed content

    private static let multiTurnPrompts = [
        "I arrive Friday evening. Where should I stay for walkable nightlife?",
        "What should I eat for dinner that first night?",
        "Plan Saturday morning around Belém.",
        "Saturday afternoon: something with a view.",
        "Sunday I fly out at 6 pm. What can I fit in before the airport?",
    ]

    private static let supportPolicy = """
        You are the support assistant for Northwind Audio, an online electronics retailer.

        Returns policy:
        - Unopened items can be returned within 30 days of delivery for a full refund.
        - Opened items can be returned within 14 days of delivery if all accessories and packaging are included; a 10% restocking fee applies.
        - Headphones, earbuds and in-ear monitors cannot be returned once opened, for hygiene reasons, unless faulty.
        - Faulty items can be returned within 12 months under warranty; we repair, replace or refund at our discretion.
        - Clearance items are final sale.

        Shipping policy:
        - Standard shipping is free on orders over $50 and takes 3–5 business days.
        - Express shipping costs $12 and takes 1–2 business days.
        - We do not ship to PO boxes or outside the continental United States.

        Tone and format:
        - Be friendly, brief and specific. Quote the relevant policy line.
        - Never promise exceptions; offer to connect the customer with a human agent instead.
        - Never ask for payment details or passwords.
        - If a question is not covered by these policies, say so and offer a human agent.
        - Answer in at most three sentences.
        """

    private static let filler = (1...12).map {
        "[\($0)] 2026-10-11T09:\(String(format: "%02d", $0)):00Z sensor=greenhouse-\($0 % 3) temperature=\(18 + $0 % 7)C humidity=\(40 + $0 * 2)% status=nominal note=routine reading recorded by the overnight batch job"
    }.joined(separator: "\n")
}

// MARK: - Structured output

@Generable
struct Recipe: Sendable {
    @Guide(description: "Short dish name")
    var name: String
    @Guide(description: "Number of servings", .range(1...8))
    var servings: Int
    @Guide(description: "Ingredients with quantities", .count(3...10))
    var ingredients: [String]
    @Guide(description: "Numbered preparation steps", .count(3...8))
    var steps: [String]

    var summary: String { "\(name): \(ingredients.count) ingredients, \(steps.count) steps" }
}

// MARK: - Tools

struct WeatherTool: Tool {
    let name = "getWeather"
    let description = "Gets tomorrow's forecast for a city: temperature in Celsius and conditions."

    @Generable
    struct Arguments {
        @Guide(description: "City name")
        var city: String
    }

    func call(arguments: Arguments) async throws -> String {
        "Forecast for \(arguments.city) tomorrow: 24°C, sunny, light breeze, 5% chance of rain."
    }
}

struct ConversionTool: Tool {
    let name = "convertTemperature"
    let description = "Converts a temperature from Celsius to Fahrenheit."

    @Generable
    struct Arguments {
        @Guide(description: "Temperature in degrees Celsius")
        var celsius: Double
    }

    func call(arguments: Arguments) async throws -> String {
        String(format: "%.1f°F", arguments.celsius * 9 / 5 + 32)
    }
}
