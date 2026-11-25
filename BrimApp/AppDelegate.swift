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
    private(set) var panel: MenuBarPanelController?
    private(set) var model: LiveModel?
    private var ticks: Timer?
    private var dependencies = LiveDependencies()
    private let runner: ProcessRunner
    private var sigterm: (any DispatchSourceSignal)?

    init(runner: ProcessRunner = ProcessRunner()) {
        self.runner = runner
    }
    /// The restore at launch and the start of the log source after it.
    private(set) var launching: Task<Void, Never>?

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        listenForSIGTERM()
        let environment = ProcessInfo.processInfo.environment
        configure(
            statusItem: NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength),
            dependencies: LiveComposer.dependencies(environment: environment, runner: runner))
        start(environment: environment)
    }

    /// Shows the live state, ticking every 5 seconds, watches the simulators, restores the history and then starts
    /// the log source. `SIGNAL_DEMO=1` also starts the demo.
    func start(environment: [String: String]) {
        model?.start(demo: environment["SIGNAL_DEMO"] == "1")
        guard ticks == nil else { return }
        if let simulatorUpdates = dependencies.simulatorUpdates {
            model?.watchSimulators(simulatorUpdates())
        }
        let ticks = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.model?.tick() }
        }
        // A second's leeway lets the system batch the wake-up; the common modes keep it ticking while a menu is open.
        ticks.tolerance = 1
        RunLoop.main.add(ticks, forMode: .common)
        self.ticks = ticks
        launch()
    }

    private func launch() {
        let makeLogSource = dependencies.makeLogSource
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
        statusItem: NSStatusItem, makeDemo: @escaping @MainActor () -> any EventSource = { DemoSource.bundled() },
        dependencies: LiveDependencies = LiveDependencies()
    ) {
        NSApp.mainMenu = MainMenu.make()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePanel(_:))
        }

        self.statusItem = statusItem
        self.dependencies = dependencies
        let model = LiveModel(
            menuBar: StatusItemGlyphView(statusItem: statusItem), history: dependencies.history, names: dependencies.sessionNames,
            makeDemo: makeDemo, storeFailed: dependencies.storeFailed)
        self.model = model
        panel = PopoverComposer.panel(model: model, dependencies: dependencies)
    }

    isolated deinit {
        sigterm?.cancel()
    }

    /// Leaves no `log stream` children running after Brim quits.
    func applicationWillTerminate(_ notification: Notification) {
        runner.terminateAll()
    }

    /// SIGTERM, from a logout, `kill` or Activity Monitor, skips `applicationWillTerminate`, so its default action is
    /// ignored and the children are ended here before exiting.
    func listenForSIGTERM(exit: @escaping () -> Void = { Foundation.exit(0) }) {
        signal(SIGTERM, SIG_IGN)
        let sigterm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        sigterm.setEventHandler { [runner] in
            runner.terminateAll()
            exit()
        }
        sigterm.resume()
        self.sigterm = sigterm
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        return true
    }

    @objc func togglePanel(_ sender: NSStatusBarButton) {
        panel?.toggle(under: sender)
    }
}
