import BrimCore
import Cocoa

/// The inspector's content, 20 in from its edges: the chart of the chosen view, then the conversation card beside the
/// timing card and the captured text, each column half the width.
final class InspectorContentStack: NSView {
    let tokens = ContextChartView()
    let timingChart = TimingChartView()
    var motion = MotionPlayer()
    /// The session and view shown, so what's displayed next is known as an update of them or not.
    fileprivate var shown: (session: Session.Key, isTiming: Bool)?
    private let conversation = ConversationView()
    private let timing = TimingTableView()
    private let capturedText = CapturedTextView()

    var onOpenPrivacySettings: () -> Void {
        get { capturedText.onOpenSettings }
        set { capturedText.onOpenSettings = newValue }
    }

    init() {
        super.init(frame: .zero)
        let column = NSStackView(views: [timing, capturedText])
        column.orientation = .vertical
        column.spacing = 16
        for view in [timing, capturedText] { view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true }
        let cards = NSStackView(views: [conversation, column])
        cards.alignment = .top
        cards.distribution = .fillEqually
        cards.spacing = 16
        // Each card keeps its own height rather than the taller one's: the stack holds its views to its height only
        // as hard as it hugs them.
        cards.setHuggingPriority(.init(1), for: .vertical)
        for card in [conversation, column] {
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
        let updating = shown.map { $0.session == viewModel.session && $0.isTiming == viewModel.chart.isTiming } ?? false
        let sameSession = shown?.session == viewModel.session
        // Switching Tokens and Timing blends one into the other.
        if sameSession, !updating { motion.crossFade(self, as: .layout) }
        shown = (viewModel.session, viewModel.chart.isTiming)
        let elements = sameSession ? ShownElementsMotion.read(in: self, motion: motion) : nil
        switch viewModel.chart {
        case .tokens(let chart): tokens.display(chart, updating: updating, motion: motion)
        case .timing(let chart): timingChart.display(chart, updating: updating, motion: motion)
        }
        tokens.isHidden = viewModel.chart.isTiming
        timingChart.isHidden = !viewModel.chart.isTiming
        conversation.display(viewModel.conversation)
        timing.display(viewModel.timing)
        capturedText.display(viewModel.capturedText)
        // The cards move as the session shown updates, whichever view is shown.
        if let elements {
            layoutSubtreeIfNeeded()
            ShownElementsMotion.play(from: elements, in: self, motion: motion)
        }
    }
}

extension InspectorContentStack {
    /// What's displayed next comes in without moving, as on a first showing.
    func forget() {
        shown = nil
    }
}

extension InspectorContentViewModel.Chart {
    fileprivate var isTiming: Bool {
        if case .timing = self { return true }
        return false
    }
}

/// A pane's content, scrolling in the grown popover or a window.
final class PaneScrollView: NSScrollView {
    init(_ content: NSView) {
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
