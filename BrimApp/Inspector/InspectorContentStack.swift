import BrimCore
import Cocoa

/// The inspector's content, 20 in from its edges: the chart of the chosen view, then the conversation and timing
/// cards side by side, each half the width.
final class InspectorContentStack: NSView {
    private let tokens = ContextChartView()
    private let timingChart = TimingChartView()
    private let conversation = ConversationView()
    private let timing = TimingTableView()

    init() {
        super.init(frame: .zero)
        let cards = NSStackView(views: [conversation, timing])
        cards.alignment = .top
        cards.distribution = .fillEqually
        cards.spacing = 16
        // Each card keeps its own height rather than the taller one's: the stack holds its views to its height only
        // as hard as it hugs them.
        cards.setHuggingPriority(.init(1), for: .vertical)
        for card in [conversation, timing] {
            let shortest = card.heightAnchor.constraint(equalToConstant: 0)
            shortest.priority = .fittingSizeCompression
            shortest.isActive = true
        }
        let stack = NSStackView(views: [tokens, timingChart, cards])
        stack.orientation = .vertical
        stack.spacing = 16
        for view in [tokens, timingChart, cards] { view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        addPinned(stack, insets: NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: InspectorContentViewModel) {
        switch viewModel.chart {
        case let .tokens(chart): tokens.display(chart)
        case let .timing(chart): timingChart.display(chart)
        }
        tokens.isHidden = viewModel.chart.isTiming
        timingChart.isHidden = !viewModel.chart.isTiming
        conversation.display(viewModel.conversation)
        timing.display(viewModel.timing)
    }
}

private extension InspectorContentViewModel.Chart {
    var isTiming: Bool {
        if case .timing = self { return true }
        return false
    }
}

/// The inspector's content, scrolling in the grown popover's pane or the window.
final class InspectorScrollView: NSScrollView {
    init(_ content: InspectorContentStack) {
        super.init(frame: .zero)
        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addPinned(content)
        documentView = document
        drawsBackground = false
        hasVerticalScroller = true
        autohidesScrollers = true
        document.widthAnchor.constraint(equalTo: contentView.widthAnchor).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
