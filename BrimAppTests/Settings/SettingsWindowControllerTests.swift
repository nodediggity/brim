@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct SettingsWindowControllerTests {
    @Test("Shows three toolbar tabs, opening on the first") func tabs() throws {
        let sut = SettingsWindowController()

        sut.display(makeSettingsViewModel())

        let tabs = sut.tabs.tabViewItems
        #expect(tabs.map(\.label) == ["Context budget", "Sources", "Privacy & data"])
        #expect(tabs.map { $0.image != nil } == [true, true, true])
        #expect(sut.tabs.tabStyle == .toolbar)
        #expect(sut.tabs.selectedTabViewItemIndex == 0)
    }

    @Test("The window is 520 points wide and fits the tab shown") func size() throws {
        let sut = SettingsWindowController()
        sut.display(makeSettingsViewModel())
        let window = try #require(sut.window)

        sut.tabs.selectedTabViewItemIndex = 0
        let budget = window.contentRect(forFrameRect: window.frame).size
        sut.tabs.selectedTabViewItemIndex = 1
        let sources = window.contentRect(forFrameRect: window.frame).size

        #expect(budget.width == 520)
        #expect(sources.width == 520)
        #expect(sources.height > budget.height)
    }

    @Test("Each tab's controls reach the window's actions") func actions() {
        let sut = SettingsWindowController()
        sut.display(makeSettingsViewModel())
        var asked: [String] = []
        sut.onWarningChange = { asked.append("warning \($0)") }
        sut.onLogSourceEnabled = { asked.append("log \($0)") }
        sut.onRetentionDays = { asked.append("days \($0)") }

        sut.budget.onWarningChange(70)
        sut.sources.onLogSourceEnabled(false)
        sut.data.onRetentionDays(3)

        #expect(asked == ["warning 70", "log false", "days 3"])
    }
}
