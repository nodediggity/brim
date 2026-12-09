/// The Mac's system language model, which serves the Simulator's model requests.
public struct HostModel: Equatable, Sendable {
    /// Whether the model can serve requests.
    public enum Availability: Equatable, Sendable {
        case available
        case unavailable(UnavailableReason)
    }

    /// Why the model can't be used.
    public enum UnavailableReason: Equatable, Sendable {
        case modelNotReady
        case appleIntelligenceNotEnabled
        case deviceNotEligible
        case other
    }

    /// The macOS version the model comes with.
    public let majorVersion: Int
    public let minorVersion: Int
    public let availability: Availability

    public init(majorVersion: Int, minorVersion: Int, availability: Availability) {
        self.majorVersion = majorVersion
        self.minorVersion = minorVersion
        self.availability = availability
    }
}
