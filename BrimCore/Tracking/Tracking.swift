import Foundation

/// The application service the app talks to: it owns the use cases and the rules between them.
@MainActor
public final class Tracking {
    public private(set) lazy var popover = PopoverModel(tracker: tracker, naming: naming, calendar: calendar) { [weak self] in self?.present() }
    public private(set) lazy var inspector = InspectorModel(tracker: tracker, store: inspectorViewStore) { [weak self] in self?.present() }
    public private(set) lazy var compare = CompareModel(tracker: tracker) { [weak self] in self?.present() }
    public private(set) lazy var relaunches = ProbeRelaunches(
        relaunching, simulators: { [weak self] in self?.simulators.devices ?? [] },
        captureText: { [weak self] in self?.settings.captureText ?? false },
        changed: { [weak self] in self?.present() })
    public var onChange: (@MainActor () -> Void)?
    /// Told of each alert while notifications are on.
    public var onAlert: (@MainActor (ThresholdAlerts.Alert) -> Void)?
    private lazy var settingsModel = SettingsModel(store: settingsStore) { [weak self] in self?.changed() }
    private let settingsStore: any SettingsStore
    private let inspectorViewStore: any InspectorViewStore

    private let tracker: SessionTracker
    private let recorder: EventRecorder
    private lazy var simulators = SimulatorList { [weak self] in self?.changed() }
    private lazy var intake = EventIntake(
        policy: { [weak self] in StoragePolicy(captureText: self?.settings.captureText ?? false) }, now: now,
        apply: { [weak self] in self?.apply($0) },
        record: { [weak recorder] in recorder?.save($0) }, healthChanged: { [weak self] in self?.changed() })
    private let naming: SessionNaming
    private var alerts = ThresholdAlerts()
    private let menuBar: MenuBarPresenter
    private let now: () -> Date
    private let calendar: Calendar
    private let history: any EventArchive
    private var isExporting = false
    private let exporter: SessionExporter
    private let relaunching: ProbeRelaunchConfiguration

    public init(
        menuBar: any MenuBarGlyphView, history: any EventArchive, names: any SessionNamesStore, settings: any SettingsStore,
        inspectorView: any InspectorViewStore, exportFiles: any ExportFileWriter, relaunching: ProbeRelaunchConfiguration = .unavailable,
        now: @escaping () -> Date = Date.init, calendar: Calendar = .current,
        storeFailed: @escaping @MainActor (any Error) -> Void
    ) {
        tracker = SessionTracker(now: now)
        recorder = EventRecorder(history: history, now: now, failed: storeFailed)
        exporter = SessionExporter(reader: recorder, writer: exportFiles)
        naming = SessionNaming(store: names)
        self.menuBar = MenuBarPresenter(view: menuBar)
        settingsStore = settings
        inspectorViewStore = inspectorView
        self.history = history
        self.relaunching = relaunching
        self.now = now
        self.calendar = calendar
    }

    public var settings: Settings { settingsModel.settings }

    public func updateSettings(_ change: (inout Settings) -> Void) {
        let before = settings
        settingsModel.update(change)
        if settings.retention != before.retention { recorder.setRetention(settings.retention) }
        if settings.logSourceEnabled != before.logSourceEnabled { intake.setEnabled(settings.logSourceEnabled, for: .log) }
        if settings.probeSourceEnabled != before.probeSourceEnabled { intake.setEnabled(settings.probeSourceEnabled, for: .probe) }
        if settings.predicateOverride != before.predicateOverride { intake.setLogPredicateOverride(settings.predicateOverride) }
        if settings.captureText != before.captureText { setCaptureText(settings.captureText) }
    }

    /// Memory follows at once; the history follows after the saves already asked for.
    private func setCaptureText(_ captureText: Bool) {
        recorder.setCaptureText(captureText)
        guard !captureText else { return }
        tracker.removeCapturedText()
        changed()
    }

    public var restored: (events: Int, unreadable: Int) { recorder.restored }

    public var popoverState: PopoverState {
        var state = PopoverState(
            sessions: popover.sessions, pausedAt: intake.pausedAt, sourceHealth: intake.sourceHealth, latency: intake.latency,
            simulators: simulators.devices, budget: settings.budget, canOpenInspector: inspector.canOpen,
            inspected: inspector.isInPopover ? inspected : nil, canCompare: compare.canOpen, compared: compare.isInPopover ? compared : nil)
        state.sourcesOff = !settings.logSourceEnabled && !settings.probeSourceEnabled
        state.relaunches = relaunches.relaunches
        return state
    }

    /// The window shows the inspected session whether or not the popover has grown to show it too.
    public var inspectorState: InspectorState {
        InspectorState(
            inspected: inspected, numbers: tracker.aggregator.sessionNumbers, simulators: simulators.devices, budget: settings.budget,
            canCompare: compare.canOpen)
    }

    private var inspected: InspectedSession? {
        inspector.session.map {
            InspectedSession(
                session: $0, view: inspector.view, name: popover.name(for: $0.key), captureText: settings.captureText)
        }
    }

    /// Shows the session in the popover at its own size, as a notification's click asks.
    public func openSession(_ key: Session.Key) {
        popover.open(key)
        compare.closePane()
        inspector.closePane()
    }

    /// Steps back once, as Escape asks: out of Compare's pane, else the inspector's, else back in the popover. Whether
    /// there was a step back.
    @discardableResult
    public func goBack() -> Bool {
        if compare.isInPopover {
            compare.closePane()
            return true
        }
        guard inspector.isInPopover else { return popover.goBack() }
        inspector.closePane()
        return true
    }

    /// Grows the popover on the session picked in it, else the most recently active one.
    public func openInspector() {
        inspector.open(preferring: popover.navigation.selectedSession)
    }

    /// The window shows the chosen runs whether or not the popover has grown to show them too.
    public var compareState: CompareState {
        CompareState(compared: compared, numbers: tracker.aggregator.sessionNumbers, simulators: simulators.devices, budget: settings.budget)
    }

    private var compared: ComparedRuns {
        let (runs, a, b) = (compare.comparableSessions, compare.a, compare.b)
        let keys = Set((runs + [a, b].compactMap(\.self)).map(\.key))
        return ComparedRuns(runs: runs, a: a, b: b, names: keys.reduce(into: [:]) { names, key in names[key] = popover.name(for: key) })
    }

    /// Grows the popover into Compare, with B the session picked in it, else the run chosen before or the most recently
    /// active one.
    public func openCompare() {
        compare.open(preferring: popover.navigation.selectedSession)
    }

    /// Compare over the inspector, with B the inspected session.
    public func compareInspected() {
        compare.open(preferring: inspector.inspectedKey)
    }

    /// Chooses the inspected session for B, for the Compare window.
    public func compareInspectedInWindow() {
        compare.choose(b: inspector.inspectedKey)
    }

    /// Chooses the runs the Compare window shows: those chosen before, else the latest two.
    public func compareInWindow() {
        compare.choose(b: nil)
    }

    /// The popover returns to its own size, out of the inspector too.
    public func moveCompareToWindow() {
        compare.moveToWindow()
        inspector.closePane()
    }

    /// Reads the session the popover's Export Session… saves: the one picked in it, else the most recently active.
    /// None without a session.
    public func prepareExport(locale: Locale) async throws -> PreparedExport? {
        try await prepareExport(of: inspector.session(preferring: popover.navigation.selectedSession), locale: locale)
    }

    public func prepareInspectedExport(locale: Locale) async throws -> PreparedExport? {
        try await prepareExport(of: inspector.session, locale: locale)
    }

    /// Exports the session Export Session… saves, through `view`. Does nothing while an export is in progress.
    public func export(view: any ExportView, locale: Locale) async {
        await runExport(view: view, locale: locale) { try await self.prepareExport(locale: locale) }
    }

    /// Exports the inspected session, through `view`. Does nothing while an export is in progress.
    public func exportInspected(view: any ExportView, locale: Locale) async {
        await runExport(view: view, locale: locale) { try await self.prepareInspectedExport(locale: locale) }
    }

    /// Reads the session again, so what was removed while the panel was open stays out. Returns the files written.
    public func writeExport(_ prepared: PreparedExport, to destination: ExportDestination, locale: Locale) async throws -> [URL] {
        guard let session = tracker.aggregator.session(prepared.key) else { throw SessionExportError.nothingStored }
        var export = try await export(of: session, includeText: destination.includeText, locale: locale).export
        // Capture turned off while the files were read takes their text with it.
        if destination.includeText, !settings.captureText {
            export = try await self.export(of: session, includeText: false, locale: locale).export
        }
        return try exporter.write(export, to: destination.folder)
    }

    private func runExport(view: any ExportView, locale: Locale, prepare: () async throws -> PreparedExport?) async {
        guard !isExporting else { return }
        isExporting = true
        defer { isExporting = false }
        await ExportFlow.run(prepare: prepare, write: { try await writeExport($0, to: $1, locale: locale) }, view: view, locale: locale)
    }

    /// Checks something is stored before asking where to save.
    private func prepareExport(of session: Session?, locale: Locale) async throws -> PreparedExport? {
        guard let session else { return nil }
        let title = try await export(of: session, includeText: false, locale: locale).title
        return PreparedExport(
            key: session.key,
            panel: ExportPresenter.panel(
                app: session.appName, title: title, hasText: session.hasCapturedText, locale: locale))
    }

    private func export(of session: Session, includeText: Bool, locale: Locale) async throws -> (export: SessionExport, title: String) {
        let title = SessionWording.title(
            of: session, number: tracker.aggregator.sessionNumbers[session.key], name: popover.name(for: session.key), locale: locale,
            calendar: calendar)
        let export = try await exporter.prepare(
            session, foldedKeys: tracker.aggregator.foldedKeys(into: session.key), title: title,
            device: simulators.devices.device(udid: session.key.processID.udid), budget: settings.budget, exportedAt: now(),
            includeText: includeText)
        return (export, title)
    }

    public func start() {
        naming.load(since: Retention.cutoff(days: settings.retentionDays, before: now()))
        changed()
    }

    /// Restores the history before any source starts, so restored events are never saved again.
    public func launch(makeSources: @MainActor () -> [any EventSource]) async {
        await restore()
        intake.setEnabled(settings.logSourceEnabled, for: .log)
        intake.setEnabled(settings.probeSourceEnabled, for: .probe)
        intake.setLogPredicateOverride(settings.predicateOverride)
        makeSources().forEach(consume)
    }

    public func restore() async {
        guard let stored = await recorder.restore(retention: settings.retention, captureText: settings.captureText) else { return }
        // Capture may have been turned off while the history was read.
        let policy = StoragePolicy(captureText: settings.captureText)
        for event in stored.events.compactMap(policy.storable) { tracker.apply(event) }
        for session in tracker.aggregator.sessionsByRecentActivity {
            alerts.acknowledge(session, budget: settings.budget)
        }
        changed()
    }

    public func consume(_ source: any EventSource) {
        intake.consume(source)
    }

    /// The task reading the updates is returned, so a caller can wait until it has.
    @discardableResult
    public func watchSimulators(_ updates: AsyncStream<[SimulatorDevice]>) -> Task<Void, Never> {
        simulators.watch(updates)
    }

    public func tick() {
        tracker.tick()
        changed()
        recorder.applyRetentionIfDue()
    }

    public func setPaused(_ paused: Bool) {
        guard intake.setPaused(paused) else { return }
        changed()
    }

    public func togglePause() {
        setPaused(!intake.isPaused)
    }

    /// Returns once the store has done what it was asked so far.
    public func settled() async {
        await recorder.settled()
    }

    /// The names and settings stay.
    public func deleteAllData() {
        recorder.deleteAll()
        tracker.removeAllSessions()
        alerts.retain(only: [])
        changed()
    }

    /// Whether an alert is still worth showing: notifications are on and its session is still there.
    public func isDue(_ alert: ThresholdAlerts.Alert) -> Bool {
        settings.notificationsEnabled && tracker.aggregator.session(alert.session) != nil
    }

    /// Worded with the session as it is now; none once the session is gone.
    public func notification(for alert: ThresholdAlerts.Alert, locale: Locale) -> AlertNotification? {
        guard let session = tracker.aggregator.session(alert.session) else { return nil }
        return AlertNotificationPresenter.notification(
            for: alert, of: session, number: tracker.aggregator.sessionNumbers[session.key], name: popover.name(for: session.key),
            locale: locale, calendar: calendar)
    }

    /// Checks the session it changed for an alert, which is used up even while notifications are off.
    public func apply(_ event: Event) {
        if let session = tracker.apply(event),
            let alert = alerts.check(session, foldedKeys: tracker.aggregator.foldedKeys(into: session.key), budget: settings.budget),
            settings.notificationsEnabled
        {
            onAlert?(alert)
        }
        changed()
    }

    private func changed() {
        popover.sessionsChanged()
        inspector.sessionsChanged()
        present()
    }

    private func present() {
        menuBar.present(sessions: tracker.shownSessions, budget: settings.budget, isPaused: intake.isPaused, sourceHealth: intake.sourceHealth)
        onChange?()
    }
}
