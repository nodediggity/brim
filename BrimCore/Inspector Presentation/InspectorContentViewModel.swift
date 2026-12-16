/// The inspector's content: the chart of the chosen view above the conversation and timing cards, the captured text under timing.
public struct InspectorContentViewModel: Equatable, Sendable {
    public enum Chart: Equatable, Sendable {
        case tokens(ContextChartViewModel)
        case timing(TimingChartViewModel)
    }

    /// The session shown, so a change of session isn't taken for an update of the one shown.
    public let session: Session.Key
    public let chart: Chart
    public let conversation: ConversationViewModel
    public let timing: TimingTableViewModel
    public let capturedText: CapturedTextViewModel

    public init(
        session: Session.Key, chart: Chart, conversation: ConversationViewModel, timing: TimingTableViewModel, capturedText: CapturedTextViewModel
    ) {
        self.session = session
        self.chart = chart
        self.conversation = conversation
        self.timing = timing
        self.capturedText = capturedText
    }
}
