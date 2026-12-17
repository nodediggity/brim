import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class SettingsSnapshotTests: XCTestCase {
    override func setUpWithError() throws {
        try skipUnlessTheMainDisplayIs2x()
    }

    func test_budget() {
        assert(
            {
                let view = BudgetSettingsView()
                view.display(makeSettingsViewModel().budget)
                return view
            }, named: "settings-budget")
    }

    func test_budget_withNotificationsOffInSystemSettings() {
        assert(
            {
                let view = BudgetSettingsView()
                view.display(makeSettingsViewModel(notificationAuthorization: .denied).budget)
                return view
            }, named: "settings-budget-denied")
    }

    func test_sources() {
        assert(
            {
                let view = SourcesSettingsView()
                view.display(makeSettingsViewModel().sources)
                return view
            }, named: "settings-sources")
    }

    func test_sources_withAProblem() {
        assert(
            {
                let view = SourcesSettingsView()
                view.display(makeSettingsViewModel(predicateProblem: .rejected(reason: "Couldn't parse the predicate.")).sources)
                return view
            }, named: "settings-sources-problem")
    }

    func test_data() {
        assert(
            {
                let view = DataSettingsView()
                view.display(makeSettingsViewModel(restored: (1_204, 3)).data)
                return view
            }, named: "settings-data")
    }

    // MARK: - Helpers

    private func assert(_ view: () -> NSView, named name: String, record: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        assertSnapshots(of: view, width: SettingsFormPage.width, named: name, record: record, file: file, line: line)
    }
}
