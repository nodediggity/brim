/// The inspector's content: the chart of the chosen view above the conversation and timing cards, the captured text under timing.
public struct InspectorContentViewModel: Equatable, Sendable {
    public enum Chart: Equatable, Sendable {
        case tokens(ContextChartViewModel)
        case timing(TimingChartViewModel)

        /// The view the chart is for.
        public var view: InspectorView {
            switch self {
            case .tokens: .tokens
            case .timing: .timing
            }
        }
    }

    /// The session shown, so a change of session isn't taken for an update of the one shown.
    public let session: Session.Key
    public let chart: Chart
    public let conversation: ConversationViewModel
    public let timing: TimingTableViewModel
    public let capturedText: CapturedTextViewModel
}
