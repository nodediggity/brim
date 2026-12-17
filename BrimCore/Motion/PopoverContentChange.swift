/// How the popover's content changed, which decides how it moves.
public enum PopoverContentChange: Equatable, Sendable {
    /// The user went to another screen.
    case navigated(deeper: Bool)
    /// The live screen went between its empty states and the overview.
    case reformed
    /// The same screen and form show something new.
    case updated

    public init(from shown: PopoverContentViewModel, to new: PopoverContentViewModel) {
        switch (shown, new) {
        case (.live(let shown, _), .live(let new, _)):
            self = shown.isEmpty == new.isEmpty ? .updated : .reformed
        case (.ended, .ended), (.session, .session):
            self = .updated
        default:
            self = .navigated(deeper: new.depth > shown.depth)
        }
    }
}

extension PopoverContentViewModel {
    /// How far the screen is from the live one: Ended, then a session, lie deeper.
    fileprivate var depth: Int {
        switch self {
        case .live: 0
        case .ended: 1
        case .session: 2
        }
    }
}

extension PopoverContentViewModel.Live {
    fileprivate var isEmpty: Bool {
        if case .empty = self { true } else { false }
    }
}
