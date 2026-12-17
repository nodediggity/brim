import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct SettingsUIIntegrationTests {
    @Test("Showing the window presents the saved settings")
    func showsTheSavedSettings() {
        let (sut, _, cleanup) = makeSUT(saved: Settings(warningPercent: 70, retentionDays: 30))
        defer { cleanup() }

        sut.showWindow(nil)

        #expect(sut.budget.warning.slider.integerValue == 70)
        #expect(sut.data.retentionValue.stringValue == "30 days")
    }

    @Test("Moving a threshold saves it, and the window shows the pair as it now is")
    func thresholds() {
        let (sut, store, cleanup) = makeSUT()
        defer { cleanup() }
        sut.showWindow(nil)

        sut.budget.onWarningChange(90)

        #expect(store.saved.map { [$0.warningPercent, $0.criticalPercent] } == [90, 95])
        #expect(sut.budget.critical.value.stringValue == "95%")

        sut.budget.onRestoreDefaults()

        #expect(sut.budget.warning.value.stringValue == "60%")
    }

    @Test("Turning the log and probe sources off and changing the retention save them")
    func sourceAndRetention() {
        let (sut, store, cleanup) = makeSUT()
        defer { cleanup() }
        sut.showWindow(nil)

        sut.sources.onLogSourceEnabled(false)
        sut.sources.onProbeSourceEnabled(false)
        sut.data.onRetentionDays(14)

        #expect(store.saved?.logSourceEnabled == false)
        #expect(store.saved?.probeSourceEnabled == false)
        #expect(sut.sources.probeSwitch.state == .off)
        #expect(store.saved?.retentionDays == 14)
        #expect(sut.sources.logSwitch.state == .off)
        #expect(sut.data.retentionValue.stringValue == "14 days")
    }

    @Test("Turning text capture on saves it and shows it; turning it off again saves that")
    func captureText() {
        let (sut, store, cleanup) = makeSUT()
        defer { cleanup() }
        sut.showWindow(nil)

        sut.data.onCaptureText(true)
        #expect(store.saved?.captureText == true)
        #expect(sut.data.captureSwitch.state == .on)

        sut.data.onCaptureText(false)
        #expect(store.saved?.captureText == false)
        #expect(sut.data.captureSwitch.state == .off)
    }

    @Test("A predicate the log tool rejects shows why; one it accepts is applied, and Use default goes back")
    func predicate() async {
        let (sut, store, cleanup) = makeSUT(check: { $0 == "nonsense" ? .rejected(reason: "Couldn't parse it.") : .accepted })
        defer { cleanup() }
        sut.showWindow(nil)

        sut.sources.onApplyPredicate("nonsense")

        #expect(await eventually { sut.sources.problemText.stringValue.hasSuffix("Couldn't parse it.") && !sut.sources.problem.isHidden })
        #expect(store.saved == nil)

        sut.sources.onApplyPredicate("subsystem == \"x\"")

        #expect(await eventually { store.saved?.predicateOverride == "subsystem == \"x\"" })
        #expect(sut.sources.problem.isHidden)

        sut.sources.onUseDefault()

        #expect(store.saved?.predicateOverride == nil)
        #expect(sut.sources.editor.string == LogStreamCommand.defaultPredicate)
    }

    @Test("Stored at reveals the store's folder in Finder")
    func revealsTheStore() {
        var revealed: [URL] = []
        let (sut, _, cleanup) = makeSUT(reveal: { revealed.append($0) })
        defer { cleanup() }

        sut.data.onShowStore()

        #expect(revealed == [storeDirectory])
    }

    @Test("Delete all data, once confirmed, empties the history")
    func deletesAll() async {
        let archive = EventArchiveStub()
        let (sut, _, cleanup) = makeSUT(archive: archive)
        defer { cleanup() }
        sut.showWindow(nil)
        sut.data.confirm = { _, confirmed in confirmed() }

        sut.data.deleteAll.performClick(nil)

        #expect(await eventually { archive.deletions == 1 })
    }

    @Test("Turning notifications off saves it; turning them on saves it and asks for permission")
    func notificationsSwitch() async {
        let delivery = NotificationDeliverySpy(authorization: .undecided)
        let (sut, store, cleanup) = makeSUT(delivery: delivery)
        defer { cleanup() }
        sut.showWindow(nil)

        sut.budget.onNotificationsEnabled(false)
        #expect(store.saved?.notificationsEnabled == false)
        #expect(delivery.requests == 0)

        sut.budget.onNotificationsEnabled(true)

        #expect(store.saved?.notificationsEnabled == true)
        #expect(await eventually { delivery.requests == 1 })
    }

    @Test("Notifications turned off in System Settings show once the permission is read, and it's read again when a tab is chosen")
    func deniedCaption() async {
        let delivery = NotificationDeliverySpy(authorization: .denied)
        let (sut, _, cleanup) = makeSUT(delivery: delivery)
        defer { cleanup() }

        sut.showWindow(nil)
        #expect(await eventually { !sut.budget.deniedCaption.isHidden })

        delivery.authorization = .authorized
        sut.tabs.selectedTabViewItemIndex = 1
        sut.tabs.selectedTabViewItemIndex = 0

        #expect(await eventually { sut.budget.deniedCaption.isHidden })
    }

    @Test("The caption follows a permission the user gives elsewhere, such as at a notification's prompt, while the window is open")
    func captionFollowsThePermission() async {
        let delivery = NotificationDeliverySpy(authorization: .authorized)
        let notifier = AlertNotifier(delivery: delivery) { _, _ in }
        let (sut, _, cleanup) = makeSUT(notifier: notifier)
        defer { cleanup() }
        sut.showWindow(nil)
        await notifier.refreshAuthorization()

        delivery.authorization = .denied
        await notifier.refreshAuthorization()

        #expect(!sut.budget.deniedCaption.isHidden)
    }

    @Test("Closed and let go, the window and what it's connected to are released")
    func released() async {
        weak var weakWindow: SettingsWindowController?
        let tracking = makeTracking()
        do {
            let sut = SettingsComposer.window(
                tracking: tracking, notifier: AlertNotifier(delivery: NullNotificationDelivery()) { _, _ in }, dependencies: AppDependencies(),
                locale: locale)
            sut.showWindow(nil)
            sut.close()
            weakWindow = sut
        }

        #expect(await eventually { weakWindow == nil })
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")
    private let storeDirectory = URL(fileURLWithPath: "/Users/me/Library/Application Support/Brim/events")

    private func makeSUT(
        saved: Settings? = nil, archive: any EventArchive = NullEventArchive(),
        check: @escaping @MainActor (String) -> LogPredicateChecker.Outcome = { _ in .accepted },
        reveal: @escaping @MainActor (URL) -> Void = { _ in },
        delivery: any NotificationDelivery = NullNotificationDelivery(), notifier: AlertNotifier? = nil
    ) -> (sut: SettingsWindowController, store: SettingsStoreStub, cleanup: () -> Void) {
        let store = SettingsStoreStub(saved: saved)
        let tracking = makeTracking(archive: archive, store: store)
        var dependencies = AppDependencies()
        dependencies.storeDirectory = storeDirectory
        dependencies.checkPredicate = { check($0) }
        dependencies.revealInFinder = reveal
        let notifier = notifier ?? AlertNotifier(delivery: delivery) { _, _ in }
        let sut = SettingsComposer.window(tracking: tracking, notifier: notifier, dependencies: dependencies, locale: locale)
        return (sut, store, { withExtendedLifetime((tracking, notifier)) { sut.close() } })
    }

    private func makeTracking(archive: any EventArchive = NullEventArchive(), store: any SettingsStore = NullSettingsStore()) -> Tracking {
        Tracking(
            menuBar: MenuBarGlyphViewDummy(), history: archive, names: NullSessionNamesStore(), settings: store,
            inspectorView: NullInspectorViewStore(), exportFiles: AtomicFileWriter(), storeFailed: { _ in })
    }

}

@MainActor
private final class SettingsStoreStub: SettingsStore {
    private(set) var saved: Settings?

    init(saved: Settings?) {
        self.saved = saved
    }

    func load() -> Settings { saved ?? Settings() }
    func save(_ settings: Settings) { saved = settings }
}
