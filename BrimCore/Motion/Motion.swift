/// What an animated change is, which sets how it moves.
public enum Motion: Sendable {
    /// Bars, numbers and level colours following new token counts.
    case data
    /// Cards and rows that live events add, remove or swap.
    case live
    /// Screens, banners and controls changing because the user did something.
    case layout
    /// The popover growing into the inspector or Compare, and back.
    case expand
    /// Hover feedback.
    case hover

    /// How a change moves: its curve and how long it takes.
    public struct Timing: Equatable, Sendable {
        public enum Curve: Equatable, Sendable {
            /// A critically damped spring, settled after the duration.
            case spring
            case easeOut
            case easeInOut
        }

        public let curve: Curve
        public let duration: Double

        public init(_ curve: Curve, _ duration: Double) {
            self.curve = curve
            self.duration = duration
        }
    }

    /// None where the change shouldn't animate.
    public func timing(reduceMotion: Bool) -> Timing? {
        switch self {
        case .data: reduceMotion ? nil : Timing(.spring, 0.45)
        case .live: Timing(.easeOut, 0.2)
        case .layout: reduceMotion ? Timing(.easeInOut, 0.15) : Timing(.spring, 0.3)
        case .expand: reduceMotion ? Timing(.easeInOut, 0.15) : Timing(.spring, 0.4)
        case .hover: Timing(.easeOut, 0.12)
        }
    }
}
