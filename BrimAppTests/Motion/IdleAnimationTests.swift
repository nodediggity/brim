import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class IdleAnimationTests: XCTestCase {
    func test_focusView_countsARespondingSessionsStatusPillsDots() {
        let view = FocusView(PopoverSamples.focus(.tripPlanner))

        XCTAssertEqual(descendants(of: view).compactMap { ($0 as? IdleSymbolView)?.effect }, [.iterativeVariableColor])
    }

    func test_symbol_runsItsEffectWhileItsWindowIsOnScreenAndStopsOnceTheWindowIsOrderedOut() throws {
        try skipUnlessReduceMotionIsOff()
        let symbol = IdleSymbolView(image: NSImage(), effect: .pulse)
        let window = shown(symbol)
        defer { window.close() }
        XCTAssertTrue(symbol.isAnimating)

        window.hide()

        XCTAssertFalse(symbol.isAnimating)
    }

    func test_sessionList_pulsesARespondingSessionsRowsDot() {
        let view = SessionListView(tiles: [], groups: PopoverSamples.overview().groups)

        XCTAssertEqual(descendants(of: view).compactMap { ($0 as? IdleSymbolView)?.effect }, [.pulse])
    }

    func test_listeningMark_pingsWhileOnScreenARingGrowingTo1point5TimesAndFadingOver1point6sAfter1point2sAgainAndAgain() throws {
        try skipUnlessReduceMotionIsOff()
        let listening = try XCTUnwrap(cards(simulators: [device("iPhone 17 Pro")]).first { if case .listening = $0 { true } else { false } })
        let view = EmptyStateCardViews.make(listening, actions: EmptyStateActions())
        let window = shown(view)
        defer { window.close() }

        let ping = try XCTUnwrap(animation("brim.motion.ping", in: view) as? CAAnimationGroup)
        XCTAssertEqual(ping.duration, 2.8)
        XCTAssertEqual(ping.repeatCount, .infinity)
        let parts = try XCTUnwrap(ping.animations as? [CABasicAnimation])
        XCTAssertEqual(Set(parts.map(\.keyPath)), ["transform.scale", "opacity"])
        XCTAssertTrue(parts.allSatisfy { $0.beginTime == 1.2 && $0.duration == 1.6 && $0.timingFunction == CAMediaTimingFunction(name: .easeOut) })
        XCTAssertEqual(parts.first { $0.keyPath == "transform.scale" }?.toValue as? Double, 1.5)
        XCTAssertEqual(parts.first { $0.keyPath == "opacity" }?.toValue as? Double, 0)

        window.hide()
        XCTAssertNil(animation("brim.motion.ping", in: view))
    }

    func test_listeningMark_takesANewSizeOrColourAtOnceSoThePingNeverGrowsFromElsewhere() throws {
        let mark = ListeningMark(frame: NSRect(x: 0, y: 0, width: 40, height: 40))
        mark.appearance = NSAppearance(named: .aqua)
        let window = shown(mark)
        defer { window.close() }
        mark.layoutSubtreeIfNeeded()
        let ping = try XCTUnwrap(mark.layer?.sublayers?.lazy.compactMap { $0 as? CAShapeLayer }.first)
        let actions = ActionSpy()
        ping.delegate = actions

        mark.frame.size = NSSize(width: 60, height: 60)
        mark.layoutSubtreeIfNeeded()
        mark.appearance = NSAppearance(named: .darkAqua)
        mark.viewDidChangeEffectiveAppearance()

        XCTAssertEqual(ping.frame.size, NSSize(width: 60, height: 60))
        XCTAssertEqual(actions.keys, [])
    }

    func test_reconnectingSource_turnsItsRingAboutItsCentreATurnASecondAgainAndAgain() throws {
        try skipUnlessReduceMotionIsOff()
        let header = PopoverHeaderBar()
        header.display(
            PopoverHeaderPresenter.map(
                host: HostModel(majorVersion: 27, minorVersion: 1, availability: .available), sourceHealth: [.log: .reconnecting(attempt: 2)],
                isPaused: false, locale: Locale(identifier: "en_US"), home: URL(fileURLWithPath: "/Users/someone", isDirectory: true)))
        let window = shown(header)
        defer { window.close() }

        let turn = try XCTUnwrap(animation("brim.motion.rotation", in: header) as? CAKeyframeAnimation)
        XCTAssertEqual(turn.repeatCount, .infinity)
        XCTAssertEqual(turn.calculationMode, .linear)
        XCTAssertEqual(turn.duration, 1)
        let quarter = try XCTUnwrap((turn.values?[1] as? NSValue)?.caTransform3DValue)
        let centre = CGPoint(x: 5, y: 5).applying(CATransform3DGetAffineTransform(quarter))
        XCTAssertEqual(centre.x, 5, accuracy: 1e-9)
        XCTAssertEqual(centre.y, 5, accuracy: 1e-9)
        XCTAssertEqual(turn.values?.count, 5)
    }

    // MARK: - Helpers

    /// The idle animations read Reduce Motion from the system, and don't run while it's on, as on GitHub's machines.
    private func skipUnlessReduceMotionIsOff() throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Needs Reduce Motion off, to run idle animations")
    }

    /// In a window taken to be on screen, as the idle animations run only then.
    private func shown(_ view: NSView) -> ShownTestWindow {
        let window = ShownTestWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 200))
        window.contentView?.addSubview(view)
        return window
    }

    /// A layer's delegate standing for its implicit animations, recording each change that would run one. A window
    /// that's never shown never draws, so its layers never animate a change of their own.
    private final class ActionSpy: NSObject, CALayerDelegate, CAAction {
        private(set) var keys: [String] = []

        func action(for layer: CALayer, forKey event: String) -> (any CAAction)? {
            self
        }

        func run(forKey event: String, object anObject: Any, arguments dict: [AnyHashable: Any]?) {
            keys.append(event)
        }
    }

    private func animation(_ key: String, in view: NSView) -> CAAnimation? {
        func layers(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(layers) }
        return ([view] + descendants(of: view)).compactMap(\.layer).flatMap(layers).lazy.compactMap { $0.animation(forKey: key) }.first
    }
}
