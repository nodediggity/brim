import BrimCore
import Cocoa
import Testing

@testable import BrimApp

/// What in the popover is an element across a rebuild, and what value it eases.
@MainActor
struct PopoverElementsTests {
    @Test("The overview's tiles roll their counts, its headers, app cards and rows are elements, and a row's caption rolls its count")
    func overview() throws {
        let overview = PopoverSamples.overview(sessions: 2)
        let view = SessionListView(tiles: overview.tiles, groups: overview.groups)
        let elements = Self.elements(in: view)

        for (index, tile) in overview.tiles.enumerated() {
            #expect(elements["tile-number \(index)"] == Double(tile.count))
        }
        for group in overview.groups {
            #expect(elements.keys.contains("simulator \(group.id)"))
            for app in group.apps {
                #expect(elements.keys.contains("app \(app.id)"))
                for row in app.sessions {
                    #expect(elements.keys.contains("session-row \(row.key)"))
                    #expect(elements["session-row-caption \(row.key)"] == row.captionCount.map(Double.init))
                }
            }
        }
    }

    @Test("A row's status is one element while responding and another showing the time since, so each fades in")
    func rowStatus() throws {
        let row = try #require(PopoverSamples.overview(sessions: 1).groups.first?.apps.first?.sessions.first)
        let responding = Self.elements(in: SessionListRowView(row.with(status: .responding("Responding"))))
        let idle = Self.elements(in: SessionListRowView(row.with(status: .text("3s ago"))))

        #expect(responding.keys.contains("session-row-responding \(row.key)"))
        #expect(idle.keys.contains("session-row-since \(row.key)"))
        #expect(!idle.keys.contains("session-row-responding \(row.key)"))
    }

    @Test("The focus's numbers roll by their role, not their session, so a session taking over eases into it") func focus() throws {
        let focus = PopoverSamples.focus(.tripPlanner)
        let elements = Self.elements(in: FocusView(focus))
        let other = Self.elements(in: FocusView(PopoverSamples.focus(.recipeRemix)))

        #expect(elements["focus-percent"] == focus.session.fill.percent.map(Double.init))
        #expect(elements["focus-tokens"] == focus.session.fill.tokens.map(Double.init))
        #expect(elements["focus-tokens-left"] == focus.session.fill.tokensLeft.map { Double($0.value) })
        let legend = try #require(focus.session.legend)
        #expect(elements.keys.contains("focus-legend"))
        for entry in legend.entries {
            #expect(elements["legend \(entry.part)"] == Double(entry.tokens.value))
        }
        #expect(Set(elements.keys).intersection(other.keys).isSuperset(of: ["focus-percent", "focus-tokens", "focus-legend"]))
    }

    @Test("The focus's cards and request rows are elements, and a request's spinner and its duration are different ones")
    func focusCards() throws {
        let focus = PopoverSamples.focus(.tripPlanner)
        let elements = Self.elements(in: FocusView(focus))
        let requests = try #require(focus.requests)

        #expect(elements.keys.contains("focus-requests"))
        for row in requests.rows {
            #expect(elements.keys.contains("request \(row.number)"))
            switch row.time {
            case .responding: #expect(elements.keys.contains("request-responding \(row.number)"))
            case .duration: #expect(elements.keys.contains("request-duration \(row.number)"))
            }
        }
        switch focus.outlook {
        case .turnsLeft(let card):
            #expect(elements.keys.contains("focus-turns-left"))
            #expect(elements["focus-turns"] == Double(card.turns))
        case .overflow: #expect(elements.keys.contains("focus-overflow"))
        case nil: break
        }
    }

    @Test("A full window's amount is another element than the percentage, so it fades in in its place") func full() {
        let elements = Self.elements(in: FocusView(PopoverSamples.focus(.overflowed)))

        #expect(elements.keys.contains("focus-full"))
        #expect(!elements.keys.contains("focus-percent"))
        #expect(elements.keys.contains("focus-overflow"))
    }

    @Test("Each kind of empty-state card is its own element, so one fades in as another goes") func emptyStates() {
        let listening = cards(simulators: [device("iPhone 17 Pro")])
        let nothing = cards(simulators: []) + cards(sourcesOff: true)
        let keys = (listening + nothing).map { Self.elements(in: EmptyStateCardViews.make($0, actions: EmptyStateActions())).keys.sorted() }

        #expect(keys.allSatisfy { $0.count == 1 && $0.first?.hasPrefix("empty-state ") == true })
        #expect(Set(keys.compactMap(\.first)).count == Set((listening + nothing).map(\.kind)).count)
    }

    @Test("An app's relaunch button and its spinner are different elements fading with layout timing, and its failure line reveals")
    func relaunch() throws {
        let app = try #require(PopoverSamples.ended().first?.apps.first)
        func elements(_ relaunches: AppRelaunches) -> [String: any ShownElement] {
            let view = SessionListView(tiles: [], groups: PopoverSamples.ended(relaunches: relaunches))
            return Dictionary(descendants(of: view).compactMap { $0 as? any ShownElement }.compactMap { e in e.elementKey.map { ($0, e) } }) { a, _ in
                a
            }
        }
        let ready = elements(PopoverSamples.probeReady)
        let running = elements(PopoverSamples.relaunchRunning)
        let failed = elements(PopoverSamples.relaunchFailed)

        #expect(ready["relaunch \(app.id)"]?.entrance == .fade(.layout))
        #expect(running["relaunch-running \(app.id)"]?.entrance == .fade(.layout))
        #expect(running["relaunch \(app.id)"] == nil)
        #expect(failed["relaunch-failure \(app.id)"]?.entrance == .reveal(.layout))
        #expect(ready["relaunch-failure \(app.id)"] == nil)
    }

    /// Each keyed element's value, as the motion reads them.
    static func elements(in view: NSView) -> [String: Double?] {
        ([view] + descendants(of: view)).compactMap { $0 as? any ShownElement }.reduce(into: [:]) { elements, element in
            if let key = element.elementKey, elements[key] == nil { elements[key] = element.elementValue }
        }
    }
}

extension SessionListRowViewModel {
    func with(status: SessionStatus) -> SessionListRowViewModel {
        SessionListRowViewModel(
            key: key, title: title, glyph: glyph, bar: bar, level: level, caption: caption, captionCount: captionCount,
            captionToolTip: captionToolTip,
            status: status, isHighlighted: isHighlighted, menu: menu, accessibilityLabel: accessibilityLabel, accessibilityHint: accessibilityHint)
    }
}

extension EmptyStateCard {
    fileprivate var kind: String { "\(self)".prefix { $0 != "(" }.description }
}
