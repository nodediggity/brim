import BrimCore
import Cocoa

/// Shows one screen: the live content with the Ended today row, today's ended sessions, or a selected session, the
/// last two under a back button. Session rows stand in for the overview's and the Ended screen's lists.
final class PopoverContentStack: NSStackView, PopoverContentView {
    var onSelect: (Session.Key) -> Void = { _ in }
    /// An item of a focused session's actions menu was chosen.
    var onSessionAction: (SessionMenuItem.Action, Session.Key) -> Void = { _, _ in }
    var onShowEnded: () -> Void = {}
    var onBack: () -> Void = {}
    var emptyStateActions = EmptyStateActions()
    private(set) var shown: PopoverContentViewModel?

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 10
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: PopoverContentViewModel) {
        shown = viewModel
        let views: [NSView] = switch viewModel {
        case let .live(live, endedToday):
            liveViews(live) + (endedToday.map { [endedTodayRow($0)] } ?? [])
        case let .ended(back, sessions, emptyText):
            [backButton(back)] + sessions.map { sessionRow($0) } + (emptyText.map { [NSTextField.label($0, .callout, color: .secondaryLabelColor)] } ?? [])
        case let .session(back, focus):
            [backButton(back), focusView(focus)]
        }
        setViews(views, in: .top)
        for view in views where !(view is NSButton) && !(view is NSTextField) {
            view.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        }
    }

    private func liveViews(_ live: PopoverContentViewModel.Live) -> [NSView] {
        switch live {
        case let .empty(cards): cards.map { EmptyStateCardViews.make($0, actions: emptyStateActions) }
        case let .focus(focus): [focusView(focus)]
        case let .overview(sessions): sessions.map { sessionRow($0) }
        }
    }

    private func backButton(_ title: String) -> NSButton {
        let button = ActionButton(title: title) { [weak self] in self?.onBack() }
        button.isBordered = false
        button.image = .symbol("chevron.left", pointSize: 11, weight: .semibold)
        button.imagePosition = .imageLeading
        button.font = .preferredFont(forTextStyle: .callout)
        button.contentTintColor = .controlAccentColor
        return button
    }

    private func focusView(_ focus: FocusViewModel) -> NSView {
        let view = FocusView(focus)
        let key = focus.session.header.key
        view.onAction = { [weak self] in self?.onSessionAction($0, key) }
        return view
    }

    private func sessionRow(_ session: SessionRowViewModel) -> NSView {
        let row = PressableRow()
        row.restingColor = .quaternaryFill(0.5)
        row.cornerRadius = 9
        row.hoverColor = NSColor.secondaryLabelColor.withAlphaComponent(0.18)
        row.setRow([NSTextField.label(session.title, .body)], trailing: [], padding: NSSize(width: 10, height: 8))
        row.setAccessibilityLabel(session.title)
        row.setAccessibilityHelp(String(localized: "Shows this session", comment: "The accessibility hint of a session row."))
        row.onPress = { [weak self] in self?.onSelect(session.key) }
        return row
    }

    private func endedTodayRow(_ viewModel: EndedTodayRowViewModel) -> NSView {
        let row = PressableRow()
        row.restingColor = .quaternaryFill(0.5)
        row.cornerRadius = 10
        let square = NSImageView(image: .symbol("square", pointSize: 12, weight: .regular) ?? NSImage())
        square.contentTintColor = .tertiaryLabelColor
        let chevron = NSImageView(image: .symbol("chevron.right", pointSize: 10, weight: .regular) ?? NSImage())
        chevron.contentTintColor = .tertiaryLabelColor
        row.setRow(
            [square, NSTextField.label(viewModel.title, .body, color: .secondaryLabelColor)],
            trailing: [NSTextField.label(viewModel.count, .body, color: .secondaryLabelColor), chevron],
            padding: NSSize(width: 12, height: 9))
        row.setAccessibilityLabel(viewModel.accessibilityLabel)
        row.setAccessibilityHelp(viewModel.accessibilityHint)
        row.onPress = { [weak self] in self?.onShowEnded() }
        return row
    }
}
