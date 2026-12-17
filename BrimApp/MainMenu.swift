import Cocoa

/// The main menu of an app that has no menu bar of its own: it never shows, but its key equivalents work whenever
/// the panel or a Brim window is key, its Edit menu gives text fields undo, the clipboard and select all, and its
/// Window menu closes the window in front.
enum MainMenu {
    static func make() -> NSMenu {
        let menu = NSMenu()
        let app = NSMenu()
        app.addItem(
            withTitle: String(localized: "Settings…", comment: "Opens the Settings window."), action: #selector(AppDelegate.showSettings(_:)),
            keyEquivalent: ",")
        app.addItem(.separator())
        app.addItem(
            withTitle: String(localized: "Quit Brim", comment: "Quits the app."), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(withSubmenu: app)

        let edit = NSMenu(title: String(localized: "Edit", comment: "The main menu's Edit menu."))
        edit.addItem(withTitle: String(localized: "Undo", comment: "Edit menu."), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: String(localized: "Redo", comment: "Edit menu."), action: Selector(("redo:")), keyEquivalent: "z")
            .keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: String(localized: "Cut", comment: "Edit menu."), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: String(localized: "Copy", comment: "Edit menu."), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: String(localized: "Paste", comment: "Edit menu."), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: String(localized: "Select All", comment: "Edit menu."), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        menu.addItem(withSubmenu: edit)

        let window = NSMenu(title: String(localized: "Window", comment: "The main menu's Window menu."))
        window.addItem(
            withTitle: String(localized: "Close", comment: "Window menu: closes the window in front."), action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w")
        menu.addItem(withSubmenu: window)
        return menu
    }
}

extension NSMenu {
    fileprivate func addItem(withSubmenu submenu: NSMenu) {
        let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        addItem(item)
    }
}
