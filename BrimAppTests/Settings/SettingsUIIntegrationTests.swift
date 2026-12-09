@testable import BrimApp
import BrimCore
import Cocoa
import Synchronization
import Testing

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

    @Test("Turning the log source off and changing the retention save them")
    func sourceAndRetention() {
        let (sut, store, cleanup) = makeSUT()
        defer { cleanup() }
        sut.showWindow(nil)

        sut.sources.onLogSourceEnabled(false)
        sut.data.onRetentionDays(14)

        #expect(store.saved?.logSourceEnabled == false)
        #expect(store.saved?.retentionDays == 14)
        #expect(sut.sources.logSwitch.state == .off)
        #expect(sut.data.retentionValue.stringValue == "14 days")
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
        let archive = ArchiveSpy()
        let (sut, _, cleanup) = makeSUT(archive: archive)
        defer { cleanup() }
        sut.showWindow(nil)
        sut.data.confirm = { _, confirmed in confirmed() }

        sut.data.deleteAll.performClick(nil)

        #expect(await eventually { archive.deletions == 1 })
    }

    @Test("Closed and let go, the window and what it's connected to are released")
    func released() async {
        weak var weakWindow: SettingsWindowController?
        let tracking = makeTracking()
        do {
            let sut = SettingsComposer.window(tracking: tracking, dependencies: AppDependencies(), locale: locale)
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
        check: @escaping @MainActor (String) -> LogPredicateChecker.Outcome = { _ in .accepted }, reveal: @escaping @MainActor (URL) -> Void = { _ in }
    ) -> (sut: SettingsWindowController, store: SettingsStoreStub, cleanup: () -> Void) {
        let store = SettingsStoreStub(saved: saved)
        let tracking = makeTracking(archive: archive, store: store)
        var dependencies = AppDependencies()
        dependencies.storeDirectory = storeDirectory
        dependencies.checkPredicate = { check($0) }
        dependencies.revealInFinder = reveal
        let sut = SettingsComposer.window(tracking: tracking, dependencies: dependencies, locale: locale)
        return (sut, store, { withExtendedLifetime(tracking) { sut.close() } })
    }

    private func makeTracking(archive: any EventArchive = NullEventArchive(), store: any SettingsStore = NullSettingsStore()) -> Tracking {
        Tracking(menuBar: MenuBarGlyphViewDummy(), history: archive, names: NullSessionNamesStore(), settings: store, storeFailed: { _ in })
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

private final class ArchiveSpy: EventArchive {
    private let deleted = Mutex(0)
    let storagePolicy = StoragePolicy()

    var deletions: Int { deleted.withLock { $0 } }

    func save(_ event: Event) {}
    func setCaptureText(_ captureText: Bool) -> Int { 0 }
    func restore() -> StoredEvents { StoredEvents(events: []) }
    func setRetention(_ retention: Retention) {}
    func applyRetention() {}
    func deleteAll() { deleted.withLock { $0 += 1 } }
}
