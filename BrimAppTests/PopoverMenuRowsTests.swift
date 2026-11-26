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
        sut.display(menu())

        sut.rows[1].press()

        #expect(quits == 1)
        #expect(sut.rows.map { $0.accessibilityLabel() } == ["Debug", "Quit Brim"])
    }

    @Test("Debug shows the latency alone") func debugLatency() {
        let sut = PopoverMenuRows()

        sut.display(menu())

        #expect(sut.debugMenu.items.map(\.title) == ["Event latency: no live events yet"])
        #expect(sut.debugMenu.items.first?.isEnabled == false)
    }

    @Test("A new latency replaces the one shown") func debugLatencyUpdates() {
        let sut = PopoverMenuRows()
        var latency = LatencyStatistics()
        latency.add(12)

        sut.display(menu())
        sut.display(menu(latency: latency))

        #expect(sut.debugMenu.items.map(\.title) == ["Event latency p50 12 ms · p95 12 ms (n=1)"])
    }

    private func menu(latency: LatencyStatistics = LatencyStatistics()) -> PopoverMenuViewModel {
        PopoverMenuPresenter.map(latency: latency, locale: Locale(identifier: "en_US"))
    }
}
