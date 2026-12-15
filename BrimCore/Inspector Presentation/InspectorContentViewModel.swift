/// The inspector's content: the chart of the chosen view above the conversation and timing cards, the captured text under timing.
public struct InspectorContentViewModel: Equatable, Sendable {
    public enum Chart: Equatable, Sendable {
        case tokens(ContextChartViewModel)
        case timing(TimingChartViewModel)
    }

    public let chart: Chart
    public let conversation: ConversationViewModel
    public let timing: TimingTableViewModel
    public let capturedText: CapturedTextViewModel

    public init(chart: Chart, conversation: ConversationViewModel, timing: TimingTableViewModel, capturedText: CapturedTextViewModel) {
        self.chart = chart
        self.conversation = conversation
        self.timing = timing
        self.capturedText = capturedText
    }
}
