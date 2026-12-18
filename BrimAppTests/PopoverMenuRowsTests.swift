import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class PopoverMenuRowsTests: XCTestCase {
    func test_press_onSettingsOpensSettingsAndOnQuitQuits() {
        let sut = makeSUT()
        var pressed: [String] = []
        sut.onShowSettings = { pressed.append("settings") }
        sut.onQuit = { pressed.append("quit") }
        sut.display(menu())

        sut.rows[3].press()
        sut.rows[5].press()

        XCTAssertEqual(pressed, ["settings", "quit"])
        XCTAssertEqual(
            sut.rows.map { $0.accessibilityLabel() }, ["Open Inspector", "Compare Runs…", "Export Session…", "Settings…", "Debug", "Quit Brim"])
    }

    func test_openInspector_pressedOrByCommandIOpensTheInspector() {
        let sut = makeSUT()
        var opened = 0
        sut.onOpenInspector = { opened += 1 }
        sut.display(menu())

        sut.rows[0].press()
        XCTAssertTrue(sut.performKeyEquivalent(with: commandI()))
        XCTAssertTrue(sut.performKeyEquivalent(with: commandI(modifierFlags: [.command, .capsLock])))

        XCTAssertEqual(opened, 3)
    }

    func test_openInspector_withoutASessionIsDimmedAndDoesNothing() {
        let sut = makeSUT()
        var opened = 0
        sut.onOpenInspector = { opened += 1 }
        sut.display(menu(canOpenInspector: false))

        sut.rows[0].press()
        _ = sut.performKeyEquivalent(with: commandI())

        XCTAssertEqual(opened, 0)
        XCTAssertEqual(sut.rows[0].alphaValue, 0.45)
        XCTAssertFalse(sut.rows[0].isAccessibilityEnabled())
    }

    func test_compareRuns_pressedOrByCommandKOpensCompare() {
        let sut = makeSUT()
        var opened = 0
        sut.onCompare = { opened += 1 }
        sut.display(menu())

        sut.rows[1].press()
        XCTAssertTrue(sut.performKeyEquivalent(with: command("k")))

        XCTAssertEqual(opened, 2)
        XCTAssertEqual(sut.rows[1].toolTip, "Compare two runs, e.g. before and after a prompt change.")
    }

    func test_compareRuns_withoutTwoRunsToCompareIsDimmedAndDoesNothing() {
        let sut = makeSUT()
        var opened = 0
        sut.onCompare = { opened += 1 }
        sut.display(menu(canCompare: false))

        sut.rows[1].press()
        _ = sut.performKeyEquivalent(with: command("k"))

        XCTAssertEqual(opened, 0)
        XCTAssertFalse(sut.rows[1].isAccessibilityEnabled())
    }

    func test_exportSession_pressedOrByCommandEExports() {
        let sut = makeSUT()
        var exported = 0
        sut.onExport = { exported += 1 }
        sut.display(menu())

        sut.rows[2].press()
        XCTAssertTrue(sut.performKeyEquivalent(with: command("e")))

        XCTAssertEqual(exported, 2)
        XCTAssertEqual(sut.rows[2].toolTip, "Save this session's events and a readable summary.")
    }

    func test_exportSession_withoutASessionIsDimmedAndDoesNothing() {
        let sut = makeSUT()
        var exported = 0
        sut.onExport = { exported += 1 }
        sut.display(menu(canOpenInspector: false))

        sut.rows[2].press()
        _ = sut.performKeyEquivalent(with: command("e"))

        XCTAssertEqual(exported, 0)
        XCTAssertFalse(sut.rows[2].isAccessibilityEnabled())
    }

    func test_commandI_whileTheRowsAreHiddenAsWhenThePopoverHasGrownDoesNothing() {
        let sut = makeSUT()
        var opened = 0
        sut.onOpenInspector = { opened += 1 }
        sut.display(menu())
        sut.isHidden = true

        _ = sut.performKeyEquivalent(with: commandI())

        XCTAssertEqual(opened, 0)
    }

    func test_debugMenu_showsTheLatencyAlone() {
        let sut = makeSUT()

        sut.display(menu())

        XCTAssertEqual(sut.debugMenu.items.map(\.title), ["Event latency: no live events yet"])
        XCTAssertEqual(sut.debugMenu.items.first?.isEnabled, false)
    }

    func test_debugMenu_replacesTheLatencyShownWithANewOne() {
        let sut = makeSUT()
        var latency = LatencyStatistics()
        latency.add(12)

        sut.display(menu())
        sut.display(menu(latency: latency))

        XCTAssertEqual(sut.debugMenu.items.map(\.title), ["Event latency p50 12 ms · p95 12 ms (n=1)"])
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> PopoverMenuRows {
        let sut = PopoverMenuRows()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private func menu(latency: LatencyStatistics = LatencyStatistics(), canOpenInspector: Bool = true, canCompare: Bool = true)
        -> PopoverMenuViewModel
    {
        PopoverMenuPresenter.map(latency: latency, canOpenInspector: canOpenInspector, canCompare: canCompare, locale: Locale(identifier: "en_US"))
    }

    private func commandI(modifierFlags: NSEvent.ModifierFlags = .command) -> NSEvent {
        command("i", modifierFlags: modifierFlags)
    }

    private func command(_ key: String, modifierFlags: NSEvent.ModifierFlags = .command) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifierFlags, timestamp: 0, windowNumber: 0, context: nil, characters: key,
            charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0)!
    }
}
