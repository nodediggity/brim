import AppKit
import XCTest

@testable import BrimApp

@MainActor
final class MainMenuTests: XCTestCase {
    func test_appMenu_quitsBrimWithCommandQ() throws {
        let appMenu = try XCTUnwrap(MainMenu.make().items.first?.submenu)

        let quit = try XCTUnwrap(appMenu.items.last)
        XCTAssertEqual(quit.title, "Quit Brim")
        XCTAssertEqual(quit.keyEquivalent, "q")
        XCTAssertEqual(quit.keyEquivalentModifierMask, .command)
        XCTAssertEqual(quit.action, #selector(NSApplication.terminate(_:)))
    }

    func test_appMenu_opensSettingsWithCommandComma() throws {
        let appMenu = try XCTUnwrap(MainMenu.make().items.first?.submenu)

        let settings = try XCTUnwrap(appMenu.items.first)
        XCTAssertEqual(settings.title, "Settings…")
        XCTAssertEqual(settings.keyEquivalent, ",")
        XCTAssertEqual(settings.keyEquivalentModifierMask, .command)
        XCTAssertEqual(settings.action, #selector(AppDelegate.showSettings(_:)))
    }

    func test_editMenu_givesTextFieldsUndoRedoCutCopyPasteAndSelectAll() throws {
        let menu = MainMenu.make()
        XCTAssertEqual(menu.items.count, 3)
        let edit = try XCTUnwrap(menu.items.dropFirst().first?.submenu)

        XCTAssertEqual(edit.title, "Edit")
        let items = edit.items.filter { !$0.isSeparatorItem }
        XCTAssertEqual(items.map(\.title), ["Undo", "Redo", "Cut", "Copy", "Paste", "Select All"])
        XCTAssertEqual(items.map(\.keyEquivalent), ["z", "z", "x", "c", "v", "a"])
        XCTAssertEqual(items.map(\.keyEquivalentModifierMask), [.command, [.command, .shift], .command, .command, .command, .command])
        XCTAssertEqual(
            items.map(\.action),
            [
                Selector(("undo:")), Selector(("redo:")), #selector(NSText.cut(_:)), #selector(NSText.copy(_:)),
                #selector(NSText.paste(_:)), #selector(NSText.selectAll(_:)),
            ])
    }

    func test_windowMenu_closesTheKeyWindowWithCommandW() throws {
        let menu = MainMenu.make()
        XCTAssertEqual(menu.items.count, 3)
        let window = try XCTUnwrap(menu.items.dropFirst(2).first?.submenu)

        XCTAssertEqual(window.title, "Window")
        let close = try XCTUnwrap(window.items.first)
        XCTAssertEqual(close.title, "Close")
        XCTAssertEqual(close.keyEquivalent, "w")
        XCTAssertEqual(close.keyEquivalentModifierMask, .command)
        XCTAssertEqual(close.action, #selector(NSWindow.performClose(_:)))
    }

    func test_applicationWillFinishLaunching_installsTheMainMenu() {
        let previous = NSApp.mainMenu
        defer { NSApp.mainMenu = previous }

        AppDelegate().applicationWillFinishLaunching(Notification(name: NSApplication.willFinishLaunchingNotification))

        XCTAssertEqual(NSApp.mainMenu?.items.first?.submenu?.items.last?.title, "Quit Brim")
    }
}
