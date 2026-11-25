import BrimCore
import Cocoa

/// Shows one screen: the live content with the Ended today row, today's ended sessions, or a selected session, the
/// last two under a back button. Session rows stand in for the focus and overview layouts.
final class PopoverContentStack: NSStackView, PopoverContentView {
    var onSelect: (Session.Key) -> Void = { _ in }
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
            [backButton(back)] + sessions.map { sessionRow($0, selectable: true) } + (emptyText.map { [NSTextField.label($0, .callout, color: .secondaryLabelColor)] } ?? [])
        case let .session(back, session):
            [backButton(back), sessionRow(session, selectable: false)]
        }
        setViews(views, in: .top)
        for view in views where !(view is NSButton) && !(view is NSTextField) {
            view.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        }
    }

    private func liveViews(_ live: PopoverContentViewModel.Live) -> [NSView] {
        switch live {
        case let .empty(cards): cards.map { EmptyStateCardViews.make($0, actions: emptyStateActions) }
        case let .focus(session): [sessionRow(session, selectable: false)]
        case let .overview(sessions): sessions.map { sessionRow($0, selectable: true) }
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

    /// The focus layout's session and a selected session can't be selected again.
    private func sessionRow(_ session: SessionRowViewModel, selectable: Bool) -> NSView {
        let row = PressableRow()
        row.restingColor = .quaternaryFill(0.5)
        row.cornerRadius = 9
        row.setRow([NSTextField.label(session.title, .body)], trailing: [], padding: NSSize(width: 10, height: 8))
        row.setAccessibilityLabel(session.title)
        if selectable {
            row.hoverColor = NSColor.secondaryLabelColor.withAlphaComponent(0.18)
            row.setAccessibilityHelp(String(localized: "Shows this session", comment: "The accessibility hint of a session row."))
            row.onPress = { [weak self] in self?.onSelect(session.key) }
        } else {
            row.setAccessibilityRole(.staticText)
        }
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
