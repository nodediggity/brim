/// The Tokens view's chart: the context after each request, then the projected requests.
public struct ContextChartViewModel: Equatable, Sendable {
    public enum LegendKey: Equatable, Sendable {
        case part(SessionInsights.Part)
        /// Drawn as a dashed swatch.
        case projected
    }

    public struct LegendEntry: Equatable, Sendable {
        public let key: LegendKey
        public let title: String

        public init(key: LegendKey, title: String) {
            self.key = key
            self.title = title
        }
    }

    /// A labelled line across the plot.
    public struct AxisMark: Equatable, Sendable {
        public enum Style: Equatable, Sendable {
            case size, critical, warning, zero
        }

        public let label: String
        /// Of the context size, from the bottom.
        public let position: Double
        public let style: Style

        public init(label: String, position: Double, style: Style) {
            self.label = label
            self.position = position
            self.style = style
        }
    }

    public struct Layer: Equatable, Sendable {
        public let part: SessionInsights.Part
        /// Of the context size.
        public let height: Double

        public init(part: SessionInsights.Part, height: Double) {
            self.part = part
            self.height = height
        }
    }

    /// One completed request's context, its layers bottom to top.
    public struct Bar: Equatable, Sendable {
        public let number: String
        public let layers: [Layer]
        /// Only the latest bar is labelled with its total, and its number is emphasised.
        public let totalLabel: String?
        public let toolTip: String
        public let accessibilityLabel: String

        public init(number: String, layers: [Layer], totalLabel: String?, toolTip: String, accessibilityLabel: String) {
            self.number = number
            self.layers = layers
            self.totalLabel = totalLabel
            self.toolTip = toolTip
            self.accessibilityLabel = accessibilityLabel
        }
    }

    /// The request that ran out of context: full height and striped.
    public struct Failed: Equatable, Sendable {
        public let number: String
        public let label: String
        public let accessibilityLabel: String

        public init(number: String, label: String, accessibilityLabel: String) {
            self.number = number
            self.label = label
            self.accessibilityLabel = accessibilityLabel
        }
    }

    /// A projected request: a dashed outline, striped when it overflows.
    public struct Projected: Equatable, Sendable {
        public let number: String
        /// Of the context size, at most 1.
        public let height: Double
        /// At or past the critical threshold, or overflowing: drawn in red.
        public let isAlarming: Bool
        /// Shown above a projection that overflows.
        public let overflowLabel: String?
        public let accessibilityLabel: String

        public init(number: String, height: Double, isAlarming: Bool, overflowLabel: String?, accessibilityLabel: String) {
            self.number = number
            self.height = height
            self.isAlarming = isAlarming
            self.overflowLabel = overflowLabel
            self.accessibilityLabel = accessibilityLabel
        }
    }

    public enum Slot: Equatable, Sendable {
        case bar(Bar)
        case failed(Failed)
        case projected(Projected)
    }

    public enum Footnote: Equatable, Sendable {
        /// With a dotted circle.
        case projection(String)
        /// A request that ran out of context or failed otherwise, in red, with a warning triangle.
        case failure(String)
    }

    public struct Plot: Equatable, Sendable {
        public let axis: [AxisMark]
        public let slots: [Slot]
        public let footnote: Footnote?
        public let accessibilityLabel: String

        public init(axis: [AxisMark], slots: [Slot], footnote: Footnote?, accessibilityLabel: String) {
            self.axis = axis
            self.slots = slots
            self.footnote = footnote
            self.accessibilityLabel = accessibilityLabel
        }
    }

    public enum Content: Equatable, Sendable {
        case plot(Plot)
        /// What there is to say instead of a chart.
        case empty(String)
    }

    public let title: String
    public let legend: [LegendEntry]
    public let content: Content

    public init(title: String, legend: [LegendEntry], content: Content) {
        self.title = title
        self.legend = legend
        self.content = content
    }
}
