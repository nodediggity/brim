import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

/// The focus layout: a named chat answering, renamed, a session that ran out of context, and one whose latest request failed.
@MainActor
final class FocusSnapshotTests: XCTestCase {
    override func setUpWithError() throws {
        try skipUnlessTheMainDisplayIs2x()
    }

    func test_respondingChatWithItsParts() {
        assert(PopoverSamples.focus(.tripPlanner, name: "Trip planner chat"), named: "focus-responding")
    }

    func test_overflowedSession() {
        assert(PopoverSamples.focus(.overflowed), named: "focus-overflow")
    }

    func test_failedRequest() {
        assert(PopoverSamples.focus(.failed), named: "focus-failed")
    }

    func test_renaming() {
        assert(PopoverSamples.focus(.tripPlanner, name: "Trip planner chat", renaming: true), named: "focus-renaming")
    }

    // MARK: - Helpers

    private func assert(_ viewModel: FocusViewModel, named name: String, record: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        assertSnapshots(of: { FocusView(viewModel) }, width: 340, named: name, record: record, file: file, line: line)
    }
}
