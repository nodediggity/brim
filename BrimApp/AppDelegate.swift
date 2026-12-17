import BrimCore
import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {

    private(set) var statusItem: NSStatusItem?
    private(set) var panel: MenuBarPanelController?
    private(set) var tracking: Tracking?
    private(set) var notifier: AlertNotifier?
    /// Made the first time Settings opens, then kept for the run.
    private(set) var settingsWindow: SettingsWindowController?
    /// Made the first time the inspector moves to its window, then kept for the run.
    private(set) var inspectorWindow: InspectorWindowController?
    private(set) var compareWindow: CompareWindowController?
    private var ticks: Timer?
    private var dependencies = AppDependencies()
    private let runner: ProcessRunner
    private var sigterm: (any DispatchSourceSignal)?

    init(runner: ProcessRunner = ProcessRunner()) {
        self.runner = runner
    }
    private(set) var launching: Task<Void, Never>?

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        listenForSIGTERM()
        configure(
            statusItem: NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength),
            dependencies: AppComposer.dependencies(environment: ProcessInfo.processInfo.environment, runner: runner))
        start()
    }

    func start() {
        tracking?.start()
        guard ticks == nil else { return }
        if let simulatorUpdates = dependencies.simulatorUpdates {
            tracking?.watchSimulators(simulatorUpdates())
        }
        let ticks = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tracking?.tick() }
        }
        // A second's leeway lets the system batch the wake-up; the common modes keep it ticking while a menu is open.
        ticks.tolerance = 1
        RunLoop.main.add(ticks, forMode: .common)
        self.ticks = ticks
        let makeSources = dependencies.makeSources
        launching = Task { [weak tracking] in
            await tracking?.launch(makeSources: makeSources)
        }
    }

    func configure(
        statusItem: NSStatusItem, dependencies: AppDependencies = AppDependencies()
    ) {
        NSApp.mainMenu = MainMenu.make()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePanel(_:))
        }

        self.statusItem = statusItem
        self.dependencies = dependencies
        let tracking = AppComposer.tracking(statusItem: statusItem, dependencies: dependencies)
        self.tracking = tracking
        notifier = AppComposer.notifier(for: tracking, dependencies: dependencies)
        tracking.onChange = { [weak self] in
            self?.panel?.refresh()
            self?.inspectorWindow?.refresh()
            self?.compareWindow?.refresh()
        }
        panel = PopoverComposer.panel(
            tracking: tracking, dependencies: dependencies, showSettings: { [weak self] in self?.showSettings(nil) },
            showSourcesSettings: { [weak self] in self?.showSourcesSettings() },
            showPrivacySettings: { [weak self] in self?.showPrivacySettings() },
            showInspectorWindow: { [weak self] in self?.showInspectorWindow() }, showCompareWindow: { [weak self] in self?.showCompareWindow() })
        dependencies.listenForNotificationClicks { [weak self] in self?.openSession($0) }
    }

    isolated deinit {
        sigterm?.cancel()
    }

    /// Leaves no `log stream` children running and no probe socket behind after Brim quits.
    func applicationWillTerminate(_ notification: Notification) {
        runner.terminateAll()
        dependencies.stopSourcesNow()
    }

    /// SIGTERM, from a logout, `kill` or Activity Monitor, skips `applicationWillTerminate`, so its default action is
    /// ignored and the children and sources are ended here before exiting.
    func listenForSIGTERM(exit: @escaping () -> Void = { Foundation.exit(0) }) {
        signal(SIGTERM, SIG_IGN)
        let sigterm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        sigterm.setEventHandler { [weak self, runner] in
            runner.terminateAll()
            MainActor.assumeIsolated { self?.dependencies.stopSourcesNow() }
            exit()
        }
        sigterm.resume()
        self.sigterm = sigterm
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        return true
    }

    /// Brim has no Dock icon, so it's activated first to bring the window in front of the app in use.
    @objc func showSettings(_ sender: Any?) {
        guard let tracking, let notifier else { return }
        let window = settingsWindow ?? SettingsComposer.window(tracking: tracking, notifier: notifier, dependencies: dependencies)
        settingsWindow = window
        NSApp.activate()
        window.showWindow(sender)
    }

    func showSourcesSettings() {
        showSettings(nil)
        settingsWindow?.showSources()
    }

    func showPrivacySettings() {
        showSettings(nil)
        settingsWindow?.showPrivacy()
    }

    /// Activated first, as Settings is, so the window comes in front of the app in use.
    func showInspectorWindow() {
        guard let tracking else { return }
        let window =
            inspectorWindow
            ?? InspectorComposer.window(
                tracking: tracking, dependencies: dependencies, showCompareWindow: { [weak self] in self?.showCompareWindow() },
                showPrivacySettings: { [weak self] in self?.showPrivacySettings() })
        inspectorWindow = window
        NSApp.activate()
        window.showWindow(nil)
    }

    /// Activated first, as the inspector is, so the window comes in front of the app in use.
    func showCompareWindow() {
        guard let tracking else { return }
        let window = compareWindow ?? CompareComposer.window(tracking: tracking)
        compareWindow = window
        NSApp.activate()
        window.showWindow(nil)
    }

    /// Brim's popover is its own panel, so a click on a notification can show it: on the session, or as it was once the
    /// session is gone. A click that launches Brim arrives before the history is restored, so it waits for the launch.
    func openSession(_ key: Session.Key) {
        Task { [weak self] in
            await self?.launching?.value
            guard let self else { return }
            tracking?.openSession(key)
            guard let button = statusItem?.button, panel?.isShown == false else { return }
            panel?.show(under: button)
        }
    }

    @objc func togglePanel(_ sender: NSStatusBarButton) {
        panel?.toggle(under: sender)
    }
}
