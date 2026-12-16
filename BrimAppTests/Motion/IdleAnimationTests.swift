@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct IdleAnimationTests {
    @Test("A responding session's status pill counts its dots") func respondingPill() {
        let view = FocusView(PopoverSamples.focus(.tripPlanner))

        #expect(descendants(of: view).compactMap { ($0 as? IdleSymbolView)?.effect } == [.iterativeVariableColor])
    }

    @Test("A responding session's row pulses its dot") func respondingRow() {
        let view = SessionListView(tiles: [], groups: PopoverSamples.overview().groups)

        #expect(descendants(of: view).compactMap { ($0 as? IdleSymbolView)?.effect } == [.pulse])
    }

    @Test("The Listening mark pings while shown, a ring growing to 1.5 times and fading over 1.6 s after 1.2 s, again and again")
    func ping() throws {
        let (view, window) = shown(EmptyStateCardViews.make(try #require(cards(simulators: [device("iPhone 17 Pro")]).first { if case .listening = $0 { true } else { false } }), actions: EmptyStateActions()))

        let ping = try #require(animation("brim.motion.ping", in: view) as? CAAnimationGroup)
        #expect(ping.duration == 2.8)
        #expect(ping.repeatCount == .infinity)
        let parts = try #require(ping.animations as? [CABasicAnimation])
        #expect(Set(parts.map(\.keyPath)) == ["transform.scale", "opacity"])
        #expect(parts.allSatisfy { $0.beginTime == 1.2 && $0.duration == 1.6 && $0.timingFunction == CAMediaTimingFunction(name: .easeOut) })
        #expect(parts.first { $0.keyPath == "transform.scale" }?.toValue as? Double == 1.5)
        #expect(parts.first { $0.keyPath == "opacity" }?.toValue as? Double == 0)

        view.removeFromSuperview()
        #expect(animation("brim.motion.ping", in: view) == nil)
        withExtendedLifetime(window) {}
    }

    @Test("A reconnecting source's ring turns about its centre, a turn a second, again and again") func reconnecting() throws {
        let header = PopoverHeaderBar()
        header.display(PopoverHeaderPresenter.map(
            host: HostModel(majorVersion: 27, minorVersion: 1, availability: .available), sourceHealth: [.log: .reconnecting(attempt: 2)],
            isPaused: false, locale: Locale(identifier: "en_US"), home: URL(fileURLWithPath: "/Users/someone", isDirectory: true)))
        let (view, window) = shown(header)

        let turn = try #require(animation("brim.motion.rotation", in: view) as? CAKeyframeAnimation)
        #expect(turn.repeatCount == .infinity)
        #expect(turn.calculationMode == .linear)
        #expect(turn.duration == 1)
        let quarter = try #require((turn.values?[1] as? NSValue)?.caTransform3DValue)
        let centre = CGPoint(x: 5, y: 5).applying(CATransform3DGetAffineTransform(quarter))
        #expect(abs(centre.x - 5) < 1e-9 && abs(centre.y - 5) < 1e-9)
        #expect(turn.values?.count == 5)
        withExtendedLifetime(window) {}
    }

    // MARK: - Helpers

    private func shown(_ view: NSView) -> (NSView, NSWindow) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 200), styleMask: [], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(view)
        return (view, window)
    }

    private func animation(_ key: String, in view: NSView) -> CAAnimation? {
        func layers(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(layers) }
        return ([view] + descendants(of: view)).compactMap(\.layer).flatMap(layers).lazy.compactMap { $0.animation(forKey: key) }.first
    }
}
