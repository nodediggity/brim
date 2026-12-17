import BrimCore
import Cocoa
import Testing

@testable import BrimApp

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

    @Test("The window is titled with the tab shown, as VoiceOver names it") func title() throws {
        let sut = SettingsWindowController()
        sut.display(makeSettingsViewModel())
        let window = try #require(sut.window)
        #expect(window.title == "Context budget")

        sut.showPrivacy()

        #expect(window.title == "Privacy & data")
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
}
