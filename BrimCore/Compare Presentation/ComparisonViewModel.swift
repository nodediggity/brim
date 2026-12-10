/// The comparison of two runs: the banner, a card for each run's context and one for their difference.
public struct ComparisonViewModel: Equatable, Sendable {
    /// Which way B moved from A; no difference counts as less.
    public enum Direction: Equatable, Sendable {
        case less, more
    }

    /// The banner's large figure: the relative difference, rounded to a whole percentage.
    public struct Headline: Equatable, Sendable {
        public let direction: Direction
        public let percent: String
        public let word: String

        public init(direction: Direction, percent: String, word: String) {
            self.direction = direction
            self.percent = percent
            self.word = word
        }
    }

    /// The headline, when there's a difference to give, and the summary's sentences.
    public struct Banner: Equatable, Sendable {
        public let headline: Headline?
        public let summary: String
        public let accessibilityLabel: String
    }

    /// One run's context at the compared request.
    public struct RunCard: Equatable, Sendable {
        public let title: String
        public let context: String
        public let contextToolTip: String
        public let fill: String
        public let level: ContextBudget.Level
        /// The bar's filled share, within 0...1.
        public let barFraction: Double
        public let warningFraction: Double
        public let caption: String?
        public let ranOut: Bool
        public let accessibilityLabel: String

        public init(
            title: String, context: String, contextToolTip: String, fill: String, level: ContextBudget.Level, barFraction: Double,
            warningFraction: Double, caption: String?, ranOut: Bool, accessibilityLabel: String
        ) {
            self.title = title
            self.context = context
            self.contextToolTip = contextToolTip
            self.fill = fill
            self.level = level
            self.barFraction = barFraction
            self.warningFraction = warningFraction
            self.caption = caption
            self.ranOut = ranOut
            self.accessibilityLabel = accessibilityLabel
        }
    }

    /// B's context minus A's, and the lines saying what changed.
    public struct DifferenceCard: Equatable, Sendable {
        public let title: String
        public let value: String
        public let valueToolTip: String
        public let percent: String?
        public let direction: Direction
        public let lines: [String]
        public let accessibilityLabel: String

        public init(
            title: String, value: String, valueToolTip: String, percent: String?, direction: Direction, lines: [String], accessibilityLabel: String
        ) {
            self.title = title
            self.value = value
            self.valueToolTip = valueToolTip
            self.percent = percent
            self.direction = direction
            self.lines = lines
            self.accessibilityLabel = accessibilityLabel
        }
    }

    public let banner: Banner
    public let a: RunCard
    public let b: RunCard
    public let difference: DifferenceCard
}
