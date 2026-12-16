import AppKit
import CoreGraphics
import IOKit.pwr_mgt
import Synchronization
import Testing

/// A window is on screen, and runs its idle animations, only while the display is awake.
enum MainDisplay {
    private static let activity = Mutex<IOPMAssertionID>(0)

    /// Declares the user active, as `caffeinate -u` does, and tells whether the main display is awake within five
    /// seconds.
    static func wake() async -> Bool {
        activity.withLock { id in
            _ = IOPMAssertionDeclareUserActivity("Brim's tests show windows" as CFString, kIOPMUserActiveLocal, &id)
        }
        return await eventually { CGDisplayIsAsleep(CGMainDisplayID()) == 0 }
    }
}

extension Trait where Self == ConditionTrait {
    /// Wakes the display for a test that needs a window on screen, or skips it when the display stays asleep, as with
    /// the lid closed.
    static var displayAwake: Self {
        .enabled("Needs the display awake, to show a window") { await MainDisplay.wake() }
    }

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
