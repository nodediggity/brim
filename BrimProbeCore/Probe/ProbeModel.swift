import FoundationModels

/// The model the probe measures with.
public protocol ProbeModel: Sendable {
    /// Can block for seconds, and is 0 until the model is loaded.
    var contextSize: Int { get }
    /// Whether this system can count tokens.
    var countsTokens: Bool { get }

    /// Takes seconds, on the model the app's requests use.
    func tokenCount(for entries: [Transcript.Entry]) async throws -> Int
}
