@testable import BrimApp
import AppKit
import BrimCore
import Synchronization
import Testing

@MainActor
struct ExportUIIntegrationTests {
    @Test("Export Session… with nothing stored says so without a save panel")
    func nothingStored() async throws {
        let view = ExportViewSpy()
        let (sut, popover, cleanup) = makeSUT(view: view)
        defer { cleanup() }
        try #require(sut.tracking).apply(makeSessionStarted("s1"))
        try open(sut)

        popover.menuRows.rows[2].press()

        #expect(await eventually { !view.failures.isEmpty })
        #expect(view.failures.map(\.title) == ["Couldn't export the session"])
        #expect(view.panels.isEmpty)
    }

    @Test("Export Session… saves a folder where chosen and shows the two files in it")
    func savesAndReveals() async throws {
        let started = makeSessionStarted("s1")
        let view = ExportViewSpy()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("brim-\(UUID().uuidString)")
        view.destination = folder
        let (sut, popover, cleanup) = makeSUT(view: view, stored: [started])
        defer {
            cleanup()
            try? FileManager.default.removeItem(at: folder)
        }
        try #require(sut.tracking).apply(started)
        try open(sut)

        popover.menuRows.rows[2].press()

        #expect(await eventually { !view.revealed.isEmpty })
        #expect(view.panels.map(\.suggestedName).first?.hasPrefix("Notes - Session 1 · ") == true)
        #expect(view.windows == [nil])
        let files = [ExportFileNames.eventsURL(in: folder), ExportFileNames.summaryURL(in: folder)]
        #expect(view.revealed == [files])
        #expect(try Data(contentsOf: files[0]) == EventEncoder.encode([started]))
        let summary = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: files[1])) as? [String: Any])
        #expect(summary["format"] as? String == "brim-session-summary")
        #expect((summary["title"] as? String)?.hasPrefix("Session 1 · ") == true)
    }

    @Test("The inspector bar's Export saves the inspected session, the panel on its own")
    func fromTheBar() async throws {
        let (inspected, picked) = (makeSessionStarted("s1"), makeSessionStarted("s2"))
        let view = ExportViewSpy()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("brim-\(UUID().uuidString)")
        view.destination = folder
        let (sut, popover, cleanup) = makeSUT(view: view, stored: [inspected, picked])
        defer {
            cleanup()
            try? FileManager.default.removeItem(at: folder)
        }
        let tracking = try #require(sut.tracking)
        [inspected, picked].forEach(tracking.apply)
        try open(sut)
        let keys = tracking.popover.screen.sessions.map(\.key)
        tracking.popover.select(try #require(keys.first { $0.session == "s1" }))
        tracking.openInspector()
        tracking.popover.select(try #require(keys.first { $0.session == "s2" }))

        popover.inspectorBar.export.performClick(nil)

        #expect(await eventually { !view.revealed.isEmpty })
        #expect(view.windows == [nil])
        #expect(try Data(contentsOf: ExportFileNames.eventsURL(in: folder)) == EventEncoder.encode([inspected]))
    }

    @Test("The inspector window's Export saves the inspected session, the panel a sheet on the window")
    func fromTheWindow() async throws {
        let (inspected, other) = (makeSessionStarted("s1"), makeSessionStarted("s2"))
        let view = ExportViewSpy()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("brim-\(UUID().uuidString)")
        view.destination = folder
        let (sut, _, cleanup) = makeSUT(view: view, stored: [inspected, other])
        defer {
            cleanup()
            try? FileManager.default.removeItem(at: folder)
        }
        let tracking = try #require(sut.tracking)
        [inspected, other].forEach(tracking.apply)
        tracking.popover.select(try #require(tracking.popover.screen.sessions.map(\.key).first { $0.session == "s1" }))
        tracking.openInspector()
        tracking.inspector.moveToWindow()
        sut.showInspectorWindow()
        let window = try #require(sut.inspectorWindow)

        window.export.performClick(nil)

        #expect(await eventually { !view.revealed.isEmpty })
        #expect(view.windows == [window.window])
        #expect(try Data(contentsOf: ExportFileNames.eventsURL(in: folder)) == EventEncoder.encode([inspected]))
    }

    private func makeSUT(view: ExportViewSpy, stored: [Event] = []) -> (AppDelegate, PopoverViewController, () -> Void) {
        let sut = AppDelegate()
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        placeUnderTheMenuBar(statusItem)
        sut.configure(statusItem: statusItem, dependencies: AppDependencies(history: StoredArchive(stored), exportView: { [view] window in
            view.windows.append(window)
            return view
        }))
        let popover = sut.panel?.content as! PopoverViewController
        return (sut, popover, {
            sut.inspectorWindow?.close()
            sut.panel?.close()
            NSStatusBar.system.removeStatusItem(statusItem)
        })
    }

    private func open(_ sut: AppDelegate) throws {
        let button = try #require(sut.statusItem?.button)
        if sut.panel?.isShown == false { sut.panel?.show(under: button) }
    }
}

@MainActor
private final class ExportViewSpy: ExportView {
    var windows: [NSWindow?] = []
    private(set) var panels: [ExportPanelViewModel] = []
    private(set) var failures: [ExportAlertViewModel] = []
    private(set) var revealed: [[URL]] = []
    var destination: URL?

    func chooseDestination(_ panel: ExportPanelViewModel) async -> URL? {
        panels.append(panel)
        return destination
    }

    func showFailure(_ alert: ExportAlertViewModel) {
        failures.append(alert)
    }

    func reveal(_ urls: [URL]) {
        revealed.append(urls)
    }
}

/// Keeps nothing, and gives back the events it was made with.
private final class StoredArchive: EventArchive {
    let storagePolicy = StoragePolicy()
    private let events: [Event]

    init(_ events: [Event]) {
        self.events = events
    }

    func save(_ event: Event) {}
    func setCaptureText(_ captureText: Bool) -> Int { 0 }
    func stored(since timestamp: Double) -> [Event] { events }
    func restore() -> StoredEvents { StoredEvents(events: []) }
    func setRetention(_ retention: Retention) {}
    func applyRetention() {}
    func deleteAll() {}
}
