import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

/// What VoiceOver reaches on each surface, read through the accessibility API.
@MainActor
final class AccessibilityTreeTests: XCTestCase {
    func test_headerAndPausedBanner_hideTheirIcons() async {
        let header = PopoverHeaderBar()
        header.display(
            PopoverHeaderPresenter.map(
                host: HostModel(majorVersion: 27, minorVersion: 1, availability: .available), sourceHealth: [.log: .running], isPaused: true,
                locale: locale,
                home: URL(fileURLWithPath: "/Users/someone", isDirectory: true)))
        let banner = PausedBannerBar()
        banner.display(PausedBannerViewModel(text: "Paused since 4:32", resumeTitle: "Resume"))

        let headerImages = await images(in: header)
        let bannerImages = await images(in: banner)
        XCTAssertEqual(headerImages, [])
        XCTAssertEqual(bannerImages, [])
    }

    func test_sessionLists_hideTheDeviceIconsTheSimulatorNotesTrianglesAndAFailedRelaunchsIcon() async {
        let overview = await images(in: content(.live(.overview(PopoverSamples.overview()), endedToday: nil)))
        let ended = await images(
            in: content(.ended(back: "Active sessions", groups: PopoverSamples.ended(relaunches: PopoverSamples.relaunchFailed), emptyText: nil)))
        XCTAssertEqual(overview, [])
        XCTAssertEqual(ended, [])
    }

    func test_sessionScreen_hidesTheRespondingDotsAndThePartsFootnoteDot() async {
        let images = await images(in: content(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner))))
        XCTAssertEqual(images, [])
    }

    func test_emptyStates_onlyImageIsTheVersionMismatchsCrossWhichIsNamed() async {
        let mismatch = content(.live(.empty(cards(simulators: [device("iPhone 17 Pro", runtime: "iOS-26-5")])), endedToday: nil))
        let unavailable = content(.live(.empty(cards(host: .unavailable(.appleIntelligenceNotEnabled))), endedToday: nil))

        let mismatchImages = await images(in: mismatch)
        let unavailableImages = await images(in: unavailable)
        XCTAssertEqual(mismatchImages, ["doesn't match"])
        XCTAssertEqual(unavailableImages, [])
    }

    func test_inspector_hidesTheProjectionIconTheCaptureOffIconAndThePlaceholdersIcon() async {
        let session = PopoverSamples.aggregator([.tripPlanner]).sessionsByRecentActivity[0]
        let content = InspectorContentStack()
        content.display(InspectorContentPresenter.map(session: session, view: .tokens, captureText: false, budget: .default, locale: locale))
        let placeholder = InspectorPlaceholderView()
        placeholder.display(InspectorPlaceholderViewModel(windowTitle: "Inspector", title: "No session", text: "Pick a session."))

        let contentImages = await images(in: content)
        let placeholderImages = await images(in: placeholder)
        XCTAssertEqual(contentImages, [])
        XCTAssertEqual(placeholderImages, [])
    }

    func test_settingsTabs_hideTheirCaptionIconsAndNameEachControl() async {
        let budget = BudgetSettingsView()
        budget.display(makeSettingsViewModel(notificationAuthorization: .denied).budget)
        let sources = SourcesSettingsView()
        sources.display(makeSettingsViewModel(predicateProblem: .noSimulatorBooted).sources)
        let data = DataSettingsView()
        data.display(makeSettingsViewModel().data)

        for tab: NSView in [budget, sources, data] {
            let images = await images(in: tab)
            let unnamed = await unnamedControls(in: tab)
            XCTAssertEqual(images, [], "in \(type(of: tab))")
            XCTAssertEqual(unnamed, [], "in \(type(of: tab))")
        }
    }

    func test_capturedTextRow_readsAsItsDisclosureNotItsNumberAndPreviewAgain() async {
        let view = CapturedTextView()
        view.display(
            .on(
                .init(
                    session: Session.Key(pid: 7, session: "7-1"), title: "Captured text", emptyText: nil,
                    rows: [
                        .init(
                            number: "#2", preview: "Plan a trip", accessibilityLabel: "Request 2: Plan a trip",
                            passages: [.init(title: "Prompt", text: "Plan a trip")], truncation: nil)
                    ])))

        let names = await spokenElements(in: view).map(\.name)
        XCTAssertEqual(names, ["Captured text", "Request 2: Plan a trip"])
    }

    func test_rollingNumber_readsOnlyItsNewValueAsTheOldOneLeaves() async {
        let container = FlippedView(frame: NSRect(x: 0, y: 0, width: 200, height: 40))
        let old = RollingNumberLabel("400", style: .body, value: 400, key: "n")
        let new = RollingNumberLabel("650", style: .body, value: 650, key: "n")
        new.frame = NSRect(x: 10, y: 6, width: 40, height: 18)
        container.addSubview(new)

        new.ease(EasedValue(from: 400, to: 650), from: old, with: MotionPlayer(reduceMotion: { false }))

        XCTAssertEqual(container.subviews.count, 2)
        let names = await spokenElements(in: container).map(\.name)
        XCTAssertEqual(names, ["650"])
    }

    func test_elementsReadAsOne_holdNothingVoiceOverCanStepIntoButTheInspectorsChartsHoldTheirBars() async {
        let header = PopoverHeaderBar()
        header.display(
            PopoverHeaderPresenter.map(
                host: HostModel(majorVersion: 27, minorVersion: 1, availability: .available),
                sourceHealth: [.log: .running, .probe: .reconnecting(attempt: 2)],
                isPaused: false, locale: locale, home: URL(fileURLWithPath: "/Users/someone", isDirectory: true)))
        let menu = PopoverMenuRows()
        menu.display(PopoverMenuPresenter.map(latency: LatencyStatistics(), canOpenInspector: true, canCompare: true, locale: locale))
        let endedToday = EndedTodayRowViewModel(
            title: "Ended today", count: "3 sessions", accessibilityLabel: "Ended today, 3 sessions", accessibilityHint: "Lists them")
        let session = PopoverSamples.aggregator([.tripPlanner]).sessionsByRecentActivity[0]
        let inspector = InspectorContentStack()
        inspector.display(InspectorContentPresenter.map(session: session, view: .tokens, captureText: false, budget: .default, locale: locale))
        let compare = CompareContentView()
        compare.display(PopoverSamples.compareContent())
        let surfaces: [(name: String, view: NSView, holders: [String])] = [
            ("header", header, []),
            ("menu", menu, []),
            ("overview", content(.live(.overview(PopoverSamples.overview()), endedToday: endedToday)), []),
            ("session", content(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner))), []),
            ("empty state", content(.live(.empty(cards(simulators: [device("iPhone 17 Pro", runtime: "iOS-26-5")])), endedToday: nil)), []),
            ("inspector", inspector, ["Context after each request; warning from 60%, critical from 85%"]),
            ("compare", compare, []),
        ]

        for surface in surfaces {
            let holders = await holders(in: surface.view)
            XCTAssertEqual(holders, surface.holders, "in the \(surface.name)")
        }
    }

    func test_toolTips_reachVoiceOverAsHelpForWhyARelaunchCantRunASimulatorsUDIDTheTurnsFormulaRenamingAndExactness() async {
        let ended = await spokenElements(in: content(.ended(back: "Active sessions", groups: PopoverSamples.ended(), emptyText: nil))).flatMap(\.all)
        let session = await spokenElements(in: content(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner)))).flatMap(\.all)

        XCTAssertEqual(
            ended.filter { $0.name == "Relaunch with Probe" }.map(\.help),
            ["The simulator isn't running.", "Only simulator apps can be relaunched with the probe."])
        XCTAssertEqual(ended.first { $0.name.hasPrefix("IPHONE") }?.help, PopoverSamples.phone.udid)
        XCTAssertEqual(
            session.first { $0.name.hasPrefix("Estimate:") }?.help,
            "Tokens left divided by the average growth per request after the first. Heuristic estimate.")
        XCTAssertEqual(
            session.first { $0.name.hasPrefix("Session 1 ·") && $0.role == NSAccessibility.Role.staticText.rawValue }?.help,
            "Double-click to rename")
        XCTAssertEqual(session.first { $0.name == "Exactness: exact" }?.help, "Reported by the Foundation Models framework.")
    }

    func test_overflowCardsNeed_readByItsLabelDoesntReadItsOwnTextAgain() async {
        let session = await spokenElements(in: content(.session(back: "All sessions", session: PopoverSamples.focus(.overflowed)))).flatMap(\.all)
        let twice = session.filter { !$0.value.isEmpty && $0.value != $0.name }.map(\.name)

        let need = session.first { $0.name.hasPrefix("It needed 4,308 tokens") }
        XCTAssertEqual(need?.help, "Exact: reported by the Foundation Models framework.")
        XCTAssertEqual(need?.children.isEmpty, true)
        XCTAssertEqual(twice, [])
    }

    func test_everyToolTip_reachesVoiceOverAsHelpIncludingThoseInsideWhatReadsAsOneElement() async {
        let compare = CompareContentView()
        compare.display(PopoverSamples.compareContent())
        let inspector = InspectorContentStack()
        inspector.display(
            InspectorContentPresenter.map(
                session: PopoverSamples.aggregator([.tripPlanner]).sessionsByRecentActivity[0], view: .tokens, captureText: false, budget: .default,
                locale: locale))
        let surfaces = [
            content(.live(.overview(PopoverSamples.overview()), endedToday: nil)),
            content(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner))),
            compare, inspector,
        ]

        for surface in surfaces {
            XCTAssertEqual(toolTipsLostInside(surface), [], "in \(type(of: surface))")
            let unspoken = await unspokenToolTips(in: surface)
            XCTAssertEqual(unspoken, [], "in \(type(of: surface))")
        }
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")

    private func content(_ viewModel: PopoverContentViewModel) -> NSView {
        let content = PopoverContentStack()
        content.display(viewModel)
        return content
    }

    /// The tooltips shown in `view` that no element VoiceOver reaches has in its help.
    private func unspokenToolTips(in view: NSView) async -> [String] {
        func toolTips(_ view: NSView) -> [String] { (view.toolTip.map { [$0] } ?? []) + view.subviews.flatMap(toolTips) }
        let shown = Set(toolTips(view))
        let helps = await spokenElements(in: view).flatMap(\.all).map(\.help)
        return shown.filter { toolTip in !helps.contains { $0.contains(toolTip) } }.sorted()
    }

    /// The tooltips inside what reads as one element that the element's help leaves out.
    private func toolTipsLostInside(_ view: NSView, readAsOne: NSView? = nil) -> [String] {
        let readAsOne = readAsOne ?? (view.isAccessibilityElement() && view.accessibilityChildren()?.isEmpty == true ? view : nil)
        let lost =
            readAsOne.flatMap { one in view.toolTip.flatMap { one !== view && !(one.accessibilityHelp() ?? "").contains($0) ? [$0] : nil } } ?? []
        return lost + view.subviews.flatMap { toolTipsLostInside($0, readAsOne: readAsOne) }
    }

    /// The roles of the controls VoiceOver reaches without a name to read, leaving out a stepper's arrows, which it
    /// reads by their kind.
    private func unnamedControls(in view: NSView) async -> [String] {
        let controls: Set<NSAccessibility.Role> = [
            .button, .checkBox, .radioButton, .slider, .popUpButton, .textField, .textArea, .comboBox, .incrementor,
        ]
        func reached(_ element: SpokenElement) -> [SpokenElement] {
            [element] + (element.role == NSAccessibility.Role.incrementor.rawValue ? [] : element.children.flatMap(reached))
        }
        return await spokenElements(in: view).flatMap(reached)
            .filter { controls.contains(NSAccessibility.Role(rawValue: $0.role)) && $0.name.isEmpty }.map(\.role)
    }

    /// The elements VoiceOver can step into.
    private func holders(in view: NSView) async -> [String] {
        await spokenElements(in: view).flatMap(\.all).filter { !$0.children.isEmpty }.map(\.name)
    }

    /// The images VoiceOver reaches, leaving out what an element read as one holds.
    private func images(in view: NSView) async -> [String] {
        func outside(_ element: SpokenElement) -> [SpokenElement] {
            [element] + (element.role == NSAccessibility.Role.group.rawValue ? element.children.flatMap(outside) : [])
        }
        return await spokenElements(in: view).flatMap(outside).filter { $0.role == NSAccessibility.Role.image.rawValue }.map(\.name)
    }
}
