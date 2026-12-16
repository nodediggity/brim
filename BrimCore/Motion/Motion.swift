import Foundation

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

        /// How long the change runs: a spring's until it's within a thousandth of its end.
        public var length: Double {
            switch curve {
            case .spring: Self.springSettles / angularFrequency
            case .easeOut, .easeInOut: duration
            }
        }

        /// How far the change has gone, from 0 to 1, `elapsed` seconds after it started.
        public func progress(after elapsed: Double) -> Double {
            guard elapsed < length else { return 1 }
            let time = max(0, elapsed)
            let linear = time / duration
            return switch curve {
            case .spring: 1 - (1 + angularFrequency * time) * exp(-angularFrequency * time)
            case .easeOut: 1 - (1 - linear) * (1 - linear)
            case .easeInOut: linear < 0.5 ? 2 * linear * linear : 1 - 2 * (1 - linear) * (1 - linear)
            }
        }

        /// A critically damped spring of unit mass whose perceptual duration is the duration, as SwiftUI and Core
        /// Animation make one.
        private var angularFrequency: Double { 2 * .pi / duration }

        /// The phase at which a critically damped spring is within a thousandth of its end.
        private static let springSettles: Double = {
            var (low, high) = (0.0, 20.0)
            for _ in 0..<60 {
                let phase = (low + high) / 2
                if (1 + phase) * exp(-phase) > 0.001 { low = phase } else { high = phase }
            }
            return high
        }()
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
