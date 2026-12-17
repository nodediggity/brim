import AppKit
import Testing

@testable import BrimApp

@MainActor
struct MainMenuTests {

    @Test("The app menu quits Brim with Command-Q")
    func quits() throws {
        let appMenu = try #require(MainMenu.make().items.first?.submenu)

        let quit = try #require(appMenu.items.last)
        #expect(quit.title == "Quit Brim")
        #expect(quit.keyEquivalent == "q")
        #expect(quit.keyEquivalentModifierMask == .command)
        #expect(quit.action == #selector(NSApplication.terminate(_:)))
    }

    @Test("The app menu opens Settings with Command-comma")
    func settings() throws {
        let appMenu = try #require(MainMenu.make().items.first?.submenu)

        let settings = try #require(appMenu.items.first)
        #expect(settings.title == "Settings…")
        #expect(settings.keyEquivalent == ",")
        #expect(settings.keyEquivalentModifierMask == .command)
        #expect(settings.action == #selector(AppDelegate.showSettings(_:)))
    }

    @Test("The Edit menu gives text fields undo, redo, cut, copy, paste and select all")
    func edits() throws {
        let menu = MainMenu.make()
        try #require(menu.items.count == 3)
        let edit = try #require(menu.items[1].submenu)

        #expect(edit.title == "Edit")
        let items = edit.items.filter { !$0.isSeparatorItem }
        #expect(items.map(\.title) == ["Undo", "Redo", "Cut", "Copy", "Paste", "Select All"])
        #expect(items.map(\.keyEquivalent) == ["z", "z", "x", "c", "v", "a"])
        #expect(items.map(\.keyEquivalentModifierMask) == [.command, [.command, .shift], .command, .command, .command, .command])
        #expect(
            items.map(\.action) == [
                Selector(("undo:")), Selector(("redo:")), #selector(NSText.cut(_:)), #selector(NSText.copy(_:)),
                #selector(NSText.paste(_:)), #selector(NSText.selectAll(_:)),
            ])
    }

    @Test("The Window menu closes the key window with Command-W")
    func closes() throws {
        let menu = MainMenu.make()
        try #require(menu.items.count == 3)
        let window = try #require(menu.items[2].submenu)

        #expect(window.title == "Window")
        let close = try #require(window.items.first)
        #expect(close.title == "Close")
        #expect(close.keyEquivalent == "w")
        #expect(close.keyEquivalentModifierMask == .command)
        #expect(close.action == #selector(NSWindow.performClose(_:)))
    }

    @Test("Configuring the app delegate installs the main menu")
    func installed() {
        let previous = NSApp.mainMenu
        defer { NSApp.mainMenu = previous }
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        AppDelegate().configure(statusItem: statusItem)

        #expect(NSApp.mainMenu?.items.first?.submenu?.items.last?.title == "Quit Brim")
    }
}
