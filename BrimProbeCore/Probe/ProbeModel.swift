/// The model the probe measures with.
public protocol ProbeModel: Sendable {
    /// Can block for seconds, and is 0 until the model is loaded.
    var contextSize: Int { get }
}
