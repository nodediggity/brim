import AppKit
import XCTest

/// `frame` from the main screen's visible frame's bottom left, requiring it to fit there, so AppKit keeps a window at
/// it on a screen as small as 1024 × 768.
@MainActor
func onScreen(_ frame: NSRect, file: StaticString = #filePath, line: UInt = #line) throws -> NSRect {
    let visible = try XCTUnwrap(NSScreen.main?.visibleFrame, file: file, line: line)
    let placed = frame.offsetBy(dx: visible.minX, dy: visible.minY)
    return try XCTUnwrap(visible.contains(placed) ? placed : nil, "\(placed) doesn't fit on the main screen's \(visible)", file: file, line: line)
}
