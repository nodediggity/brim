import BrimCore
import CoreGraphics

/// How tall the popover's content is: its measured height up to 560, beyond which it scrolls. A changed screen or
/// Live form takes its new height at once; an update to the same one grows but never shrinks while the popover is
/// open, so a session with fewer rows doesn't make it drop and regrow. Reopening releases the held height.
struct ContentHeight {
    static let maximum: CGFloat = 560

    /// Before the first measurement.
    private(set) var value: CGFloat = 300
    private var layout: Layout?

    /// The screen, and on Live its form.
    enum Layout: Equatable {
        case empty, focus, overview, ended, session

        init(_ content: PopoverContentViewModel) {
            self = switch content {
            case .live(.empty, _): .empty
            case .live(.focus, _): .focus
            case .live(.overview, _): .overview
            case .ended: .ended
            case .session: .session
            }
        }
    }

    mutating func fit(measured: CGFloat, layout: Layout) {
        let fitted = min(measured, Self.maximum)
        value = layout == self.layout ? max(value, fitted) : fitted
        self.layout = layout
    }

    mutating func release(measured: CGFloat) {
        value = min(measured, Self.maximum)
    }
}
