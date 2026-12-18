import AppKit
import Testing

extension Trait where Self == ConditionTrait {
    /// Skips a test of what runs only with Reduce Motion off, which a view reads from the system, when it's on, as on
    /// GitHub's machines.
    static var reduceMotionOff: Self {
        .enabled("Needs Reduce Motion off, to run idle animations") { @MainActor in !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    }
}

/// `frame` from the main screen's visible frame's bottom left, requiring it to fit there, so AppKit keeps a window at
/// it on a screen as small as 1024 × 768.
@MainActor
func onScreen(_ frame: NSRect) throws -> NSRect {
    let visible = try #require(NSScreen.main?.visibleFrame)
    let placed = frame.offsetBy(dx: visible.minX, dy: visible.minY)
    try #require(visible.contains(placed), "\(placed) doesn't fit on the main screen's \(visible)")
    return placed
}
