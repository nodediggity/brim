import BrimProbeCore
import FoundationModels

/// The system's model, which the app's sessions use unless they name another.
struct SystemProbeModel: ProbeModel {
    private struct CountingUnavailable: Error {}

    var contextSize: Int {
        SystemLanguageModel.default.contextSize
    }

    var countsTokens: Bool {
        if #available(iOS 26.4, *) { true } else { false }
    }

    func tokenCount(for entries: [Transcript.Entry]) async throws -> Int {
        guard #available(iOS 26.4, *) else { throw CountingUnavailable() }
        return try await SystemLanguageModel.default.tokenCount(for: entries)
    }
}
