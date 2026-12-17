import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct ShownElementsMotionTests {
    @Test("After a rebuild, an element with a new key fades in with live timing, and a kept one doesn't") func appears() throws {
        let root = NSView()
        root.addSubview(Element("a"))
        let shown = ShownElementsMotion.read(in: root, motion: MotionPlayer(reduceMotion: { false }))
        let (kept, new) = (Element("a"), Element("b"))
        root.subviews = [kept, new]

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        let fade = try #require(new.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)
        #expect(fade.fromValue as? Double == 0)
        #expect(fade.duration == 0.2)
        #expect(new.layer?.animation(forKey: MotionPlayer.offsetKey) == nil)
        #expect(kept.layer?.animationKeys() ?? [] == [])
    }

    @Test("A kept element whose value didn't change is handed the one before, so it carries on what that was doing") func carriesOn() {
        let root = NSView()
        let old = Element("tokens", value: 400)
        root.subviews = [old, Element("fill", value: 0.1)]
        let shown = ShownElementsMotion.read(in: root, motion: MotionPlayer(reduceMotion: { false }))
        let (kept, changed) = (Element("tokens", value: 400), Element("fill", value: 0.2))
        root.subviews = [kept, changed]

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        #expect(kept.carriedOnFrom === old)
        #expect(kept.eased == [])
        #expect(changed.eased == [EasedValue(from: 0.1, to: 0.2)])
        #expect(changed.carriedOnFrom == nil)
    }

    @Test("An element rebuilt while fading in carries on its fade from where it was; one that has arrived doesn't fade again")
    func fadeCarriesOn() throws {
        let motion = MotionPlayer(reduceMotion: { false })
        let root = NSView()
        let empty = ShownElementsMotion.read(in: root, motion: motion)
        root.subviews = [Element("fading"), Element("arrived")]
        ShownElementsMotion.play(from: empty, in: root, motion: motion)
        root.subviews[1].layer?.setValue(CACurrentMediaTime() - 1, forKey: ShownElementsMotion.enteredKey)
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        let (fading, arrived) = (Element("fading"), Element("arrived"))
        root.subviews = [fading, arrived]

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        let fade = try #require(fading.layer?.animation(forKey: MotionPlayer.opacityKey))
        #expect(fade.beginTime > 0)
        #expect(arrived.layer?.animation(forKey: MotionPlayer.opacityKey) == nil)
    }

    @Test("Inside an element that appears, a new element doesn't fade again") func nested() {
        let root = NSView()
        let shown = ShownElementsMotion.read(in: root, motion: MotionPlayer(reduceMotion: { false }))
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
        let shown = ShownElementsMotion.read(in: root, motion: MotionPlayer(reduceMotion: { false }))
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
        let shown = ShownElementsMotion.read(in: root, motion: MotionPlayer(reduceMotion: { false }))
        let view = Element(nil)
        root.addSubview(view)

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        #expect(view.layer?.animationKeys() ?? [] == [])
    }

    @Test("Of two elements with one key, the first counts") func duplicateKeys() {
        let root = NSView()
        root.subviews = [Element("n", value: 1), Element("n", value: 5)]
        let shown = ShownElementsMotion.read(in: root, motion: MotionPlayer(reduceMotion: { false }))
        let (first, second) = (Element("n", value: 2), Element("n", value: 2))
        root.subviews = [first, second]

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        #expect(first.eased == [EasedValue(from: 1, to: 2)])
        #expect(second.eased == [])
    }

    @Test("An element that fades in with another timing, as a control does with layout, fades without moving") func fadesWithItsTiming() throws {
        let root = NSView()
        let shown = ShownElementsMotion.read(in: root, motion: MotionPlayer(reduceMotion: { false }))
        let new = Element("relaunch", entrance: .fade(.layout))
        root.addSubview(new)

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        let fade = try #require(new.layer?.animation(forKey: MotionPlayer.opacityKey) as? CASpringAnimation)
        #expect((fade.perceptualDuration * 1_000).rounded() == 300)
        #expect(new.layer?.animation(forKey: MotionPlayer.offsetKey) == nil)
    }

    @Test("An element that enters by revealing settles down from 6 pt above with its own timing") func reveals() throws {
        let root = NSView()
        let shown = ShownElementsMotion.read(in: root, motion: MotionPlayer(reduceMotion: { false }))
        let new = Element("failure", entrance: .reveal(.layout))
        root.addSubview(new)

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        let fade = try #require(new.layer?.animation(forKey: MotionPlayer.opacityKey) as? CASpringAnimation)
        #expect((fade.perceptualDuration * 1_000).rounded() == 300)
        let move = try #require(new.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        #expect((move.fromValue as? NSValue)?.sizeValue.height == 6)
    }

    @Test("A gone element that revealed leaves as a picture moving up; a gone plain one goes at once") func leaves() throws {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        let revealed = Element("failure", entrance: .reveal(.layout))
        revealed.frame = NSRect(x: 10, y: 20, width: 30, height: 10)
        let card = NSView(frame: NSRect(x: 5, y: 5, width: 60, height: 40))
        card.addSubview(revealed)
        root.subviews = [card, Element("row")]
        let shown = ShownElementsMotion.read(in: root, motion: MotionPlayer(reduceMotion: { false }))
        root.subviews = []

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        let picture = try #require(root.subviews.first as? NSImageView)
        #expect(root.subviews.count == 1)
        #expect(picture.frame == NSRect(x: 15, y: 25, width: 30, height: 10))
        let move = try #require(picture.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        #expect((move.toValue as? NSValue)?.sizeValue.height == 6)
        #expect((picture.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)?.toValue as? Double == 0)
    }

    @Test("A revealed element inside one that's gone goes with it, at once") func leavesWithItsParent() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        let card = Element("card")
        card.addSubview(Element("failure", entrance: .reveal(.layout)))
        root.subviews = [card]
        let shown = ShownElementsMotion.read(in: root, motion: MotionPlayer(reduceMotion: { false }))
        root.subviews = []

        ShownElementsMotion.play(from: shown, in: root, motion: MotionPlayer(reduceMotion: { false }))

        #expect(root.subviews.isEmpty)
    }

    @Test("With Reduce Motion a revealed element leaves fading without moving; where its motion doesn't run, at once")
    func leavesReduced() throws {
        let reduced = MotionPlayer(reduceMotion: { true })
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        root.subviews = [Element("failure", entrance: .reveal(.layout)), Element("total", entrance: .reveal(.data))]
        let shown = ShownElementsMotion.read(in: root, motion: reduced)
        root.subviews = []

        ShownElementsMotion.play(from: shown, in: root, motion: reduced)

        let picture = try #require(root.subviews.first)
        #expect(root.subviews.count == 1)
        #expect(picture.layer?.animation(forKey: MotionPlayer.opacityKey) != nil)
        #expect(picture.layer?.animation(forKey: MotionPlayer.offsetKey) == nil)
    }

    // MARK: - Helpers

    private final class Element: NSView, ShownElement {
        let elementKey: String?
        let elementValue: Double?
        let entrance: ElementEntrance
        private(set) var eased: [EasedValue] = []
        private(set) var easedFrom: NSView?
        private(set) var carriedOnFrom: NSView?

        init(_ key: String?, value: Double? = nil, entrance: ElementEntrance = .fade(.live)) {
            elementKey = key
            elementValue = value
            self.entrance = entrance
            super.init(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        func ease(_ value: EasedValue, from old: any ShownElement, with motion: MotionPlayer) {
            eased.append(value)
            easedFrom = old
        }

        func carryOn(from old: any ShownElement, with motion: MotionPlayer) {
            carriedOnFrom = old
        }
    }
}
