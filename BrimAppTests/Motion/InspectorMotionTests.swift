import BrimCore
import Cocoa
import Testing

@testable import BrimApp

/// What moves in the inspector's cards and bar as the session shown updates.
@MainActor
struct InspectorMotionTests {
    @Test("An update of the session shown fades in its new conversation and timing rows and rolls the context used")
    func update() throws {
        let sut = makeSUT()
        sut.display(content(requests: 3))
        let before = Set(keys(in: sut))

        sut.display(content(requests: 4))

        let fading = descendants(of: sut).compactMap { $0 as? any ShownElement }
            .filter { $0.layer?.animation(forKey: MotionPlayer.opacityKey) != nil }.compactMap(\.elementKey)
        // The total rolls, which fades it in too.
        #expect(Set(fading) == Set(keys(in: sut)).subtracting(before).union(["conversation-total"]))
        #expect(fading.contains("conversation Prompt 4"))
        #expect((0...4).allSatisfy { fading.contains("timing-row 4 \($0)") })
        let total = try #require(descendants(of: sut).first { ($0 as? any ShownElement)?.elementKey == "conversation-total" })
        #expect(total.superview?.subviews.contains { $0 is NSTextField && $0 !== total } == true)
    }

    @Test("Switching Tokens and Timing cross-fades the content with layout timing; updating or showing another session doesn't")
    func switchView() throws {
        let sut = makeSUT()
        sut.display(content(requests: 3))
        #expect(sut.layer?.animation(forKey: MotionPlayer.crossFadeKey) == nil)

        sut.display(content(requests: 3, view: .timing))

        let fade = try #require(sut.layer?.animation(forKey: MotionPlayer.crossFadeKey) as? CATransition)
        #expect(fade.duration == 0.3)
        sut.layer?.removeAllAnimations()
        sut.display(content(requests: 4, view: .timing))
        sut.display(
            InspectorContentPresenter.map(
                session: PopoverSamples.aggregator([.recipeRemix]).sessionsByRecentActivity[0], view: .tokens, captureText: false, budget: .default,
                locale: locale))
        #expect(sut.layer?.animation(forKey: MotionPlayer.crossFadeKey) == nil)
    }

    @Test("Another session's cards come in without fading or rolling") func anotherSession() {
        let sut = makeSUT()
        sut.display(content(requests: 2))

        sut.display(
            InspectorContentPresenter.map(
                session: PopoverSamples.aggregator([.recipeRemix]).sessionsByRecentActivity[0], view: .tokens, captureText: false, budget: .default,
                locale: locale))

        #expect(descendants(of: sut).allSatisfy { $0.layer?.animationKeys()?.isEmpty ?? true })
    }

    @Test("The bar's counts roll as the session shown updates, and not as another is shown") func bar() {
        let sut = InspectorBarView()
        sut.motion = MotionPlayer(reduceMotion: { false })
        sut.display(header(requests: 3), view: .tokens, canCompare: true, session: planner.key)

        sut.display(header(requests: 4), view: .tokens, canCompare: true, session: planner.key)
        #expect(rolled(in: sut))

        let other = PopoverSamples.aggregator([.recipeRemix]).sessionsByRecentActivity[0]
        let inputs = PopoverSamples.inputs(numbers: [:])
        sut.display(
            InspectorHeaderPresenter.map(
                session: other, number: 1, name: nil, simulators: inputs.simulators, host: inputs.host, budget: .default, locale: inputs.locale,
                calendar: inputs.calendar),
            view: .tokens, canCompare: true, session: other.key)
        #expect(!rolled(in: sut))
    }

    @Test("The window's counts roll as the session shown updates, while it's on screen") func window() {
        let sut = InspectorWindowController()
        sut.motion = MotionPlayer(reduceMotion: { false })
        func pane(_ requests: Int) -> InspectorWindowViewModel {
            .session(
                InspectorPaneViewModel(header: header(requests: requests), view: .tokens, content: content(requests: requests), canCompare: true))
        }
        // A hidden window shows its changes at rest. Ordered in directly, it doesn't save its frame under its name.
        sut.window?.orderFront(nil)
        defer { sut.window?.orderOut(nil) }
        sut.display(pane(3))

        sut.display(pane(4))

        #expect(rolled(in: sut.fill))
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_GB")
    private let planner = session(requests: 1)

    private func makeSUT() -> InspectorContentStack {
        let sut = InspectorContentStack()
        sut.motion = MotionPlayer(reduceMotion: { false })
        sut.frame = NSRect(x: 0, y: 0, width: 900, height: 700)
        return sut
    }

    private func content(requests: Int, view: InspectorView = .tokens) -> InspectorContentViewModel {
        InspectorContentPresenter.map(session: Self.session(requests: requests), view: view, captureText: false, budget: .default, locale: locale)
    }

    private func header(requests: Int) -> InspectorHeaderViewModel {
        let inputs = PopoverSamples.inputs(numbers: [:])
        return InspectorHeaderPresenter.map(
            session: Self.session(requests: requests), number: 1, name: nil, simulators: inputs.simulators, host: inputs.host, budget: .default,
            locale: inputs.locale, calendar: inputs.calendar)
    }

    private static func session(requests: Int) -> Session {
        let planner = PopoverSamples.Sample.tripPlanner
        let sample = PopoverSamples.Sample(
            device: planner.device, pid: planner.pid, process: planner.process, id: planner.id, startMinutesAgo: planner.startMinutesAgo,
            usage: Array(planner.usage.prefix(requests)))
        return PopoverSamples.aggregator([sample]).sessionsByRecentActivity[0]
    }

    private func keys(in view: NSView) -> [String] {
        descendants(of: view).compactMap { ($0 as? any ShownElement)?.elementKey }
    }

    /// Whether the fill's counts left a copy of their old text rolling away.
    private func rolled(in view: NSView) -> Bool {
        descendants(of: view).contains { view in
            (view as? any ShownElement)?.elementKey == "inspector-fill"
                && view.superview?.subviews.contains { $0 is NSTextField && !($0 is RollingNumberLabel) && $0 !== view } == true
        }
    }
}
