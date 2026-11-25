@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

@MainActor
final class EmptyStateCardsSnapshotTests: XCTestCase {
    func test_modelUnavailable() {
        assert(cards(host: .unavailable(.appleIntelligenceNotEnabled))[0], named: "empty-model-unavailable")
    }

    func test_versionMismatch() {
        assert(cards(simulators: [device("iPhone 17 Pro", runtime: "iOS-26-5")])[0], named: "empty-version-mismatch")
    }

    func test_listening() {
        assert(cards(simulators: [device("iPhone 17 Pro")])[0], named: "empty-listening-one")
        assert(cards(simulators: [device("iPhone 17 Pro"), device("iPad Air 11-inch (M3)")])[0], named: "empty-listening-several")
    }

    func test_nothingToWatch() {
        assert(cards()[0], named: "empty-nothing-to-watch")
    }

    // MARK: - Helpers

    /// Compares the card's light and dark snapshots, at the content's 340, with the stored ones, or records them when
    /// `record` is set.
    private func assert(_ card: EmptyStateCard, named name: String, record: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        for (scheme, appearance) in [("light", NSAppearance.light), ("dark", .dark)] {
            let view = EmptyStateCardViews.make(card, actions: EmptyStateActions())
            let snapshot = snapshot(of: view, width: 340, appearance: appearance), name = "\(name)-\(scheme)"
            if record {
                self.record(snapshot: snapshot, named: name, file: file, line: line)
            } else {
                assert(snapshot: snapshot, named: name, file: file, line: line)
            }
        }
    }
}
