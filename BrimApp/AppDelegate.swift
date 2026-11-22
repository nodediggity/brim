//
//  AppDelegate.swift
//  BrimApp
//
//  Created by gordon on 21/11/2026.
//

import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {

    private(set) var statusItem: NSStatusItem?
    private(set) var popover = NSPopover()

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        configure(statusItem: NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength))
    }

    func configure(statusItem: NSStatusItem, popover: NSPopover = NSPopover()) {
        popover.contentViewController = ViewController()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 320, height: 240)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "circle.dashed", accessibilityDescription: "Brim")
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        self.statusItem = statusItem
        self.popover = popover
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        return true
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showMenu()
        } else {
            togglePopover(sender)
        }
    }

    func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            NSApp.activate()
        }
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Quit Brim", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }
}
