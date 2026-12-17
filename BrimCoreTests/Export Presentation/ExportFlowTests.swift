import BrimCore
import Foundation
import XCTest

@MainActor
final class ExportFlowTests: XCTestCase {
    func test_run_withoutASessionDoesNothing() async {
        let view = ExportViewSpy()
        var writes = 0

        await ExportFlow.run(
            prepare: { nil },
            write: { _, _ in
                writes += 1
                return []
            }, view: view, locale: english)

        XCTAssertEqual(view.messages, [])
        XCTAssertEqual(writes, 0)
    }

    func test_run_showsTheFailureWithoutAPanelWhenNothingIsStored() async {
        let view = ExportViewSpy()

        await ExportFlow.run(prepare: { throw SessionExportError.nothingStored }, write: { _, _ in [] }, view: view, locale: english)

        XCTAssertEqual(view.messages, [.showFailure(ExportPresenter.failure(SessionExportError.nothingStored, locale: english))])
    }

    func test_run_writesNothingWhenThePanelIsCancelled() async {
        let view = ExportViewSpy()
        var writes = 0

        await ExportFlow.run(
            prepare: { prepared },
            write: { _, _ in
                writes += 1
                return []
            }, view: view, locale: english)

        XCTAssertEqual(view.messages, [.chooseDestination(prepared.panel)])
        XCTAssertEqual(writes, 0)
    }

    func test_run_writesWhereChosenAndRevealsTheFiles() async {
        let view = ExportViewSpy()
        view.destination = ExportDestination(folder: URL(fileURLWithPath: "/tmp/Run"), includeText: true)
        var written: [(PreparedExport, ExportDestination)] = []
        let files = [URL(fileURLWithPath: "/tmp/Run/Run.ndjson"), URL(fileURLWithPath: "/tmp/Run/Run.summary.json")]

        await ExportFlow.run(
            prepare: { prepared },
            write: {
                written.append(($0, $1))
                return files
            }, view: view, locale: english)

        XCTAssertEqual(written.map(\.0), [prepared])
        XCTAssertEqual(written.map(\.1), [ExportDestination(folder: URL(fileURLWithPath: "/tmp/Run"), includeText: true)])
        XCTAssertEqual(view.messages, [.chooseDestination(prepared.panel), .reveal(files)])
    }

    func test_run_showsAWriteFailure() async {
        let view = ExportViewSpy()
        view.destination = ExportDestination(folder: URL(fileURLWithPath: "/tmp/Run"), includeText: true)
        let error = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "The disk is full."])

        await ExportFlow.run(prepare: { prepared }, write: { _, _ in throw error }, view: view, locale: english)

        XCTAssertEqual(view.messages, [.chooseDestination(prepared.panel), .showFailure(ExportPresenter.failure(error, locale: english))])
    }

    // MARK: - Helpers

    private let english = Locale(identifier: "en_GB")
    private let prepared = PreparedExport(
        key: Session.Key(udid: "SIM-A", pid: 4242, session: "s1"),
        panel: ExportPanelViewModel(title: "Export Session", message: "Saves…", suggestedName: "Notes - Run", includeTextTitle: nil))

    private final class ExportViewSpy: ExportView {
        enum Message: Equatable {
            case chooseDestination(ExportPanelViewModel)
            case showFailure(ExportAlertViewModel)
            case reveal([URL])
        }

        private(set) var messages: [Message] = []
        var destination: ExportDestination?

        func chooseDestination(_ panel: ExportPanelViewModel) async -> ExportDestination? {
            messages.append(.chooseDestination(panel))
            return destination
        }

        func showFailure(_ alert: ExportAlertViewModel) {
            messages.append(.showFailure(alert))
        }

        func reveal(_ urls: [URL]) {
            messages.append(.reveal(urls))
        }
    }
}
