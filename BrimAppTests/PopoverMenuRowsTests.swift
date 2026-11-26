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

    private func menu() -> PopoverMenuViewModel {
        PopoverMenuPresenter.map(latency: LatencyStatistics(), locale: Locale(identifier: "en_US"))
    }
}
