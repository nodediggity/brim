import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct PopoverMenuRowsTests {
    @Test("Settings… opens Settings, and Quit quits") func settingsAndQuit() {
        let sut = PopoverMenuRows()
        var pressed: [String] = []
        sut.onShowSettings = { pressed.append("settings") }
        sut.onQuit = { pressed.append("quit") }
        sut.display(menu())

        sut.rows[3].press()
        sut.rows[5].press()

        #expect(pressed == ["settings", "quit"])
        #expect(
            sut.rows.map { $0.accessibilityLabel() } == ["Open Inspector", "Compare Runs…", "Export Session…", "Settings…", "Debug", "Quit Brim"])
    }

    @Test("Open Inspector, pressed or by ⌘I, opens the inspector") func openInspector() {
        let sut = PopoverMenuRows()
        var opened = 0
        sut.onOpenInspector = { opened += 1 }
        sut.display(menu())

        sut.rows[0].press()
        #expect(sut.performKeyEquivalent(with: commandI()))
        #expect(sut.performKeyEquivalent(with: commandI(modifierFlags: [.command, .capsLock])))

        #expect(opened == 3)
    }

    @Test("Without a session, Open Inspector is dimmed and does nothing") func openInspectorDisabled() {
        let sut = PopoverMenuRows()
        var opened = 0
        sut.onOpenInspector = { opened += 1 }
        sut.display(menu(canOpenInspector: false))

        sut.rows[0].press()
        _ = sut.performKeyEquivalent(with: commandI())

        #expect(opened == 0)
        #expect(sut.rows[0].alphaValue == 0.45)
        #expect(sut.rows[0].isAccessibilityEnabled() == false)
    }

    @Test("Compare Runs…, pressed or by ⌘K, opens Compare") func compare() {
        let sut = PopoverMenuRows()
        var opened = 0
        sut.onCompare = { opened += 1 }
        sut.display(menu())

        sut.rows[1].press()
        #expect(sut.performKeyEquivalent(with: command("k")))

        #expect(opened == 2)
        #expect(sut.rows[1].toolTip == "Compare two runs, e.g. before and after a prompt change.")
    }

    @Test("Without two runs to compare, Compare Runs… is dimmed and does nothing") func compareDisabled() {
        let sut = PopoverMenuRows()
        var opened = 0
        sut.onCompare = { opened += 1 }
        sut.display(menu(canCompare: false))

        sut.rows[1].press()
        _ = sut.performKeyEquivalent(with: command("k"))

        #expect(opened == 0)
        #expect(sut.rows[1].isAccessibilityEnabled() == false)
    }

    @Test("Export Session…, pressed or by ⌘E, exports") func export() {
        let sut = PopoverMenuRows()
        var exported = 0
        sut.onExport = { exported += 1 }
        sut.display(menu())

        sut.rows[2].press()
        #expect(sut.performKeyEquivalent(with: command("e")))

        #expect(exported == 2)
        #expect(sut.rows[2].toolTip == "Save this session's events and a readable summary.")
    }

    @Test("Without a session, Export Session… is dimmed and does nothing") func exportDisabled() {
        let sut = PopoverMenuRows()
        var exported = 0
        sut.onExport = { exported += 1 }
        sut.display(menu(canOpenInspector: false))

        sut.rows[2].press()
        _ = sut.performKeyEquivalent(with: command("e"))

        #expect(exported == 0)
        #expect(sut.rows[2].isAccessibilityEnabled() == false)
    }

    @Test("⌘I does nothing while the rows are hidden, as when the popover has grown") func commandIWhileHidden() {
        let sut = PopoverMenuRows()
        var opened = 0
        sut.onOpenInspector = { opened += 1 }
        sut.display(menu())
        sut.isHidden = true

        _ = sut.performKeyEquivalent(with: commandI())

        #expect(opened == 0)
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
