import BrimCore
import Cocoa
import Testing

@testable import BrimApp

/// What VoiceOver reaches on each surface, read through the accessibility API.
@MainActor
struct AccessibilityTreeTests {
    @Test("The header's icon and the paused banner's icon are hidden") func headerAndBanner() async {
        let header = PopoverHeaderBar()
        header.display(
            PopoverHeaderPresenter.map(
                host: HostModel(majorVersion: 27, minorVersion: 1, availability: .available), sourceHealth: [.log: .running], isPaused: true,
                locale: locale,
                home: URL(fileURLWithPath: "/Users/someone", isDirectory: true)))
        let banner = PausedBannerBar()
        banner.display(PausedBannerViewModel(text: "Paused since 4:32", resumeTitle: "Resume"))

        #expect(await images(in: header) == [])
        #expect(await images(in: banner) == [])
    }

    @Test("The device icons, the simulator notes' triangles and a failed relaunch's icon are hidden") func sessionLists() async {
        #expect(await images(in: content(.live(.overview(PopoverSamples.overview()), endedToday: nil))) == [])
        #expect(
            await images(
                in: content(.ended(back: "Active sessions", groups: PopoverSamples.ended(relaunches: PopoverSamples.relaunchFailed), emptyText: nil)))
                == [])
    }

    @Test("The session screen's responding dots and the parts' footnote dot are hidden") func session() async {
        #expect(await images(in: content(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner)))) == [])
    }

    @Test("An empty state's only image is the version mismatch's cross, which is named") func emptyStates() async {
        let mismatch = content(.live(.empty(cards(simulators: [device("iPhone 17 Pro", runtime: "iOS-26-5")])), endedToday: nil))
        let unavailable = content(.live(.empty(cards(host: .unavailable(.appleIntelligenceNotEnabled))), endedToday: nil))

        #expect(await images(in: mismatch) == ["doesn't match"])
        #expect(await images(in: unavailable) == [])
    }

    @Test("The inspector's projection icon, the capture-off icon and the placeholder's icon are hidden") func inspector() async {
        let session = PopoverSamples.aggregator([.tripPlanner]).sessionsByRecentActivity[0]
        let content = InspectorContentStack()
        content.display(InspectorContentPresenter.map(session: session, view: .tokens, captureText: false, budget: .default, locale: locale))
        let placeholder = InspectorPlaceholderView()
        placeholder.display(InspectorPlaceholderViewModel(windowTitle: "Inspector", title: "No session", text: "Pick a session."))

        #expect(await images(in: content) == [])
        #expect(await images(in: placeholder) == [])
    }

    @Test("The Settings tabs' caption icons are hidden, and each control is named") func settings() async {
        let budget = BudgetSettingsView()
        budget.display(makeSettingsViewModel(notificationAuthorization: .denied).budget)
        let sources = SourcesSettingsView()
        sources.display(makeSettingsViewModel(predicateProblem: .noSimulatorBooted).sources)
        let data = DataSettingsView()
        data.display(makeSettingsViewModel().data)

        for tab: NSView in [budget, sources, data] {
            let images = await images(in: tab)
            let unnamed = await unnamedControls(in: tab)
            #expect(images == [])
            #expect(unnamed == [])
        }
    }

    @Test("A captured text row reads as its disclosure, its number and preview not again") func capturedText() async {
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

        #expect(await spokenElements(in: view).map(\.name) == ["Captured text", "Request 2: Plan a trip"])
    }

    @Test("A rolling number reads only its new value as the old one leaves") func rollingNumber() async {
        let container = FlippedView(frame: NSRect(x: 0, y: 0, width: 200, height: 40))
        let old = RollingNumberLabel("400", style: .body, value: 400, key: "n")
        let new = RollingNumberLabel("650", style: .body, value: 650, key: "n")
        new.frame = NSRect(x: 10, y: 6, width: 40, height: 18)
        container.addSubview(new)

        new.ease(EasedValue(from: 400, to: 650), from: old, with: MotionPlayer(reduceMotion: { false }))

        #expect(container.subviews.count == 2)
        #expect(await spokenElements(in: container).map(\.name) == ["650"])
    }

    @Test("What reads as one element holds nothing VoiceOver can step into; only the inspector's charts hold their bars") func oneElementIsOne() async
    {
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

        #expect(await holders(in: header) == [])
        #expect(await holders(in: menu) == [])
        #expect(await holders(in: content(.live(.overview(PopoverSamples.overview()), endedToday: endedToday))) == [])
        #expect(await holders(in: content(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner)))) == [])
        #expect(await holders(in: content(.live(.empty(cards(simulators: [device("iPhone 17 Pro", runtime: "iOS-26-5")])), endedToday: nil))) == [])
        #expect(await holders(in: inspector) == ["Context after each request; warning from 60%, critical from 85%"])
        #expect(await holders(in: compare) == [])
    }

    @Test("What a tooltip explains reaches VoiceOver as help: why a relaunch can't run, a simulator's UDID, the turns' formula, renaming, exactness")
    func toolTipsAsHelp() async {
        let ended = await spokenElements(in: content(.ended(back: "Active sessions", groups: PopoverSamples.ended(), emptyText: nil))).flatMap(\.all)
        let session = await spokenElements(in: content(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner)))).flatMap(\.all)

        #expect(
            ended.filter { $0.name == "Relaunch with Probe" }.map(\.help) == [
                "The simulator isn't running.", "Only simulator apps can be relaunched with the probe.",
            ])
        #expect(ended.first { $0.name.hasPrefix("IPHONE") }?.help == PopoverSamples.phone.udid)
        #expect(
            session.first { $0.name.hasPrefix("Estimate:") }?.help
                == "Tokens left divided by the average growth per request after the first. Heuristic estimate.")
        #expect(
            session.first { $0.name.hasPrefix("Session 1 ·") && $0.role == NSAccessibility.Role.staticText.rawValue }?.help
                == "Double-click to rename")
        #expect(session.first { $0.name == "Exactness: exact" }?.help == "Reported by the Foundation Models framework.")
    }

    @Test("A line VoiceOver reads by its label doesn't read its own text again: the overflow card's need")
    func textReadOnce() async {
        let session = await spokenElements(in: content(.session(back: "All sessions", session: PopoverSamples.focus(.overflowed)))).flatMap(\.all)
        let twice = session.filter { !$0.value.isEmpty && $0.value != $0.name }.map(\.name)

        let need = session.first { $0.name.hasPrefix("It needed 4,308 tokens") }
        #expect(need?.help == "Exact: reported by the Foundation Models framework.")
        #expect(need?.children.isEmpty == true)
        #expect(twice == [])
    }

    @Test("Every tooltip reaches VoiceOver as help, including those inside what reads as one element")
    func everyToolTipIsHelp() async {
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
            #expect(toolTipsLostInside(surface) == [])
            #expect(await unspokenToolTips(in: surface) == [])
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
