@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct PopoverContentStackTests {
    @Test("The empty Live screen shows its cards, then the Ended today row, which opens the ended sessions") func emptyLive() throws {
        let sut = PopoverContentStack()
        var shown = 0
        sut.onShowEnded = { shown += 1 }

        sut.display(.live(.empty(cards()), endedToday: endedToday))

        #expect(sut.arrangedSubviews.count == 2)
        let row = try #require(sut.arrangedSubviews.last as? PressableRow)
        #expect(row.accessibilityLabel() == "Ended today, 3 sessions")
        #expect(row.accessibilityHelp() == "Lists today's ended sessions")
        #expect(row.accessibilityRole() == .button)
        row.press()
        #expect(shown == 1)
    }

    @Test("Without sessions ended today there's no Ended today row") func noEndedRow() {
        let sut = PopoverContentStack()

        sut.display(.live(.empty(cards()), endedToday: nil))

        #expect(sut.arrangedSubviews.count == 1)
    }

    @Test("An overview row selects its session") func overviewRow() throws {
        let sut = PopoverContentStack()
        var selected: [Session.Key] = []
        sut.onSelect = { selected.append($0) }

        sut.display(.live(.overview([notes, mail]), endedToday: nil))
        try #require(sut.arrangedSubviews.last as? PressableRow).press()

        #expect(selected == [mail.key])
        #expect(sut.arrangedSubviews.map { $0.accessibilityLabel() } == ["Notes · session 1", "Mail · session 1"])
    }

    @Test("The session in focus can't be selected again") func focusRow() throws {
        let sut = PopoverContentStack()
        var selected: [Session.Key] = []
        sut.onSelect = { selected.append($0) }

        sut.display(.live(.focus(notes), endedToday: nil))
        try #require(sut.arrangedSubviews.first as? PressableRow).press()

        #expect(selected.isEmpty)
        #expect(sut.arrangedSubviews.first?.accessibilityRole() == .staticText)
    }

    @Test("The Ended screen goes back, and says when there are no sessions") func endedScreen() throws {
        let sut = PopoverContentStack()
        var backs = 0
        sut.onBack = { backs += 1 }

        sut.display(.ended(back: "Active sessions", sessions: [], emptyText: "No sessions"))
        let back = try #require(sut.arrangedSubviews.first as? NSButton)
        back.performClick(nil)

        #expect(back.title == "Active sessions")
        #expect((sut.arrangedSubviews.last as? NSTextField)?.stringValue == "No sessions")
        #expect(backs == 1)
    }

    @Test("A selected session shows under its way back, replacing the screen before") func sessionScreen() {
        let sut = PopoverContentStack()
        sut.display(.live(.overview([notes, mail]), endedToday: endedToday))

        sut.display(.session(back: "All sessions", session: notes))

        #expect(sut.arrangedSubviews.count == 2)
        #expect((sut.arrangedSubviews.first as? NSButton)?.title == "All sessions")
        #expect(sut.arrangedSubviews.last?.accessibilityLabel() == "Notes · session 1")
    }

    private let notes = SessionRowViewModel(key: Session.Key(processID: ProcessID(pid: 1), session: "s1"), title: "Notes · session 1")
    private let mail = SessionRowViewModel(key: Session.Key(processID: ProcessID(pid: 2), session: "s1"), title: "Mail · session 1")
    private let endedToday = EndedTodayRowViewModel(
        title: "Ended today", count: "3 sessions", accessibilityLabel: "Ended today, 3 sessions", accessibilityHint: "Lists today's ended sessions")
}
