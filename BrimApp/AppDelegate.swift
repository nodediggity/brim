//
//  AppDelegate.swift
//  BrimApp
//
//  Created by gordon on 21/11/2026.
//

import BrimCore
import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {

    private(set) var statusItem: NSStatusItem?
    private(set) var popover = NSPopover()
    private(set) var model: LiveModel?
    private var ticks: Timer?
    private var dependencies = LiveDependencies()
    private let runner = ProcessRunner()
    /// The restore at launch and the start of the log source after it.
    private(set) var launching: Task<Void, Never>?

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        let environment = ProcessInfo.processInfo.environment
        configure(
            statusItem: NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength),
            dependencies: LiveComposer.dependencies(environment: environment, runner: runner))
        start(environment: environment)
    }

    /// Shows the live state, ticking every 5 seconds, restores the history and then starts the log source.
    /// `SIGNAL_DEMO=1` also starts the demo; `SIGNAL_LOG_SOURCE=0` leaves the log source off.
    func start(environment: [String: String]) {
        model?.start(demo: environment["SIGNAL_DEMO"] == "1")
        guard ticks == nil else { return }
        let ticks = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.model?.tick() }
        }
        // A second's leeway lets the system batch the wake-up; the common modes keep it ticking while a menu is open.
        ticks.tolerance = 1
        RunLoop.main.add(ticks, forMode: .common)
        self.ticks = ticks
        launch(withLogSource: environment["SIGNAL_LOG_SOURCE"] != "0")
    }

    private func launch(withLogSource: Bool) {
        let makeLogSource = withLogSource ? dependencies.makeLogSource : nil
        let readHostContextSize = dependencies.readHostContextSize
        launching = Task { [weak self] in
            await self?.model?.restore()
            guard let makeLogSource, let model = self?.model else { return }
            let source = makeLogSource()
            model.consume(source)
            guard let size = await readHostContextSize() else { return }
            await source.setHostContextSize(size)
        }
    }

    func configure(
        statusItem: NSStatusItem, popover: NSPopover = NSPopover(), makeDemo: @escaping @MainActor () -> any EventSource = { DemoSource.bundled() },
        dependencies: LiveDependencies = LiveDependencies()
    ) {
        popover.contentViewController = ViewController()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 320, height: 240)

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        self.statusItem = statusItem
        self.popover = popover
        self.dependencies = dependencies
        model = LiveModel(
            menuBar: StatusItemGlyphView(statusItem: statusItem), history: dependencies.history, makeDemo: makeDemo,
            storeFailed: dependencies.storeFailed)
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

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let isDemoRunning = model?.isDemoRunning == true
        let startDemo = menu.addItem(
            withTitle: isDemoRunning ? String(localized: "Restart Demo") : String(localized: "Start Demo"),
            action: #selector(startDemo(_:)), keyEquivalent: "")
        startDemo.target = self
        let stopDemo = menu.addItem(withTitle: String(localized: "Stop Demo"), action: #selector(stopDemo(_:)), keyEquivalent: "")
        stopDemo.target = self
        stopDemo.isEnabled = isDemoRunning
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit Brim"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }

    @objc private func startDemo(_ sender: NSMenuItem) {
        model?.startDemo()
    }

    @objc private func stopDemo(_ sender: NSMenuItem) {
        model?.stopDemo()
    }

    private func showMenu() {
        statusItem?.menu = makeMenu()
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }
}
