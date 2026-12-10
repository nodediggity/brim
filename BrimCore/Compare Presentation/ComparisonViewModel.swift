/// The comparison of two runs: the banner, a card for each run's context and one for their difference, and the table.
public struct ComparisonViewModel: Equatable, Sendable {
    /// Which way B moved from A.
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
        /// `nil` without a difference.
        public let direction: Direction?
        public let lines: [String]
        public let accessibilityLabel: String

        public init(
            title: String, value: String, valueToolTip: String, percent: String?, direction: Direction?, lines: [String], accessibilityLabel: String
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

    /// One measured request of each run: the paired bars, both inputs and B's minus A's.
    public struct Row: Equatable, Sendable {
        public let number: String
        /// Each a share of the table's largest input, within 0...1.
        public let aFraction: Double
        public let bFraction: Double
        public let a: String
        public let b: String
        public let delta: String
        /// `nil` when there's no difference, or no input to take it from.
        public let direction: Direction?
        public let aToolTip: String?
        public let bToolTip: String?
        public let deltaToolTip: String?
        public let accessibilityLabel: String

        public init(
            number: String, aFraction: Double, bFraction: Double, a: String, b: String, delta: String, direction: Direction?,
            aToolTip: String?, bToolTip: String?, deltaToolTip: String?, accessibilityLabel: String
        ) {
            self.number = number
            self.aFraction = aFraction
            self.bFraction = bFraction
            self.a = a
            self.b = b
            self.delta = delta
            self.direction = direction
            self.aToolTip = aToolTip
            self.bToolTip = bToolTip
            self.deltaToolTip = deltaToolTip
            self.accessibilityLabel = accessibilityLabel
        }
    }

    /// Input tokens per request, a row for each request of the longer run.
    public struct Table: Equatable, Sendable {
        public let title: String
        public let legendA: String
        public let legendB: String
        public let numberHeading: String
        public let aHeading: String
        public let bHeading: String
        public let deltaHeading: String
        public let rows: [Row]
    }

    public let banner: Banner
    public let a: RunCard
    public let b: RunCard
    public let difference: DifferenceCard
    public let table: Table
}
