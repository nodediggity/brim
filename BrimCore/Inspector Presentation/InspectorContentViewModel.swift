/// The inspector's content: the chart of the chosen view above the conversation and timing cards.
public struct InspectorContentViewModel: Equatable, Sendable {
    public enum Chart: Equatable, Sendable {
        case tokens(ContextChartViewModel)
        case timing(TimingChartViewModel)
    }

    public let chart: Chart
    public let conversation: ConversationViewModel
    public let timing: TimingTableViewModel

    public init(chart: Chart, conversation: ConversationViewModel, timing: TimingTableViewModel) {
        self.chart = chart
        self.conversation = conversation
        self.timing = timing
    }
}

/// Displays the inspector's content.
@MainActor
public protocol InspectorContentView: AnyObject {
    func display(_ viewModel: InspectorContentViewModel)
}
