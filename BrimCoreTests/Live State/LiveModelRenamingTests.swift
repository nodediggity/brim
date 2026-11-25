import BrimCore
import Foundation
import XCTest

@MainActor
final class LiveModelRenamingTests: XCTestCase {
    func test_startRenaming_theSessionInFocusEditsItWhereItIs() {
        let sut = makeSUT()
        let key = start("s1", in: sut)
        var changes = 0
        sut.onChange = { changes += 1 }

        sut.startRenaming(key)

        XCTAssertEqual(sut.renamingSession, key)
        XCTAssertNil(sut.selectedSession)
        XCTAssertEqual(changes, 1)
    }

    func test_startRenaming_aListedSessionOpensItAlreadyEditing() {
        let sut = makeSUT()
        let first = start("s1", in: sut)
        _ = start("s2", in: sut)

        sut.startRenaming(first)

        XCTAssertEqual(sut.selectedSession, first)
        XCTAssertEqual(sut.renamingSession, first)
    }

    func test_startRenaming_aFoldedCopyEditsTheSessionItWasFoldedInto() {
        let sut = makeSUT()
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        linked.events.forEach(sut.apply)
        sut.select(linked.probe)

        sut.startRenaming(linked.log)

        XCTAssertEqual(sut.renamingSession, linked.probe)
        XCTAssertEqual(sut.selectedSession, linked.probe)
    }

    func test_commitRenaming_namesTheSessionAndStopsEditing() {
        let sut = makeSUT()
        let key = start("s1", in: sut)
        sut.startRenaming(key)

        sut.commitRenaming(to: "  Checkout  ")

        XCTAssertEqual(sut.name(for: key), "Checkout")
        XCTAssertNil(sut.renamingSession)
    }

    func test_commitRenaming_anEmptyNameRestoresTheDefaultTitle() {
        let sut = makeSUT()
        let key = start("s1", in: sut)
        sut.rename(key, to: "Checkout")
        sut.startRenaming(key)

        sut.commitRenaming(to: "")

        XCTAssertNil(sut.name(for: key))
    }

    func test_cancelRenaming_keepsTheNameAndTheScreen() {
        let sut = makeSUT()
        let first = start("s1", in: sut)
        _ = start("s2", in: sut)
        sut.rename(first, to: "Checkout")
        sut.startRenaming(first)

        sut.cancelRenaming()

        XCTAssertNil(sut.renamingSession)
        XCTAssertEqual(sut.name(for: first), "Checkout")
        XCTAssertEqual(sut.selectedSession, first)
    }

    func test_commitRenaming_withoutAnEditDoesNothing() {
        let sut = makeSUT()
        let key = start("s1", in: sut)
        var changes = 0
        sut.onChange = { changes += 1 }

        sut.commitRenaming(to: "Checkout")

        XCTAssertNil(sut.name(for: key))
        XCTAssertEqual(changes, 0)
    }

    func test_renaming_endsWhenTheScreenChanges() {
        let sut = makeSUT()
        let first = start("s1", in: sut)
        _ = start("s2", in: sut)

        sut.startRenaming(first)
        sut.goBack()
        XCTAssertNil(sut.renamingSession)

        let focused = makeSUT()
        let only = start("s1", in: focused)
        focused.startRenaming(only)
        focused.showEndedSessions()
        XCTAssertNil(focused.renamingSession)
    }

    func test_renaming_endsOnceTheSessionIsNoLongerInFocus() {
        let sut = makeSUT()
        let key = start("s1", in: sut)
        sut.startRenaming(key)

        _ = start("s2", in: sut)
        XCTAssertNil(sut.renamingSession)

        sut.select(key)
        XCTAssertNil(sut.renamingSession, "Still editing once the session is shown alone again")
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000

    /// Starts a session now and gives its key.
    private func start(_ id: SessionID, in sut: LiveModel) -> Session.Key {
        sut.apply(makeEvent(makeSessionStarted(id), timestamp: nowMs))
        return sut.aggregator.sessionsByRecentActivity.first { $0.key.session == id }!.key
    }

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> LiveModel {
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let sut = LiveModel(menuBar: MenuBarGlyphViewSpy(), now: { time.now() })
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
