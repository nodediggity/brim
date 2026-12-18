import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class SettingsUIIntegrationTests: XCTestCase {
    func test_showWindow_presentsTheSavedSettings() {
        let (sut, _, _) = makeSUT(saved: Settings(warningPercent: 70, retentionDays: 30))

        sut.showWindow(nil)

        XCTAssertEqual(sut.budget.warning.slider.integerValue, 70)
        XCTAssertEqual(sut.data.retentionValue.stringValue, "30 days")
    }

    func test_movingAThreshold_savesItAndShowsThePairAsItNowIs() {
        let (sut, store, _) = makeSUT()
        sut.showWindow(nil)

        sut.budget.onWarningChange(90)

        XCTAssertEqual(store.saved.map { [$0.warningPercent, $0.criticalPercent] }, [90, 95])
        XCTAssertEqual(sut.budget.critical.value.stringValue, "95%")

        sut.budget.onRestoreDefaults()

        XCTAssertEqual(sut.budget.warning.value.stringValue, "60%")
    }

    func test_turningTheSourcesOffAndChangingTheRetention_savesThem() {
        let (sut, store, _) = makeSUT()
        sut.showWindow(nil)

        sut.sources.onLogSourceEnabled(false)
        sut.sources.onProbeSourceEnabled(false)
        sut.data.onRetentionDays(14)

        XCTAssertEqual(store.saved?.logSourceEnabled, false)
        XCTAssertEqual(store.saved?.probeSourceEnabled, false)
        XCTAssertEqual(sut.sources.probeSwitch.state, .off)
        XCTAssertEqual(store.saved?.retentionDays, 14)
        XCTAssertEqual(sut.sources.logSwitch.state, .off)
        XCTAssertEqual(sut.data.retentionValue.stringValue, "14 days")
    }

    func test_turningTextCaptureOnAndOff_savesItAndShowsIt() {
        let (sut, store, _) = makeSUT()
        sut.showWindow(nil)

        sut.data.onCaptureText(true)
        XCTAssertEqual(store.saved?.captureText, true)
        XCTAssertEqual(sut.data.captureSwitch.state, .on)

        sut.data.onCaptureText(false)
        XCTAssertEqual(store.saved?.captureText, false)
        XCTAssertEqual(sut.data.captureSwitch.state, .off)
    }

    func test_applyPredicate_showsWhyTheLogToolRejectsOneAppliesOneItAcceptsAndUseDefaultGoesBack() {
        let (sut, store, _) = makeSUT(check: { $0 == "nonsense" ? .rejected(reason: "Couldn't parse it.") : .accepted })
        sut.showWindow(nil)

        sut.sources.onApplyPredicate("nonsense")

        XCTAssertTrue(sut.sources.problemText.stringValue.hasSuffix("Couldn't parse it."))
        XCTAssertFalse(sut.sources.problem.isHidden)
        XCTAssertNil(store.saved)

        sut.sources.onApplyPredicate("subsystem == \"x\"")

        XCTAssertEqual(store.saved?.predicateOverride, "subsystem == \"x\"")
        XCTAssertTrue(sut.sources.problem.isHidden)

        sut.sources.onUseDefault()

        XCTAssertNil(store.saved?.predicateOverride)
        XCTAssertEqual(sut.sources.editor.string, LogStreamCommand.defaultPredicate)
    }

    func test_showStore_revealsTheStoresFolderInFinder() {
        var revealed: [URL] = []
        let (sut, _, _) = makeSUT(reveal: { revealed.append($0) })

        sut.data.onShowStore()

        XCTAssertEqual(revealed, [storeDirectory])
    }

    func test_deleteAllOnceConfirmed_emptiesTheHistory() async {
        let archive = EventArchiveStub()
        let (sut, _, tracking) = makeSUT(archive: archive)
        sut.showWindow(nil)
        sut.data.confirm = { _, confirmed in confirmed() }

        sut.data.deleteAll.performClick(nil)

        await tracking.settled()
        XCTAssertEqual(archive.deletions, 1)
    }

    func test_notificationsSwitch_savesOffAndOnAskingForPermissionWhenTurnedOn() {
        let delivery = NotificationDeliverySpy(authorization: .undecided)
        let (sut, store, _) = makeSUT(delivery: delivery)
        sut.showWindow(nil)

        sut.budget.onNotificationsEnabled(false)
        XCTAssertEqual(store.saved?.notificationsEnabled, false)
        XCTAssertEqual(delivery.requests, 0)

        sut.budget.onNotificationsEnabled(true)

        XCTAssertEqual(store.saved?.notificationsEnabled, true)
        XCTAssertEqual(delivery.requests, 1)
    }

    func test_showWindowAndChoosingATab_readThePermissionShowingNotificationsTurnedOffInSystemSettings() {
        let delivery = NotificationDeliverySpy(authorization: .denied)
        let (sut, _, _) = makeSUT(delivery: delivery)

        sut.showWindow(nil)
        XCTAssertFalse(sut.budget.deniedCaption.isHidden)

        delivery.authorization = .authorized
        sut.tabs.selectedTabViewItemIndex = 1
        sut.tabs.selectedTabViewItemIndex = 0

        XCTAssertTrue(sut.budget.deniedCaption.isHidden)
    }

    func test_permissionGivenElsewhereWhileOpen_isFollowedByTheCaption() async {
        let delivery = NotificationDeliverySpy(authorization: .authorized)
        let notifier = AlertNotifier(delivery: delivery) { _, _ in }
        let (sut, _, _) = makeSUT(notifier: notifier)
        sut.showWindow(nil)
        await notifier.refreshAuthorization()

        delivery.authorization = .denied
        await notifier.refreshAuthorization()

        XCTAssertFalse(sut.budget.deniedCaption.isHidden)
    }

    func test_closeAndLetGo_releasesTheWindowAndWhatItsConnectedTo() {
        weak var weakWindow: SettingsWindowController?
        let tracking = makeTracking()
        let notifier = AlertNotifier(delivery: NullNotificationDelivery()) { _, _ in }

        // AppKit keeps the window's controller in the autorelease pool as it's shown and closed.
        autoreleasepool {
            let sut = SettingsComposer.window(tracking: tracking, notifier: notifier, dependencies: AppDependencies(), locale: locale)
            sut.showWindow(nil)
            sut.close()
            weakWindow = sut
        }

        XCTAssertNil(weakWindow)
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")
    private let storeDirectory = URL(fileURLWithPath: "/Users/me/Library/Application Support/Brim/events")

    /// Its permission reads and predicate checks answer at once, so what they start is done when the action returns.
    private func makeSUT(
        saved: Settings? = nil, archive: any EventArchive = NullEventArchive(),
        check: @escaping @MainActor (String) -> LogPredicateChecker.Outcome = { _ in .accepted },
        reveal: @escaping @MainActor (URL) -> Void = { _ in },
        delivery: any NotificationDelivery = NullNotificationDelivery(), notifier: AlertNotifier? = nil,
        file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: SettingsWindowController, store: SettingsStoreStub, tracking: Tracking) {
        let store = SettingsStoreStub(saved: saved)
        let tracking = makeTracking(archive: archive, store: store)
        var dependencies = AppDependencies()
        dependencies.storeDirectory = storeDirectory
        dependencies.checkPredicate = { check($0) }
        dependencies.revealInFinder = reveal
        let notifier = notifier ?? AlertNotifier(delivery: delivery) { _, _ in }
        let sut = SettingsComposer.window(tracking: tracking, notifier: notifier, dependencies: dependencies, locale: locale)
        trackForMemoryLeaks(sut, file: file, line: line)
        // The window holds the tracking and the notifier weakly, as the app delegate keeps them.
        addTeardownBlock { [weak sut] in
            withExtendedLifetime((tracking, notifier)) { sut?.close() }
        }
        return (sut, store, tracking)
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
