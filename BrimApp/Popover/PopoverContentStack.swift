import BrimCore
import Cocoa

final class PopoverContentStack: NSStackView, PopoverContentView {
    var onSelect: (Session.Key) -> Void = { _ in }
    var onSessionAction: (SessionMenuItem.Action, Session.Key) -> Void = { _, _ in }
    var onFilter: (SessionFilter?) -> Void = { _ in }
    var onRelaunch: (AppRelaunchTarget) -> Void = { _ in }
    var onDismissRelaunch: (ProcessID) -> Void = { _ in }
    /// The rename field's name was committed, or the edit cancelled.
    var onCommitRename: (String) -> Void = { _ in }
    var onCancelRename: () -> Void = {}
    var onShowEnded: () -> Void = {}
    var onBack: () -> Void = {}
    var onOpenInspector: (Session.Key) -> Void = { _ in }
    var emptyStateActions = EmptyStateActions()
    private(set) var shown: PopoverContentViewModel?
    var motion = MotionPlayer()
    var clock: () -> CFTimeInterval = CACurrentMediaTime
    var postAccessibility: AccessibilityPost = NSAccessibility.post
    /// The last navigation's slide, which views rebuilt during it carry on.
    private var slide: (began: CFTimeInterval, side: CGFloat)?
    /// What's typed in the rename field, kept as the screen is redrawn while the session is renamed.
    private var renameDraft: (key: Session.Key, text: String, selection: NSRange)?

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 10
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: PopoverContentViewModel) {
        let change = shown.map { PopoverContentChange(from: $0, to: viewModel) }
        // Only on the same screen: a failure shown again as the user comes back to it is read with the screen.
        if change == .updated { announce(viewModel.announcements(since: shown), with: postAccessibility) }
        shown = viewModel
        let picture = if case .navigated = change, motion.animates(self, as: .layout) { MotionPlayer.picture(of: self) } else { NSView?.none }
        // Only an update of the same screen moves its elements.
        let elements = change == .updated ? ShownElementsMotion.read(in: self, motion: motion) : nil
        let focused = (window?.firstResponder as? PressableRow).flatMap { $0.isDescendant(of: self) ? $0.accessibilityIdentifier() : nil }
        let views: [NSView] =
            switch viewModel {
            case .live(let live, let endedToday):
                liveViews(live) + (endedToday.map { [endedTodayRow($0)] } ?? [])
            case .ended(let back, let groups, let emptyText):
                [backButton(back)] + (groups.isEmpty ? [] : [list(tiles: [], groups: groups)])
                    + (emptyText.map { [NSTextField.label($0, .callout, color: .secondaryLabelColor)] } ?? [])
            case .session(let back, let focus):
                [backButton(back), focusView(focus)]
            }
        setViews(views, in: .top)
        for view in views where !(view is NSButton) && !(view is NSTextField) {
            view.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        }
        focusRenameField(in: views)
        animate(views, change: change, leaving: picture, elements: elements)
        if change == .updated, let focused, let row = row(identified: focused, in: self) { window?.makeFirstResponder(row) }
        if case .navigated = change, let first = views.first { postAccessibility(self, .layoutChanged, [.uiElements: [first]]) }
    }

    /// The row a redrawn screen shows in the focused one's place.
    private func row(identified identifier: String, in view: NSView) -> PressableRow? {
        if let row = view as? PressableRow, row.accessibilityIdentifier() == identifier { return row }
        return view.subviews.lazy.compactMap { self.row(identified: identifier, in: $0) }.first
    }

    private func animate(_ views: [NSView], change: PopoverContentChange?, leaving picture: NSView?, elements: ShownElementsMotion.Shown?) {
        switch change {
        case .navigated(let deeper):
            let side: CGFloat = deeper ? 14 : -14
            slide = (clock(), side)
            for view in views { motion.play(.appear(from: .init(x: side, y: 0)), on: view, as: .layout) }
            if let picture { motion.playExit(of: picture, over: self, to: .init(x: -side, y: 0), as: .layout) }
        case .reformed:
            for view in views { motion.play(.appear(from: nil), on: view, as: .live) }
        case .updated:
            guard let slide, let timing = motion.timing(of: .layout), clock() - slide.began < timing.length else {
                // Laid out first, so what eases starts from where it now is.
                guard let elements else { return }
                layoutSubtreeIfNeeded()
                return ShownElementsMotion.play(from: elements, in: self, motion: motion)
            }
            for view in views { motion.play(.appear(from: .init(x: slide.side, y: 0)), on: view, as: .layout, startedAt: slide.began) }
        case nil:
            break
        }
    }

    /// Edits in the rename field, its draft's selection restored; without one the draft is dropped.
    private func focusRenameField(in views: [NSView]) {
        guard let field = views.lazy.compactMap({ ($0 as? FocusView)?.renameField }).first else {
            renameDraft = nil
            return
        }
        // Read before focusing, as the field selects its text when it takes focus and reports that.
        let selection = renameDraft?.selection ?? NSRange(location: field.stringValue.utf16.count, length: 0)
        guard let window, window.makeFirstResponder(field) else { return }
        field.currentEditor()?.selectedRange = selection
    }

    private func liveViews(_ live: PopoverContentViewModel.Live) -> [NSView] {
        switch live {
        case .empty(let cards): cards.map { EmptyStateCardViews.make($0, actions: emptyStateActions) }
        case .overview(let overview): [list(tiles: overview.tiles, groups: overview.groups)]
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
        view.onOpenInspector = { [weak self] in self?.onOpenInspector(key) }
        if let field = view.renameField {
            if let draft = renameDraft, draft.key == key {
                field.stringValue = draft.text
            } else {
                renameDraft = nil
            }
            field.onEdit = { [weak self] in self?.renameDraft = (key, $0, $1) }
            field.onCommit = { [weak self] in
                self?.renameDraft = nil
                self?.onCommitRename($0)
            }
            field.onCancel = { [weak self] in
                self?.renameDraft = nil
                self?.onCancelRename()
            }
        }
        return view
    }

    private func list(tiles: [SummaryTileViewModel], groups: [SimulatorGroupViewModel]) -> NSView {
        let list = SessionListView(tiles: tiles, groups: groups)
        list.onSelect = { [weak self] in self?.onSelect($0) }
        list.onAction = { [weak self] in self?.onSessionAction($0, $1) }
        list.onFilter = { [weak self] in self?.onFilter($0) }
        list.onRelaunch = { [weak self] in self?.onRelaunch($0) }
        list.onDismissRelaunch = { [weak self] in self?.onDismissRelaunch($0) }
        return list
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
        row.setAccessibilityIdentifier("ended today")
        return row
    }
}
