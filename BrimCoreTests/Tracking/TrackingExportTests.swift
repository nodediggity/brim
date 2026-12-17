// swift-format-ignore-file: AlwaysUseLowerCamelCase

import BrimCore
import Foundation
import XCTest

extension TrackingTests {
    func test_prepareExport_withoutASessionIsNoneAndReadsNothing() async throws {
        let (sut, store, _, _, _) = makeSUT()

        let prepared = try await sut.prepareExport(locale: english)

        XCTAssertNil(prepared)
        XCTAssertEqual(store.messages, [])
    }

    func test_prepareExport_readsTheSessionPickedInThePopover() async throws {
        let (sut, store, _, _, _) = makeSUT()
        let (first, second) = (event(makeSessionStarted("s1")), event(makeSessionStarted("s2"), at: nowMs + 1_000))
        [first, second].forEach(sut.apply)
        let picked = try key(of: "s1", in: sut)
        sut.popover.select(picked)
        sut.popover.rename(picked, to: "Trip planner chat")
        store.stub { $0.retrieval = .success(StoredEvents(events: [first, second])) }

        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)

        XCTAssertEqual(store.messages, [.retrieve(since: nowMs - 60_000)])
        XCTAssertEqual(prepared.key, picked)
        XCTAssertEqual(prepared.panel.suggestedName, "Notes - Trip planner chat")
    }

    func test_prepareExport_withoutAPickReadsTheMostRecentlyActiveSession() async throws {
        let (sut, store, _, _, _) = makeSUT()
        let (first, second) = (event(makeSessionStarted("s1")), event(makeSessionStarted("s2"), at: nowMs + 1_000))
        [first, second].forEach(sut.apply)
        store.stub { $0.retrieval = .success(StoredEvents(events: [first, second])) }

        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)

        XCTAssertEqual(prepared.key, try key(of: "s2", in: sut))
    }

    func test_prepareInspectedExport_readsTheInspectedSession() async throws {
        let (sut, store, _, _, _) = makeSUT()
        let (first, second) = (event(makeSessionStarted("s1")), event(makeSessionStarted("s2"), at: nowMs + 1_000))
        [first, second].forEach(sut.apply)
        let (inspected, picked) = (try key(of: "s1", in: sut), try key(of: "s2", in: sut))
        sut.popover.select(inspected)
        sut.openInspector()
        sut.popover.select(picked)
        store.stub { $0.retrieval = .success(StoredEvents(events: [first, second])) }

        let result = try await sut.prepareInspectedExport(locale: english)
        let prepared = try XCTUnwrap(result)

        XCTAssertEqual(prepared.key, inspected)
    }

    func test_prepareInspectedExport_withoutAnInspectedSessionIsNone() async throws {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))

        let prepared = try await sut.prepareInspectedExport(locale: english)

        XCTAssertNil(prepared)
    }

    func test_prepareExport_readsAfterTheRetentionAlreadyAskedFor() async throws {
        let (sut, store, _, _, _) = makeSUT()
        let started = event(makeSessionStarted("s1"))
        sut.apply(started)
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }

        sut.updateSettings { $0.setRetentionDays(3) }
        _ = try await sut.prepareExport(locale: english)

        XCTAssertEqual(store.messages.last, .retrieve(since: nowMs - 60_000))
        XCTAssertTrue(store.messages.dropLast().contains { if case .deleteEvents = $0 { true } else { false } })
    }

    func test_prepareExport_deliversNothingStored() async throws {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))

        do {
            _ = try await sut.prepareExport(locale: english)
            XCTFail("Expected nothing stored")
        } catch {
            XCTAssertEqual(error as? SessionExportError, .nothingStored)
        }
    }

    func test_writeExport_readsAgainAndWritesTheSessionAsOfSavingInTheFolder() async throws {
        let files = ExportFileWriterSpy()
        let (sut, store, _, time, _) = makeSUT(exportFiles: files)
        let started = event(makeSessionStarted("s1"))
        sut.apply(started)
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }
        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)
        let later = event(completed("s1", "r1", tokens: 2_100), at: nowMs + 1_000)
        sut.apply(later)
        store.stub { $0.retrieval = .success(StoredEvents(events: [started, later])) }
        time.advance(by: .seconds(60))
        let folder = URL(fileURLWithPath: "/tmp/Run")

        let written = try await sut.writeExport(prepared, to: ExportDestination(folder: folder, includeText: false), locale: english)

        let (eventsURL, summaryURL) = (folder.appendingPathComponent("Run.ndjson"), folder.appendingPathComponent("Run.summary.json"))
        XCTAssertEqual(written, [eventsURL, summaryURL])
        XCTAssertEqual(store.messages, [.retrieve(since: nowMs - 60_000), .retrieve(since: nowMs - 60_000)])
        XCTAssertEqual(files.actions.first, .createFolder(folder))
        XCTAssertEqual(data(writtenTo: eventsURL, by: files), try EventEncoder.encode([started, later]))
        let summary = try XCTUnwrap(try JSONSerialization.jsonObject(with: XCTUnwrap(data(writtenTo: summaryURL, by: files))) as? [String: Any])
        XCTAssertEqual(summary["exportedAt"] as? String, "2027-01-15T08:01:00Z")
    }

    func test_writeExport_ofASessionDeletedSincePreparedDeliversNothingStoredAndWritesNothing() async throws {
        let files = ExportFileWriterSpy()
        let (sut, store, _, _, _) = makeSUT(exportFiles: files)
        let started = event(makeSessionStarted("s1"))
        sut.apply(started)
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }
        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)

        sut.deleteAllData()

        do {
            _ = try await sut.writeExport(
                prepared, to: ExportDestination(folder: URL(fileURLWithPath: "/tmp/Run"), includeText: false), locale: english)
            XCTFail("Expected nothing stored")
        } catch {
            XCTAssertEqual(error as? SessionExportError, .nothingStored)
        }
        XCTAssertEqual(files.actions, [])
    }

    func test_writeExport_summarisesWithTheTitleTheSimulatorAndTheSettingsThresholds() async throws {
        let files = ExportFileWriterSpy()
        let (sut, store, _, _, _) = makeSUT(exportFiles: files)
        let origin = Event.Origin(udid: "SIM-A", pid: 4242, process: "Notes")
        let started = event(makeSessionStarted("s1"), origin: origin)
        sut.apply(started)
        sut.apply(event(completed("s1", "r1", tokens: 2_100), origin: origin))
        sut.updateSettings { $0.setWarning(50) }
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        sut.watchSimulators(updates)
        monitor.yield([makeDevice(udid: "SIM-A", name: "iPhone 17 Pro", state: "Booted")])
        await assertEventually { !sut.popoverState.simulators.isEmpty }
        sut.popover.rename(try key(of: "s1", in: sut), to: "Trip planner chat")
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }
        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)
        let folder = URL(fileURLWithPath: "/tmp/Run")

        _ = try await sut.writeExport(prepared, to: ExportDestination(folder: folder, includeText: false), locale: english)

        let written = try XCTUnwrap(data(writtenTo: folder.appendingPathComponent("Run.summary.json"), by: files))
        let summary = try XCTUnwrap(try JSONSerialization.jsonObject(with: written) as? [String: Any])
        XCTAssertEqual(summary["title"] as? String, "Trip planner chat")
        XCTAssertEqual((summary["device"] as? [String: Any])?["name"] as? String, "iPhone 17 Pro")
        XCTAssertEqual(summary["level"] as? String, "warning")
        XCTAssertEqual(summary["exportedAt"] as? String, "2027-01-15T08:00:00Z")
    }

    func test_prepareExport_offersToIncludeTheTextOnlyForASessionWithSome() async throws {
        let (sut, store, _, _, _) = makeSUT()
        let started = event(makeSessionStarted("s1"))
        sut.apply(started)
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }
        let without = try await sut.prepareExport(locale: english)
        XCTAssertNil(try XCTUnwrap(without).panel.includeTextTitle)

        sut.updateSettings { $0.setCaptureText(true) }
        sut.apply(event(makeRequestStarted("s1", "r1")))
        sut.apply(event(makeRequestCompleted("s1", "r1", text: Event.RequestText(prompt: "Plan a trip"))))
        let with = try await sut.prepareExport(locale: english)

        XCTAssertEqual(try XCTUnwrap(with).panel.includeTextTitle, "Include captured text")
    }

    func test_writeExport_includesTheTextAsChosen() async throws {
        let files = ExportFileWriterSpy()
        let (sut, store, _, _, _) = makeSUT(exportFiles: files)
        sut.updateSettings { $0.setCaptureText(true) }
        let events = [
            event(makeSessionStarted("s1")), event(makeRequestStarted("s1", "r1")),
            event(makeRequestCompleted("s1", "r1", text: Event.RequestText(prompt: "Plan a trip"))),
        ]
        events.forEach(sut.apply)
        store.stub { $0.retrieval = .success(StoredEvents(events: events)) }
        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)
        let (leftOut, kept) = (URL(fileURLWithPath: "/tmp/Left"), URL(fileURLWithPath: "/tmp/Kept"))

        _ = try await sut.writeExport(prepared, to: ExportDestination(folder: leftOut, includeText: false), locale: english)
        _ = try await sut.writeExport(prepared, to: ExportDestination(folder: kept, includeText: true), locale: english)

        let left = ["Left.ndjson", "Left.summary.json"].map { written(leftOut.appendingPathComponent($0), by: files) }
        let included = ["Kept.ndjson", "Kept.summary.json"].map { written(kept.appendingPathComponent($0), by: files) }
        XCTAssertEqual(left.map { $0.contains("Plan a trip") }, [false, false])
        XCTAssertEqual(included.map { $0.contains("Plan a trip") }, [true, true])
    }

    func test_writeExport_leavesTheTextOutWhenCaptureIsTurnedOffWhileItReads() async throws {
        let files = ExportFileWriterSpy()
        let (sut, store, _, _, _) = makeSUT(exportFiles: files)
        sut.updateSettings { $0.setCaptureText(true) }
        let events = [
            event(makeSessionStarted("s1")), event(makeRequestStarted("s1", "r1")),
            event(makeRequestCompleted("s1", "r1", text: Event.RequestText(prompt: "Plan a trip"))),
        ]
        events.forEach(sut.apply)
        store.stub { $0.retrieval = .success(StoredEvents(events: events)) }
        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)
        let folder = URL(fileURLWithPath: "/tmp/Run")
        let retrievals = store.messages.count
        let release = store.holdRetrievals()
        let writing = Task { try await sut.writeExport(prepared, to: ExportDestination(folder: folder, includeText: true), locale: english) }
        await assertEventually { store.messages.count > retrievals }

        sut.updateSettings { $0.setCaptureText(false) }
        release()
        _ = try await writing.value

        let written = ["Run.ndjson", "Run.summary.json"].map { self.written(folder.appendingPathComponent($0), by: files) }
        XCTAssertEqual(written.map { $0.contains("Plan a trip") }, [false, false])
        XCTAssertEqual(written.map(\.isEmpty), [false, false])
    }

    func test_export_savesThePopoversSessionThroughTheView() async throws {
        let (sut, store, _, _, _) = makeSUT()
        let started = event(makeSessionStarted("s1"))
        sut.apply(started)
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }
        let view = ExportViewSpy()
        view.destination = ExportDestination(folder: URL(fileURLWithPath: "/tmp/Run"), includeText: false)

        await sut.export(view: view, locale: english)

        XCTAssertEqual(view.asked, 1)
        XCTAssertEqual(view.revealed.map { $0.map(\.lastPathComponent) }, [["Run.ndjson", "Run.summary.json"]])
    }

    func test_export_whileOneIsInProgressDoesNothing() async throws {
        let (sut, store, _, _, _) = makeSUT()
        let started = event(makeSessionStarted("s1"))
        sut.apply(started)
        sut.openInspector()
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }
        let (first, second) = (ExportViewSpy(holds: true), ExportViewSpy())
        let running = Task { await sut.export(view: first, locale: english) }
        await assertEventually { first.asked == 1 }

        await sut.export(view: second, locale: english)
        await sut.exportInspected(view: second, locale: english)

        XCTAssertEqual(second.asked, 0)
        first.release()
        await running.value
        await sut.exportInspected(view: second, locale: english)
        XCTAssertEqual(second.asked, 1)
    }

    // MARK: - Helpers

    final class ExportViewSpy: ExportView {
        private(set) var asked = 0
        private(set) var revealed: [[URL]] = []
        var destination: ExportDestination?
        private let holds: Bool
        private var held: CheckedContinuation<Void, Never>?

        init(holds: Bool = false) {
            self.holds = holds
        }

        func chooseDestination(_ panel: ExportPanelViewModel) async -> ExportDestination? {
            asked += 1
            if holds { await withCheckedContinuation { held = $0 } }
            return destination
        }

        func release() {
            held?.resume()
            held = nil
        }

        func showFailure(_ alert: ExportAlertViewModel) {}

        func reveal(_ urls: [URL]) {
            revealed.append(urls)
        }
    }

    private var english: Locale { Locale(identifier: "en_GB") }

    private func written(_ url: URL, by files: ExportFileWriterSpy) -> String {
        String(decoding: data(writtenTo: url, by: files) ?? Data(), as: UTF8.self)
    }

    private func data(writtenTo url: URL, by files: ExportFileWriterSpy) -> Data? {
        files.actions.lazy.compactMap { if case .write(let data, let written) = $0, written == url { data } else { nil } }.first
    }
}
