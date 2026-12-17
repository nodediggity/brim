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

        await assertEventually { !store.insertedEvents.isEmpty }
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

        await assertEventually { sut.popoverState.sessions.screen.sessions.first?.requests.first?.text?.prompt == "Hi" }
        await assertEventually { store.insertedEvents.map(\.payload) == [makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))] }
    }

    func test_consume_leavesTextOutWhileCaptureIsOff() async {
        let (sut, store, _, _, _) = makeSUT()
        await sut.restore()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)

        source.send(event(makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))))

        await assertEventually { !store.insertedEvents.isEmpty }
        XCTAssertNil(sut.popoverState.sessions.screen.sessions.first?.requests.first?.text)
        XCTAssertEqual(store.insertedEvents.map(\.payload), [makeRequestCompleted("s1", "r1")])
    }

    func test_updateSettings_turningCaptureOnKeepsTheTextOfLaterEvents() async {
        let (sut, store, _, _, _) = makeSUT()
        await sut.restore()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)

        sut.updateSettings { $0.setCaptureText(true) }
        source.send(event(makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))))

        await assertEventually { sut.popoverState.sessions.screen.sessions.first?.requests.first?.text?.prompt == "Hi" }
        await assertEventually { store.insertedEvents.map(\.payload) == [makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))] }
    }

    func test_updateSettings_turningCaptureOffRemovesTheTextShownAndStoredAtOnce() async {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(captureText: true)
        let (sut, store, _, _, _) = makeSUT(settings: settings)
        await sut.restore()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)
        source.send(event(makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))))
        await assertEventually { !store.insertedEvents.isEmpty }
        var shownOnChange: [String?] = []
        sut.onChange = { [weak sut] in shownOnChange.append(sut?.popoverState.sessions.screen.sessions.first?.requests.first?.text?.prompt ?? nil) }

        sut.updateSettings { $0.setCaptureText(false) }

        XCTAssertNil(sut.popoverState.sessions.screen.sessions.first?.requests.first?.text)
        XCTAssertFalse(sut.settings.captureText)
        XCTAssertEqual(settings.savedSettings.last?.captureText, false)
        XCTAssertEqual(shownOnChange.last, .some(nil), "Expected the last change told to show no text")
        await assertEventually { store.messages.last == .removeCapturedText }
        source.send(event(makeRequestCompleted("s1", "r2", text: .init(prompt: "Again"))))
        await assertEventually { store.insertedEvents.count == 2 }
        XCTAssertEqual(store.insertedEvents.last?.payload, makeRequestCompleted("s1", "r2"))
    }

    func test_restore_leavesTextOutWhenCaptureIsTurnedOffWhileItReads() async {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(captureText: true)
        let (sut, store, _, _, _) = makeSUT(settings: settings, policy: StoragePolicy(captureText: true))
        store.stub {
            $0.retrieval = .success(
                StoredEvents(events: [
                    self.event(makeSessionStarted("s1")), self.event(makeRequestStarted("s1", "r1")),
                    self.event(makeRequestCompleted("s1", "r1", text: .init(prompt: "Hi"))),
                ]))
        }
        let release = store.holdRetrievals()
        let restoring = Task { await sut.restore() }
        await assertEventually { store.messages.contains { if case .retrieve = $0 { true } else { false } } }

        sut.updateSettings { $0.setCaptureText(false) }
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

        sut.updateSettings { $0.setCaptureText(true) }

        XCTAssertEqual(sut.inspectorState.inspected?.captureText, true)
    }

    func test_setPaused_dropsASourcesEventsAndShowsThePauseInTheMenuBar() async throws {
        let (sut, store, glyphs, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)

        sut.setPaused(true)
        source.send(event(makeSessionStarted("s1")))
        try await Task.sleep(for: .milliseconds(50))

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

        await assertEventually { glyphs.glyphs.last?.sourceProblem == true }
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

    func test_launch_leavesTheLogSourceUnstartedWhenItIsTurnedOff() async throws {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(logSourceEnabled: false)
        let (sut, _, _, _, _) = makeSUT(settings: settings)
        let source = EventSourceSpy(kind: .log)

        await sut.launch(makeSources: { [source] })
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(source.controls, [])
    }

    func test_updateSettings_stopsAndStartsTheLogSourceAndKeepsTheSessionsShown() async {
        let (sut, _, _, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        await sut.launch(makeSources: { [source] })
        sut.apply(event(makeSessionStarted("s1")))

        sut.updateSettings { $0.setLogSourceEnabled(false) }
        await assertEventually { source.controls == [.start, .stop] }
        XCTAssertEqual(sut.popoverState.sessions.screen.sessions.map(\.key.session), ["s1"])

        sut.updateSettings { $0.setLogSourceEnabled(true) }
        await assertEventually { source.controls == [.start, .stop, .start] }
    }

    func test_launch_leavesTheProbeSourceUnstartedWhenItIsTurnedOff() async throws {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(probeSourceEnabled: false)
        let (sut, _, _, _, _) = makeSUT(settings: settings)
        let probe = EventSourceSpy(kind: .probe)
        let log = EventSourceSpy(kind: .log)

        await sut.launch(makeSources: { [probe, log] })

        await assertEventually { log.controls == [.start] }
        XCTAssertEqual(probe.controls, [])
    }

    func test_updateSettings_stopsAndStartsTheProbeSourceAlone() async {
        let (sut, _, _, _, _) = makeSUT()
        let probe = EventSourceSpy(kind: .probe)
        let log = EventSourceSpy(kind: .log)
        await sut.launch(makeSources: { [probe, log] })

        sut.updateSettings { $0.setProbeSourceEnabled(false) }
        await assertEventually { probe.controls == [.start, .stop] }

        sut.updateSettings { $0.setProbeSourceEnabled(true) }
        await assertEventually { probe.controls == [.start, .stop, .start] }
        XCTAssertEqual(log.controls, [.start])
    }

    func test_launch_givesTheLogSourceTheSavedPredicateBeforeStartingIt() async {
        let settings = SettingsStoreSpy()
        settings.stubbedSettings = Settings(predicateOverride: "subsystem == \"x\"")
        let (sut, _, _, _, _) = makeSUT(settings: settings)
        let source = EventSourceSpy(kind: .log)

        await sut.launch(makeSources: { [source] })

        await assertEventually { source.controls == [.predicate("subsystem == \"x\""), .start] }
    }

    func test_updateSettings_givesTheLogSourceANewPredicate() async {
        let (sut, _, _, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        await sut.launch(makeSources: { [source] })

        sut.updateSettings { $0.setPredicateOverride("subsystem == \"x\"") }

        await assertEventually { source.controls == [.start, .predicate("subsystem == \"x\"")] }
    }

    func test_launch_restoresTheHistoryThenConsumesTheSourcesItMakes() async {
        let (sut, store, _, _, _) = makeSUT()
        store.stub { $0.retrieval = .success(StoredEvents(events: [self.event(makeSessionStarted("restored"))])) }
        let source = EventSourceSpy(kind: .log)

        await sut.launch(makeSources: { [source] })
        source.send(event(makeSessionStarted("live")))

        await assertEventually { Set(sut.popoverState.sessions.screen.sessions.map(\.key.session)) == ["restored", "live"] }
        await assertEventually { store.insertedEvents.map(\.payload) == [makeSessionStarted("live")] }
    }

    func test_launch_consumesNoSourceUntilTheHistoryIsRestored() async throws {
        let archive = HeldRestoreArchive()
        let sut = Tracking(
            menuBar: MenuBarGlyphViewSpy(), history: archive, names: SessionNamesStoreSpy(), settings: SettingsStoreSpy(),
            inspectorView: InspectorViewStoreSpy(), exportFiles: ExportFileWriterSpy(), storeFailed: { _ in })
        let source = EventSourceSpy(kind: .log)
        let launching = Task { await sut.launch(makeSources: { [source] }) }
        await assertEventually { archive.isRestoring }

        source.send(event(makeSessionStarted("live")))
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(archive.saved, [], "Expected nothing saved while restoring")
        archive.finishRestoring()
        await launching.value

        await assertEventually { archive.saved.map(\.payload) == [makeSessionStarted("live")] }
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
        await assertEventually { self.deletions(in: store) == [self.nowMs + 601_000 + self.dayMs - 7 * self.dayMs] }
    }

    func test_onChange_isToldOfEveryChange() async {
        let (sut, _, _, _, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        var changes = 0
        sut.onChange = { changes += 1 }
        let steps: [(String, () -> Void)] = [
            ("start", { sut.start() }),
            ("apply", { sut.apply(self.event(makeSessionStarted("s1"))) }),
            ("tick", { sut.tick() }),
            ("setPaused", { sut.setPaused(true) }),
            ("the popover", { sut.popover.showEndedSessions() }),
        ]
        for (name, step) in steps {
            let before = changes
            step()
            XCTAssertGreaterThan(changes, before, "Expected \(name) to tell onChange")
        }

        sut.consume(source)
        source.send(.running)
        sut.watchSimulators(updates)
        monitor.yield([makeDevice(state: "Booted")])
        let before = changes
        await assertEventually { changes >= before + 2 }
    }

    func test_watchSimulators_bringsTheListsToThePopoversState() async {
        let (sut, _, _, _, _) = makeSUT()
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        let devices = [makeDevice(state: "Booted")]

        sut.watchSimulators(updates)
        monitor.yield(devices)

        await assertEventually { sut.popoverState.simulators == devices }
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

        await assertEventually { self.deletions(in: store) == [self.nowMs - 2 * self.dayMs] }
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
        await assertEventually { store.messages.last == .deleteAll }
    }

    func test_apply_alertsOnceAsASessionReachesCriticalThenRunsOutOfContext() {
        let (sut, _, _, _, _) = makeSUT()
        let alerts = alerts(from: sut)

        sut.apply(event(completed("s1", "r1", tokens: 3_000)))
        sut.apply(event(completed("s1", "r2", tokens: 3_600)))
        sut.apply(event(completed("s1", "r3", tokens: 3_700)))
        sut.apply(event(.contextExceeded(Event.ContextExceeded(session: "s1"))))
        sut.apply(event(completed("s1", "r4", tokens: 3_700)))

        XCTAssertEqual(alerts.received.map(\.kind), [.critical, .exceeded])
        XCTAssertEqual(alerts.received.map(\.session), [Session.Key(pid: 4242, session: "s1"), Session.Key(pid: 4242, session: "s1")])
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
        sut.updateSettings { $0.setNotificationsEnabled(true) }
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

    func test_openInspector_withoutAPickTakesTheMostRecentlyActiveSession() throws {
        let (sut, _, _, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))
        sut.apply(event(makeSessionStarted("s2"), at: nowMs + 1000))

        sut.openInspector()

        XCTAssertEqual(sut.inspector.inspectedKey, try key(of: "s2", in: sut))
    }

    func test_popoverState_saysTheSourcesAreOffOnlyWhileBothAre() {
        let (sut, _, _, _, _) = makeSUT()
        XCTAssertFalse(sut.popoverState.sourcesOff)

        sut.updateSettings { $0.setLogSourceEnabled(false) }
        XCTAssertFalse(sut.popoverState.sourcesOff)

        sut.updateSettings { $0.setProbeSourceEnabled(false) }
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
        sut.inspector.moveToWindow()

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

    func test_inspector_tellsOfItsChanges() {
        let (sut, _, _, _, _) = makeSUT()
        var changes = 0
        sut.onChange = { changes += 1 }

        sut.inspector.setView(.timing)

        XCTAssertEqual(changes, 1)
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

    func test_openCompare_withoutAPickTakesTheMostRecentlyActiveRunForB() throws {
        let (sut, _, _, _, _) = makeSUT()
        let (first, second) = try startTwoRuns(in: sut)

        sut.openCompare()

        XCTAssertEqual(sut.popoverState.compared?.a?.key, first)
        XCTAssertEqual(sut.popoverState.compared?.b?.key, second)
        XCTAssertEqual(sut.popoverState.compared?.runs.map(\.key), [second, first])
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
        sut.inspector.moveToWindow()

        sut.compareInspectedInWindow()

        XCTAssertNil(sut.popoverState.compared)
        XCTAssertEqual(sut.compareState.compared.b?.key, first)
        XCTAssertEqual(sut.compareState.compared.a?.key, second)
    }

    func test_compareInWindow_comparesTheLatestTwoRunsWhenNoneWereChosen() throws {
        let (sut, _, _, _, _) = makeSUT()
        let (first, second) = try startTwoRuns(in: sut)

        sut.compareInWindow()

        XCTAssertNil(sut.popoverState.compared)
        XCTAssertEqual(sut.compareState.compared.b?.key, second)
        XCTAssertEqual(sut.compareState.compared.a?.key, first)
    }

    func test_compareInWindow_keepsTheRunsChosenBefore() throws {
        let (sut, _, _, _, _) = makeSUT()
        let (first, second) = try startTwoRuns(in: sut)
        sut.compare.setA(second)
        sut.compare.setB(first)

        sut.compareInWindow()

        XCTAssertEqual(sut.compareState.compared.b?.key, first)
        XCTAssertEqual(sut.compareState.compared.a?.key, second)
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

    func test_compare_tellsOfItsChanges() throws {
        let (sut, _, _, _, _) = makeSUT()
        try startTwoRuns(in: sut)
        sut.openCompare()
        var changes = 0
        sut.onChange = { changes += 1 }

        sut.compare.swap()

        XCTAssertEqual(changes, 1)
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

        sut.updateSettings { $0.setNotificationsEnabled(false) }
        XCTAssertFalse(sut.isDue(alert))
        sut.updateSettings { $0.setNotificationsEnabled(true) }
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

    func test_setPaused_alertsNothingForASourcesDroppedEvents() async throws {
        let (sut, _, _, _, _) = makeSUT()
        let alerts = alerts(from: sut)
        let source = EventSourceSpy(kind: .log)
        sut.consume(source)

        sut.setPaused(true)
        source.send(event(completed("s1", "r1", tokens: 3_600)))
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertTrue(alerts.received.isEmpty)
    }

    func test_deinit_releasesTheSourcesItConsumes() async {
        weak var weakSource: EventSourceSpy?
        do {
            let (sut, _, _, _, _) = makeSUT()
            let source = EventSourceSpy(kind: .log)
            let (updates, _) = AsyncStream<[SimulatorDevice]>.makeStream()
            sut.start()
            await sut.launch(makeSources: { [source] })
            sut.watchSimulators(updates)
            source.send(event(makeSessionStarted("s1")))
            sut.tick()
            weakSource = source
        }

        await assertEventually { weakSource == nil }
    }

    // MARK: - Helpers

    /// Holds a restore open until the test finishes it.
    private final class HeldRestoreArchive: EventArchive {
        let storagePolicy = StoragePolicy()
        private let state = Mutex<(saved: [Event], restore: CheckedContinuation<Void, Never>?)>(([], nil))

        var saved: [Event] { state.withLock { $0.saved } }
        var isRestoring: Bool { state.withLock { $0.restore != nil } }

        func save(_ event: Event) { state.withLock { $0.saved.append(event) } }
        func setCaptureText(_ captureText: Bool) -> Int { 0 }
        func stored(since timestamp: Double) -> [Event] { [] }
        func setRetention(_ retention: Retention) {}
        func deleteAll() {}
        func applyRetention() {}

        func restore() async -> StoredEvents {
            await withCheckedContinuation { continuation in state.withLock { $0.restore = continuation } }
            return StoredEvents(events: [])
        }

        func finishRestoring() {
            state.withLock { $0.restore }?.resume()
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
        policy: StoragePolicy = StoragePolicy(),
        exportFiles: ExportFileWriterSpy = ExportFileWriterSpy(), relaunching: ProbeRelaunchConfiguration = .unavailable,
        file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: Tracking, store: EventStoreSpy, glyphs: MenuBarGlyphViewSpy, time: TimeSpy, history: EventHistory) {
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let store = EventStoreSpy()
        let glyphs = MenuBarGlyphViewSpy()
        let history = EventHistory(store: store, policy: policy, now: { time.now() })
        let sut = Tracking(
            menuBar: glyphs, history: history, names: names, settings: settings, inspectorView: InspectorViewStoreSpy(), exportFiles: exportFiles,
            relaunching: relaunching, now: { time.now() }, calendar: utcCalendar, storeFailed: { _ in })
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(history, file: file, line: line)
        return (sut, store, glyphs, time, history)
    }

    func key(of session: SessionID, in sut: Tracking, file: StaticString = #filePath, line: UInt = #line) throws -> Session.Key {
        try XCTUnwrap(sut.popover.screen.sessions.first { $0.key.session == session }?.key, file: file, line: line)
    }

    /// Two sessions with token counts, the second the more recently active.
    @discardableResult
    private func startTwoRuns(in sut: Tracking) throws -> (Session.Key, Session.Key) {
        sut.apply(event(completed("s1", "r1", tokens: 1_000)))
        sut.apply(event(completed("s2", "r1", tokens: 900), at: nowMs + 1000))
        return (try key(of: "s1", in: sut), try key(of: "s2", in: sut))
    }

    private func deletions(in store: EventStoreSpy) -> [Double] {
        store.messages.compactMap { if case .deleteEvents(let before) = $0 { before } else { nil } }
    }
}
