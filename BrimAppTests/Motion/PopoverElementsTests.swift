import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

/// What in the popover is an element across a rebuild, and what value it eases.
@MainActor
final class PopoverElementsTests: XCTestCase {
    func test_sessionList_rollsItsTilesCountsAndItsHeadersAppCardsAndRowsAreElementsARowsCaptionRollingItsCount() {
        let overview = PopoverSamples.overview(sessions: 2)
        let view = SessionListView(tiles: overview.tiles, groups: overview.groups)
        let elements = shownElements(in: view)

        for (index, tile) in overview.tiles.enumerated() {
            XCTAssertEqual(elements["tile-number \(index)"], Double(tile.count))
        }
        for group in overview.groups {
            XCTAssertTrue(elements.keys.contains("simulator \(group.id)"))
            for app in group.apps {
                XCTAssertTrue(elements.keys.contains("app \(app.id)"))
                for row in app.sessions {
                    XCTAssertTrue(elements.keys.contains("session-row \(row.key)"))
                    XCTAssertEqual(elements["session-row-caption \(row.key)"], row.captionCount.map(Double.init))
                }
            }
        }
    }

    func test_sessionRow_isOneElementWhileRespondingAndAnotherShowingTheTimeSinceSoEachFadesIn() throws {
        let row = try XCTUnwrap(PopoverSamples.overview(sessions: 1).groups.first?.apps.first?.sessions.first)
        let responding = shownElements(in: SessionListRowView(row.with(status: .responding("Responding"))))
        let idle = shownElements(in: SessionListRowView(row.with(status: .text("3s ago"))))

        XCTAssertTrue(responding.keys.contains("session-row-responding \(row.key)"))
        XCTAssertTrue(idle.keys.contains("session-row-since \(row.key)"))
        XCTAssertFalse(idle.keys.contains("session-row-responding \(row.key)"))
    }

    func test_focusView_rollsItsNumbersByTheirRoleNotTheirSessionSoASessionTakingOverEasesIntoIt() throws {
        let focus = PopoverSamples.focus(.tripPlanner)
        let elements = shownElements(in: FocusView(focus))
        let other = shownElements(in: FocusView(PopoverSamples.focus(.recipeRemix)))

        XCTAssertEqual(elements["focus-percent"], focus.session.fill.percent.map(Double.init))
        XCTAssertEqual(elements["focus-tokens"], focus.session.fill.tokens.map(Double.init))
        XCTAssertEqual(elements["focus-tokens-left"], focus.session.fill.tokensLeft.map { Double($0.value) })
        let legend = try XCTUnwrap(focus.session.legend)
        XCTAssertTrue(elements.keys.contains("focus-legend"))
        for entry in legend.entries {
            XCTAssertEqual(elements["legend \(entry.part)"], Double(entry.tokens.value))
        }
        XCTAssertTrue(Set(elements.keys).intersection(other.keys).isSuperset(of: ["focus-percent", "focus-tokens", "focus-legend"]))
    }

    func test_focusView_makesItsCardsAndRequestRowsElementsARequestsSpinnerAndItsDurationDifferentOnes() throws {
        let focus = PopoverSamples.focus(.tripPlanner)
        let elements = shownElements(in: FocusView(focus))
        let requests = try XCTUnwrap(focus.requests)

        XCTAssertTrue(elements.keys.contains("focus-requests"))
        for row in requests.rows {
            XCTAssertTrue(elements.keys.contains("request \(row.number)"))
            switch row.time {
            case .responding: XCTAssertTrue(elements.keys.contains("request-responding \(row.number)"))
            case .duration: XCTAssertTrue(elements.keys.contains("request-duration \(row.number)"))
            }
        }
        switch focus.outlook {
        case .turnsLeft(let card):
            XCTAssertTrue(elements.keys.contains("focus-turns-left"))
            XCTAssertEqual(elements["focus-turns"], Double(card.turns))
        case .overflow: XCTAssertTrue(elements.keys.contains("focus-overflow"))
        case nil: break
        }
    }

    func test_focusView_makesAFullWindowsAmountAnotherElementThanThePercentageSoItFadesInInItsPlace() {
        let elements = shownElements(in: FocusView(PopoverSamples.focus(.overflowed)))

        XCTAssertTrue(elements.keys.contains("focus-full"))
        XCTAssertFalse(elements.keys.contains("focus-percent"))
        XCTAssertTrue(elements.keys.contains("focus-overflow"))
    }

    func test_emptyStateCards_areEachTheirOwnElementSoOneFadesInAsAnotherGoes() {
        let listening = cards(simulators: [device("iPhone 17 Pro")])
        let nothing = cards(simulators: []) + cards(sourcesOff: true)
        let keys = (listening + nothing).map { shownElements(in: EmptyStateCardViews.make($0, actions: EmptyStateActions())).keys.sorted() }

        XCTAssertTrue(keys.allSatisfy { $0.count == 1 && $0.first?.hasPrefix("empty-state ") == true })
        XCTAssertEqual(Set(keys.compactMap(\.first)).count, Set((listening + nothing).map(\.kind)).count)
    }

    func test_endedApp_makesItsRelaunchButtonAndSpinnerDifferentElementsFadingWithLayoutTimingAndRevealsItsFailureLine() throws {
        let app = try XCTUnwrap(PopoverSamples.ended().first?.apps.first)
        func elements(_ relaunches: AppRelaunches) -> [String: any ShownElement] {
            let view = SessionListView(tiles: [], groups: PopoverSamples.ended(relaunches: relaunches))
            return Dictionary(descendants(of: view).compactMap { $0 as? any ShownElement }.compactMap { e in e.elementKey.map { ($0, e) } }) { a, _ in
                a
            }
        }
        let ready = elements(PopoverSamples.probeReady)
        let running = elements(PopoverSamples.relaunchRunning)
        let failed = elements(PopoverSamples.relaunchFailed)

        XCTAssertEqual(ready["relaunch \(app.id)"]?.entrance, .fade(.layout))
        XCTAssertEqual(running["relaunch-running \(app.id)"]?.entrance, .fade(.layout))
        XCTAssertNil(running["relaunch \(app.id)"])
        XCTAssertEqual(failed["relaunch-failure \(app.id)"]?.entrance, .reveal(.layout))
        XCTAssertNil(ready["relaunch-failure \(app.id)"])
    }

    // MARK: - Helpers

    /// Each keyed element's value, as the motion reads them.
    private func shownElements(in view: NSView) -> [String: Double?] {
        ([view] + descendants(of: view)).compactMap { $0 as? any ShownElement }.reduce(into: [:]) { elements, element in
            if let key = element.elementKey, elements[key] == nil { elements[key] = element.elementValue }
        }
    }
}

extension SessionListRowViewModel {
    fileprivate func with(status: SessionStatus) -> SessionListRowViewModel {
        SessionListRowViewModel(
            key: key, title: title, glyph: glyph, bar: bar, level: level, caption: caption, captionCount: captionCount,
            captionToolTip: captionToolTip,
            status: status, isHighlighted: isHighlighted, menu: menu, accessibilityLabel: accessibilityLabel, accessibilityHint: accessibilityHint)
    }
}

extension EmptyStateCard {
    fileprivate var kind: String { "\(self)".prefix { $0 != "(" }.description }
}
