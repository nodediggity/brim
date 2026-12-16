@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct ShownElementsMotionTests {
    @Test("After a rebuild, an element with a new key fades in with live timing, and a kept one doesn't") func appears() throws {
        let root = NSView()
        root.addSubview(Element("a"))
        let shown = ShownElementsMotion.read(in: root)
        let (kept, new) = (Element("a"), Element("b"))
        root.subviews = [kept, new]

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        let fade = try #require(new.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)
        #expect(fade.fromValue as? Double == 0)
        #expect(fade.duration == 0.2)
        #expect(new.layer?.animation(forKey: MotionPlayer.offsetKey) == nil)
        #expect(kept.layer?.animationKeys() ?? [] == [])
    }

    @Test("Inside an element that appears, a new element doesn't fade again") func nested() {
        let root = NSView()
        let shown = ShownElementsMotion.read(in: root)
        let (outer, inner) = (Element("card"), Element("row"))
        outer.addSubview(inner)
        root.addSubview(outer)

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        #expect(outer.layer?.animation(forKey: MotionPlayer.opacityKey) != nil)
        #expect(inner.layer?.animationKeys() ?? [] == [])
    }

    @Test("A kept element whose value changed eases from its old value, given what stood for it before") func eases() {
        let root = NSView()
        let old = Element("tokens", value: 400)
        root.addSubview(old)
        let shown = ShownElementsMotion.read(in: root)
        let (unchanged, changed) = (Element("fill", value: 0.1), Element("tokens", value: 650))
        root.subviews = [unchanged, changed]
        root.subviews.first?.addSubview(NSView())

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        #expect(changed.eased == [EasedValue(from: 400, to: 650)])
        #expect(changed.easedFrom === old)
        #expect(unchanged.eased == [])
    }

    @Test("A view without a key is only drawn, and never fades in") func keyless() {
        let root = NSView()
        let shown = ShownElementsMotion.read(in: root)
        let view = Element(nil)
        root.addSubview(view)

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        #expect(view.layer?.animationKeys() ?? [] == [])
    }

    @Test("Of two elements with one key, the first counts") func duplicateKeys() {
        let root = NSView()
        root.subviews = [Element("n", value: 1), Element("n", value: 5)]
        let shown = ShownElementsMotion.read(in: root)
        let (first, second) = (Element("n", value: 2), Element("n", value: 2))
        root.subviews = [first, second]

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        #expect(first.eased == [EasedValue(from: 1, to: 2)])
        #expect(second.eased == [])
    }

    // MARK: - Helpers

    private final class Element: NSView, ShownElement {
        let elementKey: String?
        let elementValue: Double?
        private(set) var eased: [EasedValue] = []
        private(set) var easedFrom: NSView?

        init(_ key: String?, value: Double? = nil) {
            elementKey = key
            elementValue = value
            super.init(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        func ease(_ value: EasedValue, from old: any ShownElement, with motion: MotionPlayer) {
            eased.append(value)
            easedFrom = old
        }
    }
}
