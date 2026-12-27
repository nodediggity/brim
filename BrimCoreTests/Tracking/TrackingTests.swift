import BrimCore
import Foundation
import Synchronization
import XCTest

@MainActor
final class TrackingTests: XCTestCase {
    func test_consume_bringsASourcesEventsToTheSessionsTheHistoryAndTheMenuBar() async {
        let (sut, store, glyphs, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)

        source.send(event(makeSessionStarted("s1")))

        await source.waitUntilEventsTaken(1)
        await store.waitUntilInserted(1)
        XCTAssertEqual(sut.popoverState.sessions.screen.sessions.map(\.key.session), ["s1"])
        XCTAssertEqual(glyphs.glyphs.last?.style, .ok)
        XCTAssertEqual(sut.popoverState.latency.count, 1)
    }

    func test_consume_showsAndStoresTextWhileCaptureIsOn() async {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(captureText: true)
        let (sut, store, _, _, _) = makeSUT(settings: settings)
        await sut.restore()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)

        source.send(event(makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))))

        await source.waitUntilEventsTaken(1)
        XCTAssertEqual(sut.popoverState.sessions.screen.sessions.first?.requests.first?.text?.prompt, "Hi")
        await store.waitUntilInserted(1)
        XCTAssertEqual(store.insertedEvents.map(\.payload), [makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))])
    }

    func test_consume_leavesTextOutWhileCaptureIsOff() async {
        let (sut, store, _, _, _) = makeSUT()
        await sut.restore()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)

        source.send(event(makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))))

        await source.waitUntilEventsTaken(1)
        await store.waitUntilInserted(1)
        XCTAssertNil(sut.popoverState.sessions.screen.sessions.first?.requests.first?.text)
        XCTAssertEqual(store.insertedEvents.map(\.payload), [makeRequestCompleted("s1", "r1")])
    }

    func test_updateSettings_turningCaptureOnKeepsTheTextOfLaterEvents() async {
        let (sut, store, _, _, _) = makeSUT()
        await sut.restore()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)

        sut.updateSettings { $0.captureText = true }
        source.send(event(makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))))

        await source.waitUntilEventsTaken(1)
        XCTAssertEqual(sut.popoverState.sessions.screen.sessions.first?.requests.first?.text?.prompt, "Hi")
        await store.waitUntilInserted(1)
        XCTAssertEqual(store.insertedEvents.map(\.payload), [makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))])
    }

    func test_updateSettings_turningCaptureOffRemovesTheTextShownAndStoredAtOnce() async {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(captureText: true)
        let (sut, store, _, _, _) = makeSUT(settings: settings)
        await sut.restore()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)
        source.send(event(makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))))
        await store.waitUntilInserted(1)
        var shownOnChange: [String?] = []
        sut.onChange = { [weak sut] in shownOnChange.append(sut?.popoverState.sessions.screen.sessions.first?.requests.first?.text?.prompt ?? nil) }

        sut.updateSettings { $0.captureText = false }

        XCTAssertNil(sut.popoverState.sessions.screen.sessions.first?.requests.first?.text)
        XCTAssertFalse(sut.settings.captureText)
        XCTAssertEqual(settings.savedSettings.last?.captureText, false)
        XCTAssertEqual(shownOnChange.last, .some(nil), "Expected the last change told to show no text")
        await store.waitUntil { $0.last == .removeCapturedText }
        source.send(event(makeRequestCompleted("s1", "r2", text: .init(prompt: "Again"))))
        await store.waitUntilInserted(2)
        XCTAssertEqual(store.insertedEvents.last?.payload, makeRequestCompleted("s1", "r2"))
    }

    func test_restore_leavesTextOutWhenCaptureIsTurnedOffWhileItReads() async {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(captureText: true)
        let (sut, store, _, _, _) = makeSUT(settings: settings)
        store.stub {
            $0.retrieval = .success(
                StoredEvents(events: [
                    self.event(makeSessionStarted("s1")), self.event(makeRequestStarted("s1", "r1")),
                    self.event(makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))),
                ]))
        }
        let release = store.holdRetrievals()
        let restoring = Task { await sut.restore() }
        await store.waitUntil { $0.contains { if case .retrieve = $0 { true } else { false } } }

        sut.updateSettings { $0.captureText = false }
        release()
        await restoring.value

        XCTAssertEqual(sut.popoverState.sessions.screen.sessions.first?.requests.count, 1)
        XCTAssertNil(sut.popoverState.sessions.screen.sessions.first?.requests.first?.text)
    }

    func test_inspectorState_showsTheInspectedSessionWithTheCaptureSetting() throws {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))
        sut.inspector.open(preferring: try key(of: "s1", in: sut))
        XCTAssertEqual(sut.inspectorState.inspected?.captureText, false)

        sut.updateSettings { $0.captureText = true }

        XCTAssertEqual(sut.inspectorState.inspected?.captureText, true)
    }

    func test_setPaused_dropsASourcesEventsAndShowsThePauseInTheMenuBar() async {
        let (sut, store, glyphs, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)

        sut.setPaused(true)
        source.send(event(makeSessionStarted("s1")))
        await source.waitUntilEventsTaken(1)

        XCTAssertTrue(sut.popoverState.sessions.screen.sessions.isEmpty)
        XCTAssertTrue(store.insertedEvents.isEmpty)
        XCTAssertEqual(glyphs.glyphs.last?.style, .paused)
    }

    func test_togglePause_pausesThenResumes() {
        let (sut, _, _, _, _) = makeSUT()

        sut.togglePause()
        XCTAssertNotNil(sut.popoverState.pausedAt)
        sut.togglePause()

        XCTAssertNil(sut.popoverState.pausedAt)
    }

    func test_consume_marksASourcesProblemInTheMenuBarAndThePopoversState() async {
        let (sut, _, glyphs, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)

        source.send(.reconnecting(attempt: 1))

        await source.waitUntilHealthTaken(1)
        XCTAssertEqual(glyphs.glyphs.last?.sourceProblem, true)
        XCTAssertEqual(sut.popoverState.sourceHealth, [.log: .reconnecting(attempt: 1)])
    }

    func test_restore_appliesTheStoredEventsWithoutSavingThemAgainAndKeepsTheirCounts() async {
        let (sut, store, glyphs, _, _) = makeSUT()
        store.stub { $0.retrieval = .success(StoredEvents(events: [self.event(makeSessionStarted("s1"))], unreadable: 2)) }

        await sut.restore()

        XCTAssertEqual(sut.popoverState.sessions.screen.sessions.map(\.key.session), ["s1"])
        XCTAssertEqual(sut.restored.events, 1)
        XCTAssertEqual(sut.restored.unreadable, 2)
        XCTAssertEqual(glyphs.glyphs.last?.style, .ok)
        XCTAssertEqual(deletions(in: store), [nowMs - 7 * dayMs], "Expected seven days kept")
        XCTAssertTrue(store.insertedEvents.isEmpty)
    }

    func test_launch_leavesTheLogSourceUnstartedWhenItIsTurnedOff() async {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(logSourceEnabled: false)
        let (sut, _, _, _, _) = makeSUT(settings: settings)
        let source = EventSourceSpy(kind: .log)
        let probe = EventSourceSpy(kind: .probe)

        await sut.launch(makeSources: { [source, probe] })

        await probe.waitUntilControls([.start])
        XCTAssertEqual(source.controls, [], "Expected nothing, the sources being controlled in the order asked")
    }

    func test_updateSettings_stopsAndStartsTheLogSourceAndKeepsTheSessionsShown() async {
        let (sut, _, _, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        await sut.launch(makeSources: { [source] })
        sut.apply(event(makeSessionStarted("s1")))

        sut.updateSettings { $0.logSourceEnabled = false }
        await source.waitUntilControls([.start, .stop])
        XCTAssertEqual(sut.popoverState.sessions.screen.sessions.map(\.key.session), ["s1"])

        sut.updateSettings { $0.logSourceEnabled = true }
        await source.waitUntilControls([.start, .stop, .start])
    }

    func test_launch_leavesTheProbeSourceUnstartedWhenItIsTurnedOff() async {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(probeSourceEnabled: false)
        let (sut, _, _, _, _) = makeSUT(settings: settings)
        let probe = EventSourceSpy(kind: .probe)
        let log = EventSourceSpy(kind: .log)

        await sut.launch(makeSources: { [probe, log] })

        await log.waitUntilControls([.start])
        XCTAssertEqual(probe.controls, [], "Expected nothing, the sources being controlled in the order asked")
    }

    func test_updateSettings_stopsAndStartsTheProbeSourceAlone() async {
        let (sut, _, _, _, _) = makeSUT()
        let probe = EventSourceSpy(kind: .probe)
        let log = EventSourceSpy(kind: .log)
        await sut.launch(makeSources: { [probe, log] })

        sut.updateSettings { $0.probeSourceEnabled = false }
        await probe.waitUntilControls([.start, .stop])

        sut.updateSettings { $0.probeSourceEnabled = true }
        await probe.waitUntilControls([.start, .stop, .start])
        XCTAssertEqual(log.controls, [.start])
    }

    func test_launch_givesTheLogSourceTheSavedPredicateBeforeStartingIt() async {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(predicateOverride: "subsystem == \"x\"")
        let (sut, _, _, _, _) = makeSUT(settings: settings)
        let source = EventSourceSpy(kind: .log)

        await sut.launch(makeSources: { [source] })

        await source.waitUntilControls([.predicate("subsystem == \"x\""), .start])
    }

    func test_updateSettings_givesTheLogSourceANewPredicate() async {
        let (sut, _, _, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        await sut.launch(makeSources: { [source] })

        sut.updateSettings { $0.setPredicateOverride("subsystem == \"x\"") }

        await source.waitUntilControls([.start, .predicate("subsystem == \"x\"")])
    }

    func test_launch_restoresTheHistoryThenConsumesTheSourcesItMakes() async {
        let (sut, store, _, _, _) = makeSUT()
        store.stub { $0.retrieval = .success(StoredEvents(events: [self.event(makeSessionStarted("restored"))])) }
        let source = EventSourceSpy(kind: .log)

        await sut.launch(makeSources: { [source] })
        source.send(event(makeSessionStarted("live")))

        await source.waitUntilEventsTaken(1)
        XCTAssertEqual(Set(sut.popoverState.sessions.screen.sessions.map(\.key.session)), ["restored", "live"])
        await store.waitUntilInserted(1)
        XCTAssertEqual(store.insertedEvents.map(\.payload), [makeSessionStarted("live")])
    }

    func test_launch_consumesNoSourceUntilTheHistoryIsRestored() async {
        let archive = HeldRestoreArchive()
        let sut = Tracking(
            menuBar: MenuBarGlyphViewSpy(), history: archive, names: SessionNamesStoreSpy(), settings: SettingsStoreSpy(),
            inspectorView: InspectorViewStoreSpy(), exportFiles: ExportFileWriterSpy(), storeFailed: { _ in })
        let source = EventSourceSpy(kind: .log)
        let launching = Task { await sut.launch(makeSources: { [source] }) }
        await archive.waitUntilRestoring()

        source.send(event(makeSessionStarted("live")))
        XCTAssertFalse(source.isConsumed, "Expected no source consumed while restoring")
        archive.finishRestoring()
        await launching.value

        await source.waitUntilEventsTaken(1)
        await archive.waitUntilSaved(1)
        XCTAssertEqual(archive.saved.map(\.payload), [makeSessionStarted("live")])
    }

    func test_start_loadsTheNamesSavedInTheLastSevenDays() {
        let kept = Session.Key(pid: 1, session: "kept")
        let dropped = Session.Key(pid: 1, session: "dropped")
        let names = SessionNamesStoreSpy()
        names.stubbedNames.setName("Kept", for: kept, at: nowMs - 7 * dayMs)
        names.stubbedNames.setName("Dropped", for: dropped, at: nowMs - 7 * dayMs - 1)
        let (sut, _, glyphs, _, _) = makeSUT(names: names)

        sut.start()

        XCTAssertEqual(sut.popover.name(for: kept), "Kept")
        XCTAssertNil(sut.popover.name(for: dropped))
        XCTAssertEqual(glyphs.glyphs.map(\.style), [.idle])
    }

    func test_start_keepsTheNamesForAsLongAsTheHistoryKeepsEvents() {
        let kept = Session.Key(pid: 1, session: "kept")
        let dropped = Session.Key(pid: 1, session: "dropped")
        let names = SessionNamesStoreSpy()
        names.stubbedNames.setName("Kept", for: kept, at: nowMs - 3 * dayMs)
        names.stubbedNames.setName("Dropped", for: dropped, at: nowMs - 3 * dayMs - 1)
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(retentionDays: 3)
        let (sut, _, _, _, _) = makeSUT(names: names, settings: settings)

        sut.start()

        XCTAssertEqual(sut.popover.name(for: kept), "Kept")
        XCTAssertNil(sut.popover.name(for: dropped))
    }

    func test_tick_movesTheTimeOnAndAppliesRetentionOnceADay() async {
        let (sut, store, glyphs, time, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))

        time.advance(by: .seconds(601))
        sut.tick()
        XCTAssertEqual(glyphs.glyphs.last?.style, .idle)
        XCTAssertTrue(deletions(in: store).isEmpty)

        time.advance(by: .seconds(86_400))
        sut.tick()
        await store.waitUntil { !deletionsAsked(in: $0).isEmpty }
        XCTAssertEqual(deletions(in: store), [nowMs + 601_000 + dayMs - 7 * dayMs])
    }

    func test_onChange_isToldOfEveryChange() async throws {
        let (sut, _, _, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        _ = try startTwoRuns(in: sut)
        sut.openCompare()
        var changes = 0
        sut.onChange = { changes += 1 }
        let steps: [(String, () -> Void)] = [
            ("start", { sut.start() }),
            ("apply", { sut.apply(self.event(makeSessionStarted("s1"))) }),
            ("tick", { sut.tick() }),
            ("setPaused", { sut.setPaused(true) }),
            ("the popover", { sut.popover.showEndedSessions() }),
            ("the inspector", { sut.inspector.setView(.timing) }),
            ("compare", { sut.compare.swap() }),
        ]
        for (name, step) in steps {
            let before = changes
            step()
            XCTAssertGreaterThan(changes, before, "Expected \(name) to tell onChange")
        }

        let before = changes
        sut.consume(source)
        source.send(.running)
        let watching = sut.watchSimulators(updates)
        monitor.yield([makeDevice(state: "Booted")])
        monitor.finish()
        await source.waitUntilHealthTaken(1)
        await watching.value
        XCTAssertGreaterThanOrEqual(changes, before + 2, "Expected a source's health and a simulator list to tell onChange")
    }

    func test_watchSimulators_bringsTheListsToThePopoversState() async {
        let (sut, _, _, _, _) = makeSUT()
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        let devices = [makeDevice(state: "Booted")]

        let watching = sut.watchSimulators(updates)
        monitor.yield(devices)
        monitor.finish()

        await watching.value
        XCTAssertEqual(sut.popoverState.simulators, devices)
    }

    func test_settled_returnsOnceTheStoreHasDoneWhatItWasAsked() async {
        let (sut, store, _, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)
        source.send(event(makeSessionStarted("s1")))
        await source.waitUntilEventsTaken(1)

        sut.deleteAllData()
        await sut.settled()

        XCTAssertEqual(store.insertedEvents.map(\.payload), [makeSessionStarted("s1")])
        XCTAssertEqual(store.messages.last, .deleteAll)
    }

    func test_apply_endsAnEditWhoseSessionIsNoLongerShownAlone() {
        let (sut, _, _, _, _) = makeSUT()
        let origin = Event.Origin(pid: 100)
        let log = Session.Key(processID: origin.processID, session: "LOG-S1")
        sut.apply(event(makeRequestStarted("LOG-S1", "LOG-R1"), origin: origin, source: .log, at: 1010))
        sut.popover.startRenaming(log)

        sut.apply(event(makeRequestStarted("PROBE-S1", "PROBE-R1"), origin: origin, source: .probe, at: 1000))

        XCTAssertNil(sut.popover.navigation.renamingSession, "Expected the edit ended once the log's session folded into the probe's")
    }

    func test_init_measuresAgainstTheSavedThresholds() {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(warningPercent: 30, criticalPercent: 35)
        let (sut, _, glyphs, _, _) = makeSUT(settings: settings)

        sut.apply(
            event(
                makeRequestCompleted(
                    "s1", "r1", usage: Event.TokenUsage(input: 1_200, output: 300, total: 1_500, exactness: .exact), contextSize: 4096)))

        XCTAssertEqual(sut.settings, settings.stubbedSettings)
        XCTAssertEqual(glyphs.glyphs.last?.style, .critical)
        XCTAssertEqual(sut.popoverState.budget, settings.stubbedSettings.budget)
    }

    func test_updateSettings_showsNewThresholdsAtOnceAndSavesThem() {
        let settings = SettingsStoreSpy()
        let (sut, _, glyphs, _, _) = makeSUT(settings: settings)
        var changes = 0
        sut.onChange = { changes += 1 }
        sut.apply(
            event(
                makeRequestCompleted(
                    "s1", "r1", usage: Event.TokenUsage(input: 1_200, output: 300, total: 1_500, exactness: .exact), contextSize: 4096)))
        changes = 0

        sut.updateSettings { $0.setWarning(30) }
        sut.updateSettings { $0.setCritical(35) }
        sut.updateSettings { $0.setCritical(35) }

        XCTAssertEqual(glyphs.glyphs.map(\.style).suffix(3), [.ok, .warning, .critical])
        XCTAssertEqual(sut.popoverState.budget, ContextBudget(warning: 0.30, critical: 0.35))
        XCTAssertEqual(settings.savedSettings.count, 2)
        XCTAssertEqual(changes, 2)
    }

    func test_restore_keepsAsTheSavedRetentionSays() async {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(retentionDays: 3)
        let (sut, store, _, _, _) = makeSUT(settings: settings)

        await sut.restore()

        XCTAssertEqual(deletions(in: store), [nowMs - 3 * dayMs])
    }

    func test_updateSettings_appliesANewRetentionAtOnceAndKeepsTheSessionsShown() async {
        let (sut, store, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))

        sut.updateSettings { $0.setRetentionDays(2) }
        sut.updateSettings { $0.setWarning(50) }

        await store.waitUntil { !deletionsAsked(in: $0).isEmpty }
        XCTAssertEqual(deletions(in: store), [nowMs - 2 * dayMs])
        XCTAssertEqual(sut.popoverState.sessions.screen.sessions.map(\.key.session), ["s1"])
    }

    func test_deleteAllData_deletesTheHistoryAndItsSessionsAndKeepsNamesAndSettings() async {
        let names = SessionNamesStoreSpy()
        let settings = SettingsStoreSpy()
        let (sut, store, glyphs, _, _) = makeSUT(names: names, settings: settings)
        store.stub { $0.retrieval = .success(StoredEvents(events: [self.event(makeSessionStarted("restored"))], unreadable: 1)) }
        await sut.restore()
        sut.apply(event(makeSessionStarted("live")))
        let restored = Session.Key(pid: 4242, session: "restored")
        sut.popover.select(restored)
        sut.popover.rename(restored, to: "Kept")
        sut.updateSettings { $0.setRetentionDays(3) }
        let saves = (names.savedNames.count, settings.savedSettings.count)

        sut.deleteAllData()

        XCTAssertEqual(sut.popoverState.sessions.screen, .live(.empty, endedToday: 0))
        XCTAssertEqual(sut.popoverState.sessions.groups, [])
        XCTAssertEqual(sut.restored.events, 0)
        XCTAssertEqual(sut.restored.unreadable, 0)
        XCTAssertEqual(glyphs.glyphs.last?.style, .idle)
        XCTAssertEqual(sut.popover.name(for: restored), "Kept")
        XCTAssertEqual(sut.settings.retentionDays, 3)
        XCTAssertEqual(names.savedNames.count, saves.0)
        XCTAssertEqual(settings.savedSettings.count, saves.1)
        await store.waitUntil { $0.last == .deleteAll }
    }

    func test_apply_alertsAgainstTheThresholdsInUse() {
        let (sut, _, _, _, _) = makeSUT()
        let alerts = alerts(from: sut)
        sut.updateSettings {
            $0.setWarning(30)
            $0.setCritical(35)
        }

        sut.apply(event(completed("s1", "r1", tokens: 1_500)))

        XCTAssertEqual(alerts.received.map(\.kind), [.critical])
    }

    func test_apply_withNotificationsOffAlertsNothingButUsesUpWhatWasReached() {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(notificationsEnabled: false)
        let (sut, _, _, _, _) = makeSUT(settings: settings)
        let alerts = alerts(from: sut)

        sut.apply(event(completed("s1", "r1", tokens: 3_600)))
        sut.updateSettings { $0.notificationsEnabled = true }
        sut.apply(event(completed("s1", "r2", tokens: 3_700)))
        sut.apply(event(.contextExceeded(Event.ContextExceeded(session: "s1"))))

        XCTAssertEqual(alerts.received.map(\.kind), [.exceeded])
    }

    func test_restore_alertsNothingForTheRestoredSessionsAndOnlyWhatTheyReachLater() async {
        let (sut, store, _, _, _) = makeSUT()
        let alerts = alerts(from: sut)
        store.stub { $0.retrieval = .success(StoredEvents(events: [self.event(self.completed("s1", "r1", tokens: 3_600))])) }

        await sut.restore()
        sut.apply(event(completed("s1", "r2", tokens: 3_700)))
        sut.apply(event(.contextExceeded(Event.ContextExceeded(session: "s1"))))

        XCTAssertEqual(alerts.received.map(\.kind), [.exceeded])
    }

    func test_apply_doesNotAlertAgainForWhatAFoldedCopyAlerted() {
        let (sut, _, _, _, _) = makeSUT()
        let alerts = alerts(from: sut)
        let origin = Event.Origin(pid: 100)

        sut.apply(event(completed("LOG-S1", "LOG-R1", tokens: 3_600), origin: origin, source: .log, at: 1010))
        sut.apply(event(completed("PROBE-S1", "PROBE-R1", tokens: 3_600), origin: origin, source: .probe, at: 1000))

        XCTAssertEqual(alerts.received.map(\.session), [Session.Key(processID: origin.processID, session: "LOG-S1")])
    }

    func test_deleteAllData_closesTheInspectorsPane() {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))
        sut.inspector.open(preferring: nil)

        sut.deleteAllData()

        XCTAssertFalse(sut.inspector.isInPopover)
    }

    func test_openInspector_takesTheSessionPickedInThePopover() throws {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))
        sut.apply(event(makeSessionStarted("s2"), at: nowMs + 1000))
        let picked = try key(of: "s1", in: sut)
        sut.popover.select(picked)

        sut.openInspector()

        XCTAssertEqual(sut.inspector.inspectedKey, picked)
        XCTAssertTrue(sut.inspector.isInPopover)
    }

    func test_popoverState_saysTheSourcesAreOffOnlyWhileBothAre() {
        let (sut, _, _, _, _) = makeSUT()
        XCTAssertFalse(sut.popoverState.sourcesOff)

        sut.updateSettings { $0.logSourceEnabled = false }
        XCTAssertFalse(sut.popoverState.sourcesOff)

        sut.updateSettings { $0.probeSourceEnabled = false }
        XCTAssertTrue(sut.popoverState.sourcesOff)
    }

    func test_popoverState_offersTheInspectorOnceThereIsASession() {
        let (sut, _, _, _, _) = makeSUT()
        XCTAssertFalse(sut.popoverState.canOpenInspector)

        sut.apply(event(makeSessionStarted("s1")))

        XCTAssertTrue(sut.popoverState.canOpenInspector)
    }

    func test_popoverState_inspectsTheSessionInItsViewOnlyWhileThePopoverIsGrown() throws {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))
        sut.inspector.setView(.timing)
        XCTAssertNil(sut.popoverState.inspected)

        sut.openInspector()
        XCTAssertEqual(sut.popoverState.inspected?.session.key, try key(of: "s1", in: sut))
        XCTAssertEqual(sut.popoverState.inspected?.view, .timing)

        sut.inspector.closePane()
        XCTAssertNil(sut.popoverState.inspected)
    }

    func test_inspectorState_keepsTheSessionInspectedOnceItMovesToTheWindow() throws {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))
        XCTAssertNil(sut.inspectorState.inspected)

        sut.openInspector()
        sut.inspector.closePane()

        XCTAssertEqual(sut.inspectorState.inspected?.session.key, try key(of: "s1", in: sut))
        XCTAssertNil(sut.popoverState.inspected)
    }

    func test_inspectedSession_carriesTheNameTheUserGaveIt() throws {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))
        sut.popover.rename(try key(of: "s1", in: sut), to: "Trip planner")

        sut.openInspector()

        XCTAssertEqual(sut.inspectorState.inspected?.name, "Trip planner")
        XCTAssertEqual(sut.popoverState.inspected?.name, "Trip planner")
    }

    func test_openSession_showsTheSessionWithThePopoverAtItsOwnSize() throws {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))
        sut.apply(event(makeSessionStarted("s2")))
        sut.openInspector()

        sut.openSession(try key(of: "s1", in: sut))

        XCTAssertNil(sut.popoverState.inspected)
        XCTAssertEqual(sut.popover.navigation.selectedSession, try key(of: "s1", in: sut))
    }

    func test_goBack_leavesTheInspectorsPaneBeforeGoingBackInThePopover() throws {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))
        sut.apply(event(makeSessionStarted("s2")))
        sut.popover.select(try key(of: "s1", in: sut))
        sut.openInspector()

        XCTAssertTrue(sut.goBack(), "Expected the pane left")
        XCTAssertNil(sut.popoverState.inspected)
        XCTAssertEqual(sut.popover.navigation.selectedSession, try key(of: "s1", in: sut))

        XCTAssertTrue(sut.goBack(), "Expected the popover back on its list")
        XCTAssertNil(sut.popover.navigation.selectedSession)

        XCTAssertFalse(sut.goBack(), "Expected nothing left to go back from")
    }

    func test_states_offerCompareOnceTwoRunsHaveTokenCounts() {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(completed("s1", "r1", tokens: 1_000)))
        sut.apply(event(makeSessionStarted("s2")))
        XCTAssertFalse(sut.popoverState.canCompare)
        XCTAssertFalse(sut.inspectorState.canCompare)

        sut.apply(event(completed("s2", "r1", tokens: 1_000)))

        XCTAssertTrue(sut.popoverState.canCompare)
        XCTAssertTrue(sut.inspectorState.canCompare)
    }

    func test_openCompare_takesTheSessionPickedInThePopoverForB() throws {
        let (sut, _, _, _, _) = makeSUT()
        let (first, _) = try startTwoRuns(in: sut)
        sut.popover.select(first)

        sut.openCompare()

        XCTAssertEqual(sut.popoverState.compared?.b?.key, first)
        XCTAssertNil(sut.popoverState.inspected)
    }

    func test_compareInspected_comparesTheInspectedSessionOverTheInspector() throws {
        let (sut, _, _, _, _) = makeSUT()
        let (first, second) = try startTwoRuns(in: sut)
        sut.popover.select(first)
        sut.openInspector()
        sut.popover.select(second)

        sut.compareInspected()

        XCTAssertEqual(sut.popoverState.compared?.b?.key, first)
        XCTAssertEqual(sut.popoverState.inspected?.session.key, first)
    }

    func test_goBack_leavesCompareThenTheInspectorThenGoesBackInThePopover() throws {
        let (sut, _, _, _, _) = makeSUT()
        let (first, _) = try startTwoRuns(in: sut)
        sut.popover.select(first)
        sut.openInspector()
        sut.compareInspected()

        XCTAssertTrue(sut.goBack(), "Expected Compare left")
        XCTAssertNil(sut.popoverState.compared)
        XCTAssertNotNil(sut.popoverState.inspected)

        XCTAssertTrue(sut.goBack(), "Expected the inspector left")
        XCTAssertNil(sut.popoverState.inspected)

        XCTAssertTrue(sut.goBack(), "Expected the popover back on its list")
        XCTAssertFalse(sut.goBack(), "Expected nothing left to go back from")
    }

    func test_moveCompareToWindow_returnsThePopoverToItsOwnSizeAndKeepsTheRuns() throws {
        let (sut, _, _, _, _) = makeSUT()
        let (first, second) = try startTwoRuns(in: sut)
        sut.openInspector()
        sut.compareInspected()

        sut.moveCompareToWindow()

        XCTAssertNil(sut.popoverState.compared)
        XCTAssertNil(sut.popoverState.inspected)
        XCTAssertEqual(sut.compareState.compared.a?.key, first)
        XCTAssertEqual(sut.compareState.compared.b?.key, second)
    }

    func test_compareInspectedInWindow_comparesTheInspectedSessionWithoutGrowingThePopover() throws {
        let (sut, _, _, _, _) = makeSUT()
        let (first, second) = try startTwoRuns(in: sut)
        sut.popover.select(first)
        sut.openInspector()
        sut.inspector.closePane()

        sut.compareInspectedInWindow()

        XCTAssertNil(sut.popoverState.compared)
        XCTAssertEqual(sut.compareState.compared.b?.key, first)
        XCTAssertEqual(sut.compareState.compared.a?.key, second)
    }

    func test_compareChoosingNoRun_comparesTheLatestTwoRunsWhenNoneWereChosen() throws {
        let (sut, _, _, _, _) = makeSUT()
        let (first, second) = try startTwoRuns(in: sut)

        sut.compare.choose(b: nil)

        XCTAssertNil(sut.popoverState.compared)
        XCTAssertEqual(sut.compareState.compared.b?.key, second)
        XCTAssertEqual(sut.compareState.compared.a?.key, first)
    }

    func test_openSession_leavesCompare() throws {
        let (sut, _, _, _, _) = makeSUT()
        let (first, _) = try startTwoRuns(in: sut)
        sut.openCompare()

        sut.openSession(first)

        XCTAssertNil(sut.popoverState.compared)
    }

    func test_compareState_carriesTheNamesTheUserGaveTheRuns() throws {
        let (sut, _, _, _, _) = makeSUT()
        let (first, second) = try startTwoRuns(in: sut)
        sut.popover.rename(first, to: "Trip planner")

        let compared = sut.compareState.compared

        XCTAssertEqual(compared.names, [first: "Trip planner"])
        XCTAssertEqual(sut.compareState.numbers[second], sut.inspectorState.numbers[second])
    }

    func test_deleteAllData_forgetsWhatWasAlerted() {
        let (sut, _, _, _, _) = makeSUT()
        let alerts = alerts(from: sut)
        sut.apply(event(completed("s1", "r1", tokens: 3_600)))

        sut.deleteAllData()
        sut.apply(event(completed("s1", "r2", tokens: 3_600)))

        XCTAssertEqual(alerts.received.map(\.kind), [.critical, .critical])
    }

    func test_notification_wordsAnAlertWithTheUsersNameForItsSession() throws {
        let (sut, _, _, _, _) = makeSUT()
        let alerts = alerts(from: sut)
        sut.apply(event(completed("s1", "r1", tokens: 3_600)))
        sut.popover.rename(Session.Key(pid: 4242, session: "s1"), to: "Checkout")

        let notification = try XCTUnwrap(sut.notification(for: try XCTUnwrap(alerts.received.first), locale: Locale(identifier: "en_GB")))

        XCTAssertEqual(notification.title, "Notes is at 88% of its context")
        XCTAssertEqual(notification.body, "Checkout · 3,600 / 4,096 tokens. It's past the critical level.")
    }

    func test_isDue_whileNotificationsAreOnAndItsSessionIsStillThere() throws {
        let (sut, _, _, _, _) = makeSUT()
        let alerts = alerts(from: sut)
        sut.apply(event(completed("s1", "r1", tokens: 3_600)))
        let alert = try XCTUnwrap(alerts.received.first)
        XCTAssertTrue(sut.isDue(alert))

        sut.updateSettings { $0.notificationsEnabled = false }
        XCTAssertFalse(sut.isDue(alert))
        sut.updateSettings { $0.notificationsEnabled = true }
        XCTAssertTrue(sut.isDue(alert))

        sut.deleteAllData()
        XCTAssertFalse(sut.isDue(alert))
    }

    func test_notification_ofASessionThatIsGoneIsNone() throws {
        let (sut, _, _, _, _) = makeSUT()
        let alerts = alerts(from: sut)
        sut.apply(event(completed("s1", "r1", tokens: 3_600)))
        let alert = try XCTUnwrap(alerts.received.first)

        sut.deleteAllData()

        XCTAssertNil(sut.notification(for: alert, locale: Locale(identifier: "en_GB")))
    }

    func test_deinit_releasesTheSourcesItConsumes() async {
        let released: SpyRecord<Bool>
        do {
            let (sut, _, _, _, _) = makeSUT(heldUntilSettled: false)
            let source = EventSourceSpy(kind: .log)
            let (updates, _) = AsyncStream<[SimulatorDevice]>.makeStream()
            sut.start()
            await sut.launch(makeSources: { [source] })
            sut.watchSimulators(updates)
            source.send(event(makeSessionStarted("s1")))
            sut.tick()
            await sut.settled()
            released = source.released
        }

        await released.wait(until: { $0 }, "the source released")
    }

    // MARK: - Helpers

    /// Holds a restore open until the test finishes it.
    private final class HeldRestoreArchive: EventArchive {
        private let state = SpyRecord<(saved: [Event], restore: CheckedContinuation<Void, Never>?)>(([], nil))

        var saved: [Event] { state.value.saved }

        func waitUntilRestoring(file: StaticString = #filePath, line: UInt = #line) async {
            await state.wait(until: { $0.restore != nil }, "the restore", file: file, line: line)
        }

        func waitUntilSaved(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
            await state.wait(until: { $0.saved.count >= count }, "\(count) saves", file: file, line: line)
        }

        func save(_ event: Event) { state.update { $0.saved.append(event) } }
        func removeCapturedText() -> Int { 0 }
        func stored(since timestamp: Double) -> [Event] { [] }
        func setRetention(_ retention: Retention) {}
        func deleteAll() {}
        func applyRetention() {}

        func restore(captureText: Bool) async -> StoredEvents {
            await withCheckedContinuation { continuation in state.update { $0.restore = continuation } }
            return StoredEvents(events: [])
        }

        func finishRestoring() {
            state.value.restore?.resume()
        }
    }

    private final class AlertsSpy {
        var received: [ThresholdAlerts.Alert] = []
    }

    private func alerts(from sut: Tracking) -> AlertsSpy {
        let spy = AlertsSpy()
        sut.onAlert = { [spy] in spy.received.append($0) }
        return spy
    }

    func completed(_ session: SessionID, _ request: RequestID, tokens: Int) -> Event.Payload {
        makeRequestCompleted(session, request, usage: Event.TokenUsage(input: tokens, output: 0, total: tokens, exactness: .exact), contextSize: 4096)
    }

    var nowMs: Double { 1_800_000_000_000 }
    var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }
    private let dayMs: Double = 86_400_000

    func event(
        _ payload: Event.Payload, origin: Event.Origin = Event.Origin(pid: 4242, process: "Notes"), source: Event.SourceKind = .log,
        at timestamp: Double? = nil
    ) -> Event {
        makeEvent(payload, origin: origin, source: source, timestamp: timestamp ?? nowMs)
    }

    func makeSUT(
        names: SessionNamesStoreSpy = SessionNamesStoreSpy(), settings: SettingsStoreSpy = SettingsStoreSpy(),
        exportFiles: ExportFileWriterSpy = ExportFileWriterSpy(), relaunching: ProbeRelaunchConfiguration = .unavailable,
        heldUntilSettled: Bool = true, file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: Tracking, store: EventStoreSpy, glyphs: MenuBarGlyphViewSpy, time: TimeSpy, history: EventHistory) {
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let store = EventStoreSpy()
        let glyphs = MenuBarGlyphViewSpy()
        let history = EventHistory(store: store, now: { time.now() })
        let sut = Tracking(
            menuBar: glyphs, history: history, names: names, settings: settings, inspectorView: InspectorViewStoreSpy(), exportFiles: exportFiles,
            relaunching: relaunching, now: { time.now() }, calendar: utcCalendar, storeFailed: { _ in })
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(history, file: file, line: line)
        if heldUntilSettled { settleBeforeLeakChecks(sut) }
        return (sut, store, glyphs, time, history)
    }

    func key(of session: SessionID, in sut: Tracking, file: StaticString = #filePath, line: UInt = #line) throws -> Session.Key {
        try XCTUnwrap(sut.popover.screen.sessions.first { $0.key.session == session }?.key, file: file, line: line)
    }

    /// A save still in flight holds the history until the recorder's worker gets the main actor back, which can be after
    /// the test returns; settling first, then letting go of `sut`, leaves the leak checks only real cycles to find.
    /// Teardown blocks run last added first, so this one runs before the leak checks.
    private func settleBeforeLeakChecks(_ sut: Tracking) {
        let held = Held(sut)
        addTeardownBlock { @MainActor in
            await held.value?.settled()
            held.value = nil
        }
    }

    /// Two sessions with token counts, the second the more recently active.
    @discardableResult
    private func startTwoRuns(in sut: Tracking) throws -> (Session.Key, Session.Key) {
        sut.apply(event(completed("s1", "r1", tokens: 1_000)))
        sut.apply(event(completed("s2", "r1", tokens: 900), at: nowMs + 1000))
        return (try key(of: "s1", in: sut), try key(of: "s2", in: sut))
    }

    private func deletions(in store: EventStoreSpy) -> [Double] {
        deletionsAsked(in: store.messages)
    }
}

private func deletionsAsked(in messages: [EventStoreSpy.Message]) -> [Double] {
    messages.compactMap { if case .deleteEvents(let before) = $0 { before } else { nil } }
}

@MainActor
private final class Held {
    var value: Tracking?
    init(_ value: Tracking) { self.value = value }
}
