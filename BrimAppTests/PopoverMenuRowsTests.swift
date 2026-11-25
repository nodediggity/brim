@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct PopoverMenuRowsTests {
    @Test("Quit quits") func quit() {
        let sut = PopoverMenuRows()
        var quits = 0
        sut.onQuit = { quits += 1 }
        sut.display(menu(isDemoRunning: false))

        sut.rows[1].press()

        #expect(quits == 1)
        #expect(sut.rows.map { $0.accessibilityLabel() } == ["Debug", "Quit Brim"])
    }

    @Test("Debug offers Start Demo, a disabled Stop Demo and the latency while no demo runs") func debugIdle() {
        let sut = PopoverMenuRows()

        sut.display(menu(isDemoRunning: false))

        #expect(sut.debugMenu.items.map(\.title) == ["Start Demo", "Stop Demo", "", "Event latency: no live events yet"])
        #expect([0, 1, 3].map { sut.debugMenu.items[$0].isEnabled } == [true, false, false])
        #expect(sut.debugMenu.items[2].isSeparatorItem)
    }

    @Test("Debug's demo items start and stop the demo") func debugDemo() {
        let sut = PopoverMenuRows()
        var calls: [String] = []
        sut.onStartDemo = { calls.append("start") }
        sut.onStopDemo = { calls.append("stop") }
        sut.display(menu(isDemoRunning: true))

        sut.debugMenu.performActionForItem(at: 0)
        sut.debugMenu.performActionForItem(at: 1)

        #expect(sut.debugMenu.items.first?.title == "Restart Demo")
        #expect(sut.debugMenu.items[1].isEnabled)
        #expect(calls == ["start", "stop"])
    }

    private func menu(isDemoRunning: Bool) -> PopoverMenuViewModel {
        PopoverMenuPresenter.map(isDemoRunning: isDemoRunning, latency: LatencyStatistics(), locale: Locale(identifier: "en_US"))
    }
}
