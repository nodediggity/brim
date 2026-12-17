import BrimCore
import CoreGraphics

/// How tall the popover's content is: its measured height up to 560, or less where the screen has less room, beyond
/// which it scrolls. A changed screen or Live form takes its new height at once; an update to the same one grows but
/// never shrinks while the popover is open, so a session with fewer rows doesn't make it drop and regrow. Reopening
/// releases the held height and sets the room afresh.
struct ContentHeight {
    static let maximum: CGFloat = 560

    /// Before the first measurement.
    private(set) var value: CGFloat = 300
    private var layout: Layout?
    private var limit = Self.maximum

    /// The screen, and on Live its form and the chosen tile.
    enum Layout: Equatable {
        case empty, ended, session
        case overview(chosenTile: Int?)

        init(_ content: PopoverContentViewModel) {
            self =
                switch content {
                case .live(.empty, _): .empty
                case .live(.overview(let overview), _): .overview(chosenTile: overview.tiles.firstIndex(where: \.isChosen))
                case .ended: .ended
                case .session: .session
                }
        }
    }

    mutating func fit(measured: CGFloat, layout: Layout) {
        let fitted = min(measured, limit)
        value = layout == self.layout ? max(value, fitted) : fitted
        self.layout = layout
    }

    mutating func release(measured: CGFloat, limit: CGFloat = Self.maximum) {
        self.limit = max(0, min(limit, Self.maximum))
        value = min(measured, self.limit)
    }
}
