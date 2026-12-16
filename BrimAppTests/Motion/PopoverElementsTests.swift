@testable import BrimApp
import BrimCore
import Cocoa
import Testing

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
            key: key, title: title, glyph: glyph, bar: bar, level: level, caption: caption, captionCount: captionCount, captionToolTip: captionToolTip,
            status: status, isHighlighted: isHighlighted, menu: menu, accessibilityLabel: accessibilityLabel, accessibilityHint: accessibilityHint)
    }
}
