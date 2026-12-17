import BrimCore
import XCTest

final class PopoverNavigationTests: XCTestCase {
    func test_select_showsTheSessionAndGoingBackReturnsToLive() {
        let aggregator = makeAggregator(applying: [
            makeEvent(makeSessionStarted("s1"), timestamp: nowMs), makeEvent(makeSessionStarted("s2"), timestamp: nowMs),
        ])
        let selected = aggregator.sessionsByRecentActivity[1]
        var sut = PopoverNavigation()

        sut.select(selected.key)
        XCTAssertEqual(screen(of: sut, aggregator), .session(selected, back: .live))
        XCTAssertTrue(sut.goBack(from: screen(of: sut, aggregator)))

        XCTAssertNil(sut.selectedSession)
        guard case .live(.overview, _) = screen(of: sut, aggregator) else { return XCTFail("Got \(screen(of: sut, aggregator))") }
    }

    func test_goBack_fromASessionOpenedFromTheEndedScreenReturnsThereThenToLive() {
        let aggregator = makeAggregator(applying: [makeEvent(makeSessionStarted("s1"), timestamp: startOfDayMs + 1)])
        let ended = aggregator.sessionsByRecentActivity[0]
        var sut = PopoverNavigation()

        sut.showEndedSessions()
        XCTAssertEqual(screen(of: sut, aggregator), .ended([ended]))
        sut.select(ended.key)
        XCTAssertEqual(screen(of: sut, aggregator), .session(ended, back: .ended))
        XCTAssertTrue(sut.goBack(from: screen(of: sut, aggregator)))
        XCTAssertEqual(screen(of: sut, aggregator), .ended([ended]))
        XCTAssertTrue(sut.goBack(from: screen(of: sut, aggregator)))

        XCTAssertFalse(sut.isShowingEndedSessions)
        XCTAssertEqual(screen(of: sut, aggregator), .live(.empty, endedToday: 1))
        XCTAssertFalse(sut.goBack(from: screen(of: sut, aggregator)), "Expected nowhere to go back to from live")
    }

    func test_goBack_withASelectionWhoseSessionHasGoneLeavesTheEndedScreen() {
        let aggregator = SessionAggregator()
        var sut = PopoverNavigation()
        sut.showEndedSessions()
        sut.select(Session.Key(processID: ProcessID(pid: 1), session: "gone"))

        XCTAssertTrue(sut.goBack(from: screen(of: sut, aggregator)))

        XCTAssertNil(sut.selectedSession)
        XCTAssertFalse(sut.isShowingEndedSessions)
    }

    func test_filter_keepsTheChosenFilterAndSaysWhetherItChanged() {
        var sut = PopoverNavigation()

        XCTAssertTrue(sut.filter(.critical))
        XCTAssertFalse(sut.filter(.critical), "Expected no change for the filter already in use")
        XCTAssertEqual(sut.sessionFilter, .critical)
        XCTAssertTrue(sut.filter(nil))
        XCTAssertNil(sut.sessionFilter)
    }

    func test_startRenaming_showsTheSessionAloneEditingIt() {
        var sut = PopoverNavigation()

        sut.startRenaming(key)

        XCTAssertEqual(sut.selectedSession, key)
        XCTAssertEqual(sut.renamingSession, key)
    }

    func test_stopRenaming_givesTheSessionBeingRenamedAndEndsTheEdit() {
        var sut = PopoverNavigation()
        XCTAssertNil(sut.stopRenaming())

        sut.startRenaming(key)

        XCTAssertEqual(sut.stopRenaming(), key)
        XCTAssertNil(sut.renamingSession)
        XCTAssertEqual(sut.selectedSession, key, "Expected the session still shown")
    }

    func test_nameChanged_endsAnEditOnlyOverThatSessionsName() {
        var sut = PopoverNavigation()
        sut.startRenaming(key)

        sut.nameChanged(for: Session.Key(pid: 1, session: "other"))
        XCTAssertEqual(sut.renamingSession, key)

        sut.nameChanged(for: key)
        XCTAssertNil(sut.renamingSession)
    }

    func test_endRenaming_keepsTheEditOnlyWhileTheScreenShowsItsSessionAlone() {
        let session = makeMeasuredSession(key, tokens: nil)
        let other = makeMeasuredSession(Session.Key(pid: 1, session: "other"), tokens: nil)
        var sut = PopoverNavigation()
        sut.startRenaming(key)

        sut.endRenaming(unlessShowing: .session(session, back: .live))
        XCTAssertEqual(sut.renamingSession, key)

        for screen: PopoverScreen in [.session(other, back: .live), .ended([session]), .live(.overview([session]), endedToday: 0)] {
            var editing = sut
            editing.endRenaming(unlessShowing: screen)
            XCTAssertNil(editing.renamingSession, "On \(screen)")
        }
    }

    func test_screen_ofASelectedSessionDoesntReadTheSessions() {
        let aggregator = makeAggregator(applying: [makeEvent(makeSessionStarted("s1"), timestamp: nowMs)])
        var sut = PopoverNavigation()
        sut.select(aggregator.sessionsByRecentActivity[0].key)
        var read = 0
        func sessions() -> [Session] {
            read += 1
            return aggregator.sessionsByRecentActivity
        }

        _ = sut.screen(sessions: sessions(), session: aggregator.session, now: nowMs, startOfDay: startOfDayMs)

        XCTAssertEqual(read, 0)
    }

    // MARK: - Helpers

    /// 08:00 UTC.
    private let nowMs: Double = 1_800_000_000_000
    private var startOfDayMs: Double { nowMs - 8 * 3_600_000 }
    private let key = Session.Key(pid: 1, session: "s1")

    private func screen(of navigation: PopoverNavigation, _ aggregator: SessionAggregator) -> PopoverScreen {
        navigation.screen(sessions: aggregator.sessionsByRecentActivity, session: aggregator.session, now: nowMs, startOfDay: startOfDayMs)
    }
}
