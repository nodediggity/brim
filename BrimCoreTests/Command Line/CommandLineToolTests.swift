import BrimCore
import Foundation
import Synchronization
import XCTest

/// Whole commands: the arguments and what the sources report go in, and what is printed and the exit code come out.
final class CommandLineToolTests: XCTestCase {
    func test_run_printsWhatEachRequestUsedAndPasses() async {
        let result = await run(["run", "com.example.Chat", "--requests", "2", "--max-context", "75%"], hearing: twoRequests)

        XCTAssertEqual(
            result.output,
            """
            Chat · iPhone 17 (iOS 27.1) · 2 requests

              #   Input   Output       Context    Time
              1      79       35      114 (3%)   2.9 s
              2   1,200      300   1,500 (37%)   4.6 s

            PASSED  the most context used was 1,500 (37%); the limit is 75%
            """)
        XCTAssertEqual(result.errors, "Waiting for 2 requests from com.example.Chat on iPhone 17 (iOS 27.1)…")
        XCTAssertEqual(result.exitCode, .passed)
    }

    func test_run_failsOverTheLimit() async {
        let result = await run(["run", "com.example.Chat", "--requests", "2", "--max-context", "1000"], hearing: twoRequests)

        XCTAssertEqual(result.lastLine, "FAILED  the most context used was 1,500 (37%); the limit is 1000")
        XCTAssertEqual(result.exitCode, .didNotPass)
    }

    func test_run_doesNotPassAFailedRequest() async {
        let events = [completed("r1", exact(79, 35)), completed("r2", nil, failed: true)]

        let result = await run(["run", "com.example.Chat", "--requests", "2", "--max-context", "3000"], hearing: events)

        XCTAssertEqual(result.lastLine, "FAILED  a request failed")
        XCTAssertEqual(result.exitCode, .didNotPass)
    }

    func test_run_doesNotPassARequestWithoutCounts() async {
        let result = await run(["run", "com.example.Chat", "--requests", "1"], hearing: [completed("r1", nil)])

        XCTAssertEqual(result.lastLine, "FAILED  not every request could be measured")
        XCTAssertEqual(result.exitCode, .didNotPass)
    }

    func test_run_waitsThroughAPauseForAnOverflow() async {
        let overflowing = [
            makeEvent(.contextExceeded(.init(session: "s1", tokenCount: 4200, contextSize: 4096)), origin: chat),
            completed("r2", nil),
        ]
        let inputs = [.event(completed("r1", exact(79, 35)))] + times(1...60) + overflowing.map(CommandInput.event) + times(61...64)

        let result = await run(["run", "com.example.Chat", "--requests", "2"], inputs: inputs)

        XCTAssertEqual(result.lastLine, "FAILED  a session ran out of context")
        XCTAssertEqual(result.exitCode, .didNotPass)
    }

    func test_run_withoutACountStopsOnceQuietAndSaysSo() async {
        let result = await run(["run", "com.example.Chat"], inputs: twoRequests.map(CommandInput.event) + times(1...10))

        XCTAssertTrue(
            result.output.contains("Stopped after 10 quiet seconds. Use --requests to say how many requests to wait for."), result.output)
        XCTAssertEqual(result.errors, "Waiting for com.example.Chat on iPhone 17 (iOS 27.1) to make requests, then go quiet…")
        XCTAssertEqual(result.exitCode, .passed)
    }

    func test_run_timesOut() async {
        let result = await run(
            ["run", "com.example.Chat", "--requests", "3", "--timeout", "30"], inputs: twoRequests.map(CommandInput.event) + times(1...30))

        XCTAssertEqual(result.output, "")
        XCTAssertEqual(result.lastError, "brim: Timed out after 30 s: 2 of 3 requests finished.")
        XCTAssertEqual(result.exitCode, .couldNotFinish)
    }

    func test_run_failsWhenTheAppQuitsEarly() async {
        let result = await run(
            ["run", "com.example.Chat", "--requests", "3"], inputs: twoRequests.map(CommandInput.event) + times(1...4), appIsRunning: false)

        XCTAssertEqual(result.lastError, "brim: The app quit: 2 of 3 requests finished.")
        XCTAssertEqual(result.exitCode, .couldNotFinish)
    }

    func test_run_reportsAnAppThatQuitWhenItIsDone() async {
        let result = await run(["run", "com.example.Chat"], inputs: twoRequests.map(CommandInput.event) + times(1...4), appIsRunning: false)

        XCTAssertEqual(result.exitCode, .passed)
    }

    func test_run_asJSONCanBeReadBack() async throws {
        let result = await run(["run", "com.example.Chat", "--requests", "2", "--max-context", "75%", "--json"], hearing: twoRequests)

        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(result.output.utf8)) as? [String: Any])
        XCTAssertEqual(json["format"] as? String, "brim-run")
        XCTAssertEqual(json["version"] as? Int, 1)
        XCTAssertEqual(json["verdict"] as? String, "passed")
        XCTAssertEqual(json["ended"] as? String, "requests")
        XCTAssertEqual(json["maxContext"] as? String, "75%")
        let sessions = try RunReportFile.sessions(in: Data(result.output.utf8))
        XCTAssertEqual(sessions.map(\.contextTokens), [1500])
        XCTAssertEqual(sessions.first?.requests.map(\.usage), [exact(79, 35), exact(1200, 300)])
    }

    func test_run_leavesOutCapturedTextUnlessAskedFor() async {
        let events = [completed("r1", exact(79, 35), text: .init(prompt: "Plan a trip", response: "Pack light"))]
        let arguments = ["run", "com.example.Chat", "--requests", "1"]

        for format in [[], ["--json"]] {
            let without = await run(arguments + format, hearing: events)
            let with = await run(arguments + format + ["--include-text"], hearing: events)

            XCTAssertFalse(without.output.contains("Plan a trip"), without.output)
            XCTAssertFalse(without.output.contains("Pack light"), without.output)
            XCTAssertEqual(without.launches.map(\.captureText), [false])
            XCTAssertTrue(with.output.contains("Plan a trip"), with.output)
            XCTAssertTrue(with.output.contains("Pack light"), with.output)
            XCTAssertEqual(with.launches.map(\.captureText), [true])
        }
    }

    func test_run_listensBeforeItLaunchesTheAppWithItsArguments() async {
        let result = await run(["run", "com.example.Chat", "--requests", "1", "--", "-scenario", "demo"], hearing: twoRequests)

        XCTAssertEqual(result.steps, ["listen logAndProbe", "launch"])
        XCTAssertEqual(
            result.launches, [.init(bundleID: "com.example.Chat", udid: "SIM-A", arguments: ["-scenario", "demo"], captureText: false)])
    }

    func test_run_installsAnAppGivenItsPath() async {
        for app in ["build/Chat.app", "Chat.app"] {
            let result = await run(
                ["run", app, "--requests", "1"], hearing: twoRequests, folders: ["Chat.app"],
                files: ["\(app)/Info.plist": info("com.example.Chat", platform: "iPhoneSimulator")])

            XCTAssertEqual(result.steps, ["install \(app) on SIM-A", "listen logAndProbe", "launch"])
            XCTAssertEqual(result.launches.map(\.bundleID), ["com.example.Installed"])
        }
    }

    func test_run_takesABundleIdentifierEndingInAppForOne() async {
        let result = await run(["run", "com.example.app", "--requests", "1"], hearing: twoRequests)

        XCTAssertEqual(result.launches.map(\.bundleID), ["com.example.app"])
    }

    func test_run_relaunchesAMacAppGivenItsPathAndReportsOnThisMac() async {
        let result = await run(["run", "build/Notes.app", "--requests", "2"], hearing: twoRequests(from: notes), files: notesInfo)

        XCTAssertEqual(
            result.output,
            """
            Notes · This Mac · 2 requests

              #   Input   Output       Context    Time
              1      79       35      114 (3%)   2.9 s
              2   1,200      300   1,500 (37%)   4.6 s

            PASSED  the most context used was 1,500 (37%)
            """)
        XCTAssertEqual(result.errors, "Waiting for 2 requests from com.example.Notes on This Mac…")
        XCTAssertEqual(result.steps, ["entitlements build/Notes.app", "listen logAndProbe at /tmp/brim/probe.sock", "launch on the Mac"])
        XCTAssertEqual(
            result.macLaunches,
            [
                .init(
                    app: MacApp(path: "build/Notes.app", bundleID: "com.example.Notes", isSandboxed: false), socketPath: "/tmp/brim/probe.sock",
                    arguments: [], captureText: false)
            ])
        XCTAssertEqual(result.exitCode, .passed)
    }

    func test_run_findsAMacAppByItsBundleIdentifierWhenToldItIsOne() async {
        let result = await run(
            ["run", "com.example.Notes", "--mac", "--requests", "2", "--include-text", "--", "-scenario", "demo"],
            hearing: twoRequests(from: notes), macApps: ["com.example.Notes": "/Applications/Notes.app"])

        XCTAssertEqual(result.steps.prefix(2), ["find com.example.Notes", "entitlements /Applications/Notes.app"])
        XCTAssertEqual(result.macLaunches.map(\.app.path), ["/Applications/Notes.app"])
        XCTAssertEqual(result.macLaunches.map(\.arguments), [["-scenario", "demo"]])
        XCTAssertEqual(result.macLaunches.map(\.captureText), [true])
        XCTAssertEqual(result.exitCode, .passed)
    }

    func test_run_listensInsideASandboxedMacAppsContainer() async {
        let result = await run(
            ["run", "build/Notes.app", "--requests", "2"], hearing: twoRequests(from: notes), files: notesInfo,
            entitlements: entitlements(sandboxed: true))

        XCTAssertEqual(result.steps.dropFirst().first, "listen logAndProbe at /Users/me/Library/Containers/com.example.Notes/Data/tmp/brim-1.sock")
        XCTAssertEqual(result.macLaunches.map(\.socketPath), ["/Users/me/Library/Containers/com.example.Notes/Data/tmp/brim-1.sock"])
    }

    func test_run_saysWhenTheProbeDidNotLoadIntoAMacApp() async {
        let fromTheLog = twoRequests(from: notes).map { Event(timestamp: $0.timestamp, source: .log, origin: $0.origin, payload: $0.payload) }

        let result = await run(["run", "build/Notes.app", "--requests", "2"], hearing: fromTheLog, files: notesInfo)

        XCTAssertEqual(
            result.errors.components(separatedBy: "\n").last,
            "brim: The probe didn't load into Notes, so only the log was heard. If the app uses the hardened runtime, add "
                + "com.apple.security.cs.disable-library-validation to its Debug entitlements.")
        XCTAssertEqual(result.exitCode, .passed)
    }

    func test_run_saysWhyAMacAppCannotBeRun() async {
        let releaseBuild = Data(#"<plist version="1.0"><dict/></plist>"#.utf8)
        let notLaunched = NSError(domain: "Test", code: 1, userInfo: [NSLocalizedDescriptionKey: "The application can't be opened."])
        let cases: [(String, Result)] = [
            (
                "brim: There's no Mac app com.example.Notes. Give the path of the built app instead.",
                await run(["run", "com.example.Notes", "--mac"], hearing: [])
            ),
            (
                "brim: build/Notes.app can't be debugged, so the probe can't load into it. Use a Debug build.",
                await run(["run", "build/Notes.app"], hearing: [], files: notesInfo, entitlements: releaseBuild)
            ),
            (
                "brim: com.example.Notes is sandboxed and hasn't been run yet, so it has no container for Brim's socket. Run it once, then try again.",
                await run(
                    ["run", "build/Notes.app"], hearing: [], files: notesInfo, entitlements: entitlements(sandboxed: true),
                    macSocketError: MacSocketPath.Failure.noContainer(bundleID: "com.example.Notes"))
            ),
            (
                "brim: build/Notes.app is a Mac app, so it doesn't run on a simulator. Leave out --device.",
                await run(["run", "build/Notes.app", "--device", "iPhone 17"], hearing: [], files: notesInfo)
            ),
            (
                "brim: build/Chat.app is built for iPhoneOS. Brim runs apps built for a simulator or for the Mac.",
                await run(
                    ["run", "build/Chat.app"], hearing: [], files: ["build/Chat.app/Info.plist": info("com.example.Chat", platform: "iPhoneOS")])
            ),
            (
                "brim: Couldn't launch com.example.Notes.\nThe application can't be opened.",
                await run(["run", "build/Notes.app"], hearing: [], launchError: notLaunched, files: notesInfo)
            ),
            (
                "brim: com.example.Notes quit as it opened. Run it from Xcode to see why.",
                await run(["run", "build/Notes.app"], hearing: [], launchError: MacAppLauncher.Failure.quitAtLaunch, files: notesInfo)
            ),
            (
                "brim: A copy of com.example.Notes that was running (pid 11) wouldn't quit, even when forced.",
                await run(["run", "build/Notes.app"], hearing: [], launchError: MacAppLauncher.Failure.stillRunning(pid: 11), files: notesInfo)
            ),
        ]
        for (message, result) in cases {
            XCTAssertEqual(result.errors, message)
            XCTAssertEqual(result.exitCode, .couldNotFinish, message)
        }
    }

    func test_run_choosesTheSimulatorByNameOrUDID() async {
        let booted = [iPhone, makeDevice(udid: "SIM-B", name: "iPad", state: "Booted"), makeDevice(udid: "SIM-C", name: "Off", state: "Shutdown")]

        for (device, udid) in [("iPad", "SIM-B"), ("ipad", "SIM-B"), ("SIM-A", "SIM-A")] {
            let result = await run(["run", "com.example.Chat", "--requests", "1", "--device", device], hearing: twoRequests, simulators: booted)
            XCTAssertEqual(result.launches.map(\.udid), [udid], device)
        }
        await assertFails("brim: Several simulators are booted: iPad, iPhone 17. Choose one with --device.", [], booted)
        await assertFails("brim: No booted simulator is called Off.", ["--device", "Off"], booted)
        await assertFails("brim: No simulator is booted.", [], [])
        await assertFails(
            "brim: More than one booted simulator is called iPhone 17. Give its UDID instead.", ["--device", "iPhone 17"],
            [iPhone, makeDevice(udid: "SIM-D", name: "iPhone 17", state: "Booted")])
    }

    func test_run_saysWhenTheAppCouldNotBeLaunchedAndWhatSimctlSaid() async {
        let error = ProcessRunner.NonZeroExit(
            command: ["simctl"], status: 4, endedBySignal: false, standardError: "Simulator device failed to launch.\n")

        let result = await run(["run", "com.example.Chat"], hearing: [], launchError: error)

        XCTAssertEqual(
            result.errors,
            "brim: Couldn't launch com.example.Chat on iPhone 17 (iOS 27.1). Is it installed?\nSimulator device failed to launch.")
        XCTAssertEqual(result.exitCode, .couldNotFinish)
    }

    func test_run_warnsOnceWhenTheProbeIsOff() async {
        let status = makeEvent(.probeStatus(.init(state: .disabled, detail: "iOS 99 isn't supported")), origin: chat)

        let result = await run(["run", "com.example.Chat", "--requests", "2"], hearing: [status, status] + twoRequests)

        XCTAssertEqual(result.errors.components(separatedBy: "brim: Probe off in Chat: iOS 99 isn't supported").count, 2, result.errors)
        XCTAssertEqual(result.exitCode, .passed)
    }

    func test_run_failsWhenListeningStops() async {
        let result = await run(["run", "com.example.Chat"], inputs: [])

        XCTAssertEqual(result.lastError, "brim: Listening stopped before the run was over.")
        XCTAssertEqual(result.exitCode, .couldNotFinish)
    }

    func test_run_showsEachSessionOfSeveral() async {
        let events = [completed("r1", exact(79, 35), session: "s1"), completed("r2", exact(90, 10), session: "s2")]

        let result = await run(["run", "com.example.Chat", "--requests", "2"], hearing: events)

        XCTAssertTrue(result.output.contains("Session 1\n  #"), result.output)
        XCTAssertTrue(result.output.contains("Session 2\n  #"), result.output)
    }

    func test_run_judgesTheSessionThatUsedTheMostContext() async {
        for limit in ["1000", "20%"] {
            let events = [completed("r1", exact(1200, 300)), completed("r2", exact(79, 35), session: "s2", at: 10_000)]

            let result = await run(["run", "com.example.Chat", "--requests", "2", "--max-context", limit], hearing: events)

            XCTAssertEqual(result.lastLine, "FAILED  the most context used was 1,500 (37%); the limit is \(limit)")
        }
    }

    func test_run_saysWhenCountsAreNotExact() async {
        let usage = Event.TokenUsage(input: 79, output: 35, total: 114, exactness: .counted)

        let result = await run(["run", "com.example.Chat", "--requests", "1"], hearing: [completed("r1", usage)])

        XCTAssertTrue(result.output.contains("114 (3%) counted"), result.output)
    }

    func test_watch_printsEachFinishedRequestOfTheAppUnderItsRun() async {
        let other = makeEvent(
            makeRequestCompleted("x", "y", usage: exact(1, 1)), origin: Event.Origin(udid: "SIM-A", pid: 7, bundleID: "com.example.Other"))
        let events = [twoRequests[0], other, twoRequests[1], overflow()]

        let result = await run(["watch", "--app", "com.example.Chat"], hearing: events)

        XCTAssertEqual(
            result.output,
            """
            Chat · iPhone 17 (iOS 27.1) · run 1 · 10:19:57\u{202F}AM
              1      79 in      35 out   context    114 (3%)     2.9 s
              2   1,200 in     300 out   context 1,500 (37%)     4.6 s
              ran out of context
            """)
        XCTAssertEqual(result.steps, ["listen log"])
        XCTAssertEqual(result.exitCode, .passed)
    }

    func test_watch_showsAMacAppUnderThisMac() async {
        let result = await run(["watch"], hearing: twoRequests(from: notes))

        XCTAssertEqual(result.output.components(separatedBy: "\n").first, "Notes · This Mac · run 1 · 10:19:57\u{202F}AM")
    }

    func test_watch_startsANewRunWhenTheAppIsLaunchedAgainAndShowsLargeChanges() async {
        let events = [
            completed("r1", exact(100, 20)), completed("r2", exact(400, 100)), completed("r3", exact(900, 100)),
            completed("r1", exact(100, 31), from: relaunched, at: 60_000), completed("r2", exact(350, 100), from: relaunched, at: 61_000),
            completed("r3", exact(1000, 100), from: relaunched, at: 62_000), completed("r4", exact(2000, 100), from: relaunched, at: 63_000),
        ]

        let result = await run(["watch"], hearing: events)

        XCTAssertEqual(
            result.output.components(separatedBy: "\n").suffix(6),
            [
                "", "Chat · iPhone 17 (iOS 27.1) · run 2 · 10:21:00\u{202F}AM",
                "  1     100 in      31 out   context    131 (3%)         —",
                "  2     350 in     100 out   context   450 (11%)         —   -50 context",
                "  3   1,000 in     100 out   context 1,100 (27%)         —   +100 context",
                "  4   2,000 in     100 out   context 2,100 (51%)         —",
            ])
    }

    func test_watch_comparesARunWithTheOneBeforeIt() async {
        let third = Event.Origin(udid: "SIM-A", pid: 4444, bundleID: "com.example.Chat", process: "Chat")
        let events = [completed("r1", exact(100, 0)), completed("r1", exact(200, 0), from: relaunched), completed("r1", exact(300, 0), from: third)]

        let result = await run(["watch"], hearing: events)

        XCTAssertTrue(result.output.contains("run 3"), result.output)
        XCTAssertEqual(result.lastLine?.suffix(12), "+100 context")
    }

    func test_watch_comparesARunOnlyWithTheAppsOwnLastRunOnThatSimulator() async {
        let other = Event.Origin(udid: "SIM-A", pid: 7, bundleID: "com.example.Other", process: "Other")
        let elsewhere = Event.Origin(udid: "SIM-B", pid: 8, bundleID: "com.example.Chat", process: "Chat")
        let events = [
            completed("r1", exact(100, 0)), completed("r1", exact(500, 0), from: other), completed("r1", exact(900, 0), from: elsewhere),
            completed("r1", exact(200, 0), from: relaunched),
        ]

        let result = await run(["watch"], hearing: events)

        let lines = result.output.components(separatedBy: "\n")
        XCTAssertEqual(
            lines.filter { $0.contains("run") }.map { $0.components(separatedBy: " · ").dropLast().joined(separator: " · ") },
            [
                "Chat · iPhone 17 (iOS 27.1) · run 1", "Other · iPhone 17 (iOS 27.1) · run 1", "Chat · run 1",
                "Chat · iPhone 17 (iOS 27.1) · run 2",
            ])
        XCTAssertEqual(lines.filter { $0.hasSuffix(" context") }.map { $0.suffix(12) }, ["+100 context"])
    }

    func test_watch_repeatsTheHeadingWhenAppsTakeTurns() async {
        let other = Event.Origin(udid: "SIM-A", pid: 7, bundleID: "com.example.Other", process: "Other")
        let events = [
            completed("r1", exact(1, 1)), completed("r1", exact(1, 1), from: other), completed("r2", exact(1, 1), at: 10_000),
        ]

        let result = await run(["watch"], hearing: events)

        let headings = result.output.components(separatedBy: "\n").filter { $0.contains("run") }
        XCTAssertEqual(headings.map { $0.prefix(5) }, ["Chat ", "Other", "Chat "])
        XCTAssertEqual(headings.first, headings.last)
    }

    func test_watch_namesTheSessionsOfARunThatHasSeveral() async {
        let events = [
            completed("r1", exact(100, 0), session: "s1"), completed("r2", exact(200, 0), session: "s2"),
            completed("r3", exact(300, 0), session: "s1", at: 10_000),
            completed("r1", exact(100, 0), session: "t1", from: relaunched, at: 60_000),
            completed("r2", exact(260, 0), session: "t2", from: relaunched, at: 61_000),
        ]

        let result = await run(["watch"], hearing: events)

        let lines = result.output.components(separatedBy: "\n").filter { !$0.contains("run") }
        XCTAssertEqual(
            lines.map { $0.contains("Session") ? $0 : String($0.prefix(15)) + ($0.hasSuffix(" context") ? $0.suffix(12) : "") },
            [
                "  1     100 in ", "  Session 2", "  1     200 in ", "  Session 1", "  2     300 in ", "", "  1     100 in ", "  Session 2",
                "  1     260 in  +60 context",
            ])
    }

    func test_watch_marksTheRequestsOverTheLimit() async {
        let result = await run(["watch", "--max-context", "30%"], hearing: twoRequests)

        let lines = result.output.components(separatedBy: "\n")
        XCTAssertEqual(lines.map { $0.hasSuffix("over 30%") }, [false, false, true], result.output)
        XCTAssertEqual(result.exitCode, .passed)
    }

    func test_watch_saysWhenARequestFailedOrWasNotMeasured() async {
        let result = await run(
            ["watch"], hearing: [completed("r1", nil, durationMs: 1_800, failed: true), completed("r2", nil, durationMs: 900, at: 10_000)])

        XCTAssertEqual(
            result.output.components(separatedBy: "\n").dropFirst(),
            [
                "  1   failed                                         1.8 s",
                "  2   not measured                                  900 ms",
            ])
    }

    func test_watch_asJSONPrintsTheEventsWithoutTheirText() async throws {
        let event = completed("r1", exact(79, 35), text: .init(prompt: "Plan a trip"))

        let result = await run(["watch", "--json"], hearing: [event])

        XCTAssertEqual(try EventMapper.map(Data(result.output.utf8)), completed("r1", exact(79, 35)))
    }

    func test_compare_showsWhatChangedBetweenTwoSavedRuns() async throws {
        let files = [
            "before.json": try await saved([exact(1000, 100), exact(1200, 300)]), "after.json": try await saved([exact(800, 100), exact(1000, 300)]),
        ]

        let result = await run(["compare", "before.json", "after.json"], hearing: [], files: files)

        XCTAssertEqual(
            result.output,
            """
            Context used
              Before · 1,500 · 37% · About 6 turns left
              After · 1,300 · 32% · About 6 turns left
              Difference: -200, -13%
              -200 input tokens per request from request 1 on

            Input tokens per request
              #   Before   After      Δ
              1    1,000     800   -200
              2    1,200   1,000   -200
            """)
        XCTAssertEqual(result.exitCode, .passed)
    }

    func test_compare_asJSON() async throws {
        let files = ["before.json": try await saved([exact(1000, 100)]), "after.json": try await saved([exact(800, 100), exact(1000, 300)])]

        let result = await run(["compare", "before.json", "after.json", "--json"], hearing: [], files: files)

        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(result.output.utf8)) as? NSDictionary)
        let session = try XCTUnwrap((json["sessions"] as? [NSDictionary])?.first)
        XCTAssertEqual(json["format"] as? String, "brim-comparison")
        XCTAssertEqual(session["comparedRequests"] as? Int, 1)
        XCTAssertEqual(session["difference"] as? Int, -200)
        XCTAssertEqual(
            session["inputPerRequest"] as? [NSDictionary],
            [["number": 1, "before": 1000, "after": 800, "difference": -200], ["number": 2, "after": 1000]])
    }

    func test_compare_saysWhenOneRunHasMoreSessions() async throws {
        let two = [completed("r1", exact(79, 35), session: "s1"), completed("r2", exact(90, 10), session: "s2")]
        let more = await run(["run", "com.example.Chat", "--requests", "2", "--json"], hearing: two).output
        let files = ["before.json": try await saved([exact(79, 35)]), "after.json": Data(more.utf8)]

        let result = await run(["compare", "before.json", "after.json"], hearing: [], files: files)

        XCTAssertTrue(result.output.hasSuffix("The runs have 1 and 2 sessions; only those in both were compared."), result.output)
    }

    func test_compare_takesAnExportedSummary() async throws {
        let session = makeMeasuredSession(tokens: 114, exactness: .exact, requests: makeCompletedRequests([exact(79, 35)]))
        let summary = try SessionSummary.encoded(session, foldedKeys: [], title: "Chat", device: nil, budget: .default, exportedAt: .now)

        let result = await run(["compare", "a.json", "a.json"], hearing: [], files: ["a.json": summary])

        XCTAssertTrue(result.output.contains("Difference: 0"), result.output)
        XCTAssertEqual(result.exitCode, .passed)
    }

    func test_compare_saysWhatIsWrongWithAFile() async throws {
        let files = [
            "run.json": try await saved([exact(79, 35)]), "text.json": Data("hello".utf8), "other.json": Data(#"{"format":"x","version":1}"#.utf8),
            "broken.json": Data(#"{"format":"brim-run","version":1}"#.utf8), "newer.json": Data(#"{"format":"brim-run","version":2}"#.utf8),
        ]
        let expected = [
            "missing.json": "brim: Can't read missing.json.",
            "text.json": "brim: text.json isn't a saved run. Make one with brim run --json.",
            "other.json": "brim: other.json isn't a saved run. Make one with brim run --json.",
            "broken.json": "brim: broken.json isn't a saved run. Make one with brim run --json.",
            "newer.json": "brim: newer.json was saved by a newer version of Brim.",
        ]
        for (path, message) in expected {
            let result = await run(["compare", "run.json", path], hearing: [], files: files)

            XCTAssertEqual(result.errors, message)
            XCTAssertEqual(result.exitCode, .couldNotFinish)
        }
    }

    func test_helpAndVersion_printAndPass() async {
        let help = await run([], hearing: [])
        for command in ["brim run", "brim watch", "brim compare", "brim <command> --help"] {
            XCTAssertTrue(help.output.contains(command), "Expected \(command) in the help")
        }
        XCTAssertEqual(help.exitCode, .passed)
        XCTAssertEqual(help.steps, [])

        let version = await run(["--version"], hearing: [])
        XCTAssertEqual(version.output, "1.2.3")
    }

    func test_helpForACommand_listsEveryOptionItTakes() async {
        for (command, options) in [
            ("run", ["--requests", "--max-context", "--device", "--mac", "--timeout", "--json", "--include-text", "-- ", "Exit codes"]),
            ("watch", ["--app", "--max-context", "--json", "Ctrl-C"]), ("compare", ["--json", "before.json", "after.json"]),
        ] {
            let help = await run([command, "--help"], hearing: [])

            XCTAssertTrue(help.output.hasPrefix("brim \(command) "), help.output)
            for option in options {
                XCTAssertTrue(help.output.contains(option), "Expected \(option) in the help for \(command)")
            }
            XCTAssertEqual(help.output.components(separatedBy: "\n").filter { $0.count > 80 }, [], "Wider than a terminal")
            XCTAssertEqual(help.exitCode, .passed)
        }
    }

    func test_wrongArguments_sayWhatIsWrongAndRunNothing() async {
        for (arguments, message) in [
            (["sessions"], "There's no command sessions."), (["run"], "Give the app's bundle identifier, or the path of a built app."),
            (["run", "a", "--max-tokens", "3"], "There's no option --max-tokens here."), (["run", "a", "--requests"], "--requests needs a value."),
            (["run", "a", "--requests", "0"], "--requests takes a whole number above 0, not 0."),
            (["run", "a", "--max-context", "x"], "--max-context takes a number of tokens or a percentage up to 100%, not x."),
            (["run", "a", "b"], "Didn't expect b. An app's own arguments go after --."),
            (["watch", "--json", "--max-context", "9"], "--max-context doesn't work with --json here."),
            (["compare", "a"], "Give two saved runs: before, then after."),
        ] {
            let result = await run(arguments, hearing: [])

            let help = arguments == ["sessions"] ? "brim --help" : "brim \(arguments[0]) --help"
            XCTAssertEqual(result.errors, "brim: \(message) Try \(help).")
            XCTAssertEqual(result.steps, [])
            XCTAssertEqual(result.exitCode, .couldNotFinish)
        }
    }

    // MARK: - Helpers

    private let chat = Event.Origin(udid: "SIM-A", pid: 4242, bundleID: "com.example.Chat", process: "Chat")
    private let relaunched = Event.Origin(udid: "SIM-A", pid: 4343, bundleID: "com.example.Chat", process: "Chat")
    private let iPhone = makeDevice(udid: "SIM-A", name: "iPhone 17", state: "Booted")
    private let notes = Event.Origin(pid: 4242, bundleID: "com.example.Notes", process: "Notes")
    private var notesInfo: [String: Data] { ["build/Notes.app/Contents/Info.plist": info("com.example.Notes", platform: "MacOSX")] }

    private func twoRequests(from origin: Event.Origin) -> [Event] {
        [
            completed("r1", exact(79, 35), from: origin, durationMs: 2_900),
            completed("r2", exact(1200, 300), from: origin, durationMs: 4_600, at: 10_000),
        ]
    }

    private func info(_ bundleID: String, platform: String) -> Data {
        try! PropertyListSerialization.data(
            fromPropertyList: ["CFBundleIdentifier": bundleID, "CFBundleSupportedPlatforms": [platform]], format: .xml, options: 0)
    }

    private func entitlements(sandboxed: Bool) -> Data {
        var values = ["com.apple.security.get-task-allow": true]
        values["com.apple.security.app-sandbox"] = sandboxed ? true : nil
        return try! PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
    }

    private var twoRequests: [Event] {
        [completed("r1", exact(79, 35), durationMs: 2_900), completed("r2", exact(1200, 300), durationMs: 4_600, at: 10_000)]
    }

    private func completed(
        _ request: RequestID, _ usage: Event.TokenUsage?, session: SessionID = "s1", from origin: Event.Origin? = nil,
        durationMs: Double? = nil, at milliseconds: Double = 0, text: Event.RequestText? = nil, failed: Bool = false
    ) -> Event {
        makeEvent(
            makeRequestCompleted(
                session, request, usage: usage, timing: durationMs.map { .init(durationMs: $0) }, contextSize: 4096, text: text, failed: failed),
            origin: origin ?? chat, timestamp: 1_760_178_000_000 + milliseconds)
    }

    private func overflow() -> Event {
        makeEvent(.contextExceeded(.init(session: "s1")), origin: chat, timestamp: 1_760_178_011_000)
    }

    private func times(_ seconds: ClosedRange<Int>) -> [CommandInput] {
        seconds.map { .time(.seconds($0)) }
    }

    /// What `brim run --json` prints for requests of one session.
    private func saved(_ usages: [Event.TokenUsage]) async throws -> Data {
        let events = usages.enumerated().map { completed(RequestID(rawValue: "r\($0 + 1)"), $1) }
        return Data(await run(["run", "com.example.Chat", "--requests", "\(usages.count)", "--json"], hearing: events).output.utf8)
    }

    private struct Result {
        let exitCode: CommandLineTool.ExitCode
        let output: String
        let errors: String
        let steps: [String]
        let launches: [CommandLineTool.Launch]
        let macLaunches: [CommandLineTool.MacLaunch]

        var lastLine: String? { output.components(separatedBy: "\n").last }
        var lastError: String? { errors.components(separatedBy: "\n").last }
    }

    private struct Record {
        var output: [String] = []
        var errors: [String] = []
        var steps: [String] = []
        var launches: [CommandLineTool.Launch] = []
        var macLaunches: [CommandLineTool.MacLaunch] = []
    }

    private final class Recorder: Sendable {
        let record = Mutex(Record())
    }

    /// Hears the events, then enough time passing for a run that has its requests to end.
    private func run(
        _ arguments: [String], hearing events: [Event], folders: Set<String> = [], simulators: [SimulatorDevice]? = nil,
        launchError: (any Error)? = nil, files: [String: Data] = [:], macApps: [String: String] = [:], entitlements: Data? = nil,
        macSocketError: (any Error)? = nil
    ) async -> Result {
        await run(
            arguments, inputs: events.map(CommandInput.event) + times(1...4), folders: folders, simulators: simulators, launchError: launchError,
            files: files, macApps: macApps, entitlements: entitlements, macSocketError: macSocketError)
    }

    private func run(
        _ arguments: [String], inputs: [CommandInput], appIsRunning: Bool = true, folders: Set<String> = [], simulators: [SimulatorDevice]? = nil,
        launchError: (any Error)? = nil, files: [String: Data] = [:], macApps: [String: String] = [:], entitlements: Data? = nil,
        macSocketError: (any Error)? = nil
    ) async -> Result {
        let recorder = Recorder()
        let simulators = simulators ?? [iPhone]
        let entitlements = entitlements ?? self.entitlements(sandboxed: false)
        let sut = CommandLineTool(
            dependencies: .init(
                simulators: { simulators },
                folderExists: { folders.contains($0) },
                install: { app, udid in
                    recorder.record.withLock { $0.steps.append("install \(app) on \(udid)") }
                    return "com.example.Installed"
                },
                listen: { listening in
                    let name =
                        switch listening {
                        case .logAndProbe(socketPath: nil): "logAndProbe"
                        case .logAndProbe(socketPath: let socket?): "logAndProbe at \(socket)"
                        case .log: "log"
                        }
                    recorder.record.withLock { $0.steps.append("listen \(name)") }
                    return AsyncStream { continuation in
                        for input in inputs { continuation.yield(input) }
                        continuation.finish()
                    }
                },
                launch: { launch in
                    recorder.record.withLock {
                        $0.steps.append("launch")
                        $0.launches.append(launch)
                    }
                    if let launchError { throw launchError }
                    return 4242
                },
                findMacApp: { bundleID in
                    recorder.record.withLock { $0.steps.append("find \(bundleID)") }
                    return macApps[bundleID]
                },
                entitlements: { path in
                    recorder.record.withLock { $0.steps.append("entitlements \(path)") }
                    return entitlements
                },
                macSocketPath: { app in
                    if let macSocketError { throw macSocketError }
                    return app.isSandboxed ? "/Users/me/Library/Containers/\(app.bundleID)/Data/tmp/brim-1.sock" : "/tmp/brim/probe.sock"
                },
                launchMac: { launch in
                    recorder.record.withLock {
                        $0.steps.append("launch on the Mac")
                        $0.macLaunches.append(launch)
                    }
                    if let launchError { throw launchError }
                    return 4242
                },
                isRunning: { _ in appIsRunning },
                readFile: { path in
                    guard let data = files[path] else { throw AnyError() }
                    return data
                },
                print: { line in recorder.record.withLock { $0.output.append(line) } },
                printError: { line in recorder.record.withLock { $0.errors.append(line) } },
                now: { Date(timeIntervalSince1970: 1_800_000_000) }),
            version: "1.2.3", locale: Locale(identifier: "en_US"), timeZone: .gmt)

        let exitCode = await sut.run(arguments: arguments)

        let record = recorder.record.withLock { $0 }
        return Result(
            exitCode: exitCode, output: record.output.joined(separator: "\n"), errors: record.errors.joined(separator: "\n"), steps: record.steps,
            launches: record.launches, macLaunches: record.macLaunches)
    }

    private func assertFails(
        _ message: String, _ options: [String], _ simulators: [SimulatorDevice], file: StaticString = #filePath, line: UInt = #line
    ) async {
        let result = await run(["run", "com.example.Chat"] + options, hearing: [], simulators: simulators)

        XCTAssertEqual(result.errors, message, file: file, line: line)
        XCTAssertEqual(result.steps, [], file: file, line: line)
        XCTAssertEqual(result.exitCode, .couldNotFinish, file: file, line: line)
    }
}
