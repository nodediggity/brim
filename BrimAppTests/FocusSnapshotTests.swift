@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

/// The focus layout as the POC renders it: a named chat answering, and a session that ran out of context.
@MainActor
final class FocusSnapshotTests: XCTestCase {
    func test_respondingChatWithItsParts() {
        assert(FocusSamples.focus(FocusSamples.tripPlanner, name: "Trip planner chat"), named: "focus-responding")
    }

    func test_overflowedSession() {
        assert(FocusSamples.focus(FocusSamples.overflowed), named: "focus-overflow")
    }

    // MARK: - Helpers

    private func assert(_ viewModel: FocusViewModel, named name: String, record: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        assertSnapshots(of: { FocusView(viewModel) }, width: 340, named: name, record: record, file: file, line: line)
    }
}
