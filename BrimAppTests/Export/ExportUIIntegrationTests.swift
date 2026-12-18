import AppKit
import BrimCore
import XCTest

@testable import BrimApp

@MainActor
final class ExportUIIntegrationTests: XCTestCase {
    func test_exportSession_withNothingStoredSaysSoWithoutASavePanel() async {
        let view = ExportViewSpy()
        let (sut, popover, tracking) = makeSUT(view: view)
        tracking.apply(makeSessionStarted("s1"))
        sut.open()

        popover.menuRows.rows[2].press()

        // The export reads the history through the recorder's own task.
        let failed = await eventually { !view.failures.isEmpty }
        XCTAssertTrue(failed, "Expected the export to fail")
        XCTAssertEqual(view.failures.map(\.title), ["Couldn't export the session"])
        XCTAssertTrue(view.panels.isEmpty)
    }

    func test_exportSession_savesAFolderWhereChosenAndShowsTheTwoFilesInIt() async throws {
        let started = makeSessionStarted("s1")
        let view = ExportViewSpy()
        view.destination = makeFolder()
        let (sut, popover, tracking) = makeSUT(view: view, stored: [started])
        tracking.apply(started)
        sut.open()

        popover.menuRows.rows[2].press()

        // The export reads the history through the recorder's own task.
        let revealed = await eventually { !view.revealed.isEmpty }
        XCTAssertTrue(revealed, "Expected the files shown")
        XCTAssertEqual(view.panels.map(\.suggestedName).first?.hasPrefix("Notes - Session 1 · "), true)
        XCTAssertEqual(view.windows, [nil])
        let folder = try XCTUnwrap(view.destination)
        let files = [ExportFileNames.eventsURL(in: folder), ExportFileNames.summaryURL(in: folder)]
        XCTAssertEqual(view.revealed, [files])
        XCTAssertEqual(try Data(contentsOf: files[0]), try EventEncoder.encode([started]))
        let summary = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: files[1])) as? [String: Any])
        XCTAssertEqual(summary["format"] as? String, "brim-session-summary")
        XCTAssertEqual((summary["title"] as? String)?.hasPrefix("Session 1 · "), true)
    }

    func test_inspectorBarsExport_savesTheInspectedSessionWithThePanelOnItsOwn() async throws {
        let (inspected, picked) = (makeSessionStarted("s1"), makeSessionStarted("s2"))
        let view = ExportViewSpy()
        view.destination = makeFolder()
        let (sut, popover, tracking) = makeSUT(view: view, stored: [inspected, picked])
        [inspected, picked].forEach(tracking.apply)
        sut.open()
        let keys = tracking.popover.screen.sessions.map(\.key)
        tracking.popover.select(try XCTUnwrap(keys.first { $0.session == "s1" }))
        tracking.openInspector()
        tracking.popover.select(try XCTUnwrap(keys.first { $0.session == "s2" }))

        popover.inspectorBar.export.performClick(nil)

        // The export reads the history through the recorder's own task.
        let revealed = await eventually { !view.revealed.isEmpty }
        XCTAssertTrue(revealed, "Expected the files shown")
        XCTAssertEqual(view.windows, [nil])
        let folder = try XCTUnwrap(view.destination)
        XCTAssertEqual(try Data(contentsOf: ExportFileNames.eventsURL(in: folder)), try EventEncoder.encode([inspected]))
    }

    func test_inspectorWindowsExport_savesTheInspectedSessionWithThePanelASheetOnTheWindow() async throws {
        let (inspected, other) = (makeSessionStarted("s1"), makeSessionStarted("s2"))
        let view = ExportViewSpy()
        view.destination = makeFolder()
        let (_, _, tracking) = makeSUT(view: view, stored: [inspected, other])
        [inspected, other].forEach(tracking.apply)
        tracking.popover.select(try XCTUnwrap(tracking.popover.screen.sessions.map(\.key).first { $0.session == "s1" }))
        tracking.openInspector()
        tracking.inspector.moveToWindow()
        let window = makeInspectorWindow(tracking: tracking, view: view)

        window.export.performClick(nil)

        // The export reads the history through the recorder's own task.
        let revealed = await eventually { !view.revealed.isEmpty }
        XCTAssertTrue(revealed, "Expected the files shown")
        XCTAssertEqual(view.windows, [window.window])
        let folder = try XCTUnwrap(view.destination)
        XCTAssertEqual(try Data(contentsOf: ExportFileNames.eventsURL(in: folder)), try EventEncoder.encode([inspected]))
    }

    // MARK: - Helpers

    /// The tracking isn't tracked for leaks: the export's task holds it until it ends, which can be after the test.
    private func makeSUT(
        view: ExportViewSpy, stored: [Event] = [], file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: MenuBarPanelController, popover: PopoverViewController, tracking: Tracking) {
        let (sut, popover, tracking, _) = makePopoverPanel(dependencies: dependencies(view: view, stored: stored), file: file, line: line)
        return (sut, popover, tracking)
    }

    /// The inspector's window as the app composes it, never shown.
    private func makeInspectorWindow(
        tracking: Tracking, view: ExportViewSpy, file: StaticString = #filePath, line: UInt = #line
    ) -> InspectorWindowController {
        let window = InspectorComposer.window(tracking: tracking, dependencies: dependencies(view: view, stored: []), showCompareWindow: {})
        trackForMemoryLeaks(window, file: file, line: line)
        return window
    }

    private func dependencies(view: ExportViewSpy, stored: [Event]) -> AppDependencies {
        AppDependencies(
            history: EventArchiveStub(stored: stored),
            exportView: { [view] window in
                view.windows.append(window)
                return view
            })
    }

    private func makeFolder() -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("brim-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }
}

@MainActor
private final class ExportViewSpy: ExportView {
    var windows: [NSWindow?] = []
    private(set) var panels: [ExportPanelViewModel] = []
    private(set) var failures: [ExportAlertViewModel] = []
    private(set) var revealed: [[URL]] = []
    var destination: URL?

    func chooseDestination(_ panel: ExportPanelViewModel) async -> ExportDestination? {
        panels.append(panel)
        return destination.map { ExportDestination(folder: $0, includeText: false) }
    }

    func showFailure(_ alert: ExportAlertViewModel) {
        failures.append(alert)
    }

    func reveal(_ urls: [URL]) {
        revealed.append(urls)
    }
}
