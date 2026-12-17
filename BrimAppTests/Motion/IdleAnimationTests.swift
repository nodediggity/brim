import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct IdleAnimationTests {
    @Test("A responding session's status pill counts its dots") func respondingPill() {
        let view = FocusView(PopoverSamples.focus(.tripPlanner))

        #expect(descendants(of: view).compactMap { ($0 as? IdleSymbolView)?.effect } == [.iterativeVariableColor])
    }

    @Test("A symbol's effect runs while its window is on screen, and stops once the window is ordered out", .displayAwake, .reduceMotionOff)
    func symbolOnScreen() async throws {
        let symbol = IdleSymbolView(image: NSImage(), effect: .pulse)
        let (_, window) = try await shown(symbol)
        defer { window.close() }
        #expect(symbol.isAnimating)

        window.orderOut(nil)

        #expect(await eventually { !symbol.isAnimating })
    }

    @Test("A responding session's row pulses its dot") func respondingRow() {
        let view = SessionListView(tiles: [], groups: PopoverSamples.overview().groups)

        #expect(descendants(of: view).compactMap { ($0 as? IdleSymbolView)?.effect } == [.pulse])
    }

    @Test(
        "The Listening mark pings while on screen, a ring growing to 1.5 times and fading over 1.6 s after 1.2 s, again and again", .displayAwake,
        .reduceMotionOff)
    func ping() async throws {
        let (view, window) = try await shown(
            EmptyStateCardViews.make(
                try #require(cards(simulators: [device("iPhone 17 Pro")]).first { if case .listening = $0 { true } else { false } }),
                actions: EmptyStateActions()))

        let ping = try #require(animation("brim.motion.ping", in: view) as? CAAnimationGroup)
        #expect(ping.duration == 2.8)
        #expect(ping.repeatCount == .infinity)
        let parts = try #require(ping.animations as? [CABasicAnimation])
        #expect(Set(parts.map(\.keyPath)) == ["transform.scale", "opacity"])
        #expect(parts.allSatisfy { $0.beginTime == 1.2 && $0.duration == 1.6 && $0.timingFunction == CAMediaTimingFunction(name: .easeOut) })
        #expect(parts.first { $0.keyPath == "transform.scale" }?.toValue as? Double == 1.5)
        #expect(parts.first { $0.keyPath == "opacity" }?.toValue as? Double == 0)

        window.orderOut(nil)
        #expect(await eventually { animation("brim.motion.ping", in: view) == nil })
        window.close()
    }

    @Test("The Listening mark's ring takes a new size or colour at once, so the ping never grows from elsewhere", .displayAwake, .reduceMotionOff)
    func pingResizesAtOnce() async throws {
        let mark = ListeningMark(frame: NSRect(x: 0, y: 0, width: 40, height: 40))
        mark.appearance = NSAppearance(named: .aqua)
        let (_, window) = try await shown(mark)
        defer { window.close() }
        mark.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        CATransaction.flush()
        try await Task.sleep(for: .milliseconds(50))

        mark.frame.size = NSSize(width: 60, height: 60)
        mark.layoutSubtreeIfNeeded()
        mark.appearance = NSAppearance(named: .darkAqua)
        mark.viewDidChangeEffectiveAppearance()

        let ping = mark.layer?.sublayers?.lazy.compactMap { $0 as? CAShapeLayer }.first
        let keys: [String] = ping?.animationKeys() ?? []
        #expect(ping?.frame.size == NSSize(width: 60, height: 60))
        #expect(keys.filter { $0 != "brim.motion.ping" } == [])
    }

    @Test("A reconnecting source's ring turns about its centre, a turn a second, again and again", .displayAwake, .reduceMotionOff)
    func reconnecting() async throws {
        let header = PopoverHeaderBar()
        header.display(
            PopoverHeaderPresenter.map(
                host: HostModel(majorVersion: 27, minorVersion: 1, availability: .available), sourceHealth: [.log: .reconnecting(attempt: 2)],
                isPaused: false, locale: Locale(identifier: "en_US"), home: URL(fileURLWithPath: "/Users/someone", isDirectory: true)))
        let (view, window) = try await shown(header)
        defer { window.close() }

        let turn = try #require(animation("brim.motion.rotation", in: view) as? CAKeyframeAnimation)
        #expect(turn.repeatCount == .infinity)
        #expect(turn.calculationMode == .linear)
        #expect(turn.duration == 1)
        let quarter = try #require((turn.values?[1] as? NSValue)?.caTransform3DValue)
        let centre = CGPoint(x: 5, y: 5).applying(CATransform3DGetAffineTransform(quarter))
        #expect(abs(centre.x - 5) < 1e-9 && abs(centre.y - 5) < 1e-9)
        #expect(turn.values?.count == 5)
    }

    // MARK: - Helpers

    /// On screen, as the idle animations run only then.
    private func shown(_ view: NSView) async throws -> (NSView, NSWindow) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 200), styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(view)
        window.orderFront(nil)
        try #require(await eventually { window.occlusionState.contains(.visible) })
        return (view, window)
    }

    private func animation(_ key: String, in view: NSView) -> CAAnimation? {
        func layers(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(layers) }
        return ([view] + descendants(of: view)).compactMap(\.layer).flatMap(layers).lazy.compactMap { $0.animation(forKey: key) }.first
    }
}
