import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class ShownElementsMotionTests: XCTestCase {
    func test_play_afterARebuildFadesAnElementWithANewKeyInWithLiveTimingAndNotAKeptOne() throws {
        let (motion, _) = makeMotion()
        let root = NSView()
        root.addSubview(Element("a"))
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        let (kept, new) = (Element("a"), Element("b"))
        root.subviews = [kept, new]

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        let fade = try XCTUnwrap(new.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)
        XCTAssertEqual(fade.fromValue as? Double, 0)
        XCTAssertEqual(fade.duration, 0.2)
        XCTAssertNil(new.layer?.animation(forKey: MotionPlayer.offsetKey))
        XCTAssertEqual(kept.layer?.animationKeys() ?? [], [])
    }

    func test_play_handsAKeptElementWhoseValueDidntChangeTheOneBeforeSoItCarriesOnWhatThatWasDoing() {
        let (motion, _) = makeMotion()
        let root = NSView()
        let old = Element("tokens", value: 400)
        root.subviews = [old, Element("fill", value: 0.1)]
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        let (kept, changed) = (Element("tokens", value: 400), Element("fill", value: 0.2))
        root.subviews = [kept, changed]

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        XCTAssertTrue(kept.carriedOnFrom === old)
        XCTAssertEqual(kept.eased, [])
        XCTAssertEqual(changed.eased, [EasedValue(from: 0.1, to: 0.2)])
        XCTAssertNil(changed.carriedOnFrom)
    }

    func test_play_carriesTheFadeOfAnElementRebuiltWhileFadingInOnFromWhereItWasAndDoesntFadeOneThatHasArrivedAgain() throws {
        let (motion, time) = makeMotion()
        let root = NSView()
        let empty = ShownElementsMotion.read(in: root, motion: motion)
        root.subviews = [Element("fading"), Element("arrived")]
        ShownElementsMotion.play(from: empty, in: root, motion: motion)
        time.advance(by: 0.1)
        root.subviews[1].layer?.setValue(time.time - 1, forKey: ShownElementsMotion.enteredKey)
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        let (fading, arrived) = (Element("fading"), Element("arrived"))
        root.subviews = [fading, arrived]

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        let fade = try XCTUnwrap(fading.layer?.animation(forKey: MotionPlayer.opacityKey))
        XCTAssertGreaterThan(fade.beginTime, 0)
        XCTAssertNil(arrived.layer?.animation(forKey: MotionPlayer.opacityKey))
    }

    func test_play_doesntFadeANewElementInsideOneThatAppearsAgain() {
        let (motion, _) = makeMotion()
        let root = NSView()
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        let (outer, inner) = (Element("card"), Element("row"))
        outer.addSubview(inner)
        root.addSubview(outer)

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        XCTAssertNotNil(outer.layer?.animation(forKey: MotionPlayer.opacityKey))
        XCTAssertEqual(inner.layer?.animationKeys() ?? [], [])
    }

    func test_play_easesAKeptElementWhoseValueChangedFromItsOldValueGivenWhatStoodForItBefore() {
        let (motion, _) = makeMotion()
        let root = NSView()
        let old = Element("tokens", value: 400)
        root.addSubview(old)
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        let (unchanged, changed) = (Element("fill", value: 0.1), Element("tokens", value: 650))
        root.subviews = [unchanged, changed]
        root.subviews.first?.addSubview(NSView())

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        XCTAssertEqual(changed.eased, [EasedValue(from: 400, to: 650)])
        XCTAssertTrue(changed.easedFrom === old)
        XCTAssertEqual(unchanged.eased, [])
    }

    func test_play_onlyDrawsAViewWithoutAKeyAndNeverFadesItIn() {
        let (motion, _) = makeMotion()
        let root = NSView()
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        let view = Element(nil)
        root.addSubview(view)

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        XCTAssertEqual(view.layer?.animationKeys() ?? [], [])
    }

    func test_play_countsTheFirstOfTwoElementsWithOneKey() {
        let (motion, _) = makeMotion()
        let root = NSView()
        root.subviews = [Element("n", value: 1), Element("n", value: 5)]
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        let (first, second) = (Element("n", value: 2), Element("n", value: 2))
        root.subviews = [first, second]

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        XCTAssertEqual(first.eased, [EasedValue(from: 1, to: 2)])
        XCTAssertEqual(second.eased, [])
    }

    func test_play_fadesAnElementThatFadesInWithAnotherTimingAsAControlDoesWithLayoutWithoutMovingIt() throws {
        let (motion, _) = makeMotion()
        let root = NSView()
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        let new = Element("relaunch", entrance: .fade(.layout))
        root.addSubview(new)

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        let fade = try XCTUnwrap(new.layer?.animation(forKey: MotionPlayer.opacityKey) as? CASpringAnimation)
        XCTAssertEqual((fade.perceptualDuration * 1_000).rounded(), 300)
        XCTAssertNil(new.layer?.animation(forKey: MotionPlayer.offsetKey))
    }

    func test_play_settlesAnElementThatEntersByRevealingDownFrom6ptAboveWithItsOwnTiming() throws {
        let (motion, _) = makeMotion()
        let root = NSView()
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        let new = Element("failure", entrance: .reveal(.layout))
        root.addSubview(new)

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        let fade = try XCTUnwrap(new.layer?.animation(forKey: MotionPlayer.opacityKey) as? CASpringAnimation)
        XCTAssertEqual((fade.perceptualDuration * 1_000).rounded(), 300)
        let move = try XCTUnwrap(new.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        XCTAssertEqual((move.fromValue as? NSValue)?.sizeValue.height, 6)
    }

    func test_play_letsAGoneElementThatRevealedLeaveAsAPictureMovingUpAndAGonePlainOneGoAtOnce() throws {
        let (motion, _) = makeMotion()
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        let revealed = Element("failure", entrance: .reveal(.layout))
        revealed.frame = NSRect(x: 10, y: 20, width: 30, height: 10)
        let card = NSView(frame: NSRect(x: 5, y: 5, width: 60, height: 40))
        card.addSubview(revealed)
        root.subviews = [card, Element("row")]
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        root.subviews = []

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        let picture = try XCTUnwrap(root.subviews.first as? NSImageView)
        XCTAssertEqual(root.subviews.count, 1)
        XCTAssertEqual(picture.frame, NSRect(x: 15, y: 25, width: 30, height: 10))
        let move = try XCTUnwrap(picture.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        XCTAssertEqual((move.toValue as? NSValue)?.sizeValue.height, 6)
        XCTAssertEqual((picture.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)?.toValue as? Double, 0)
    }

    func test_play_letsARevealedElementInsideOneThatsGoneGoWithItAtOnce() {
        let (motion, _) = makeMotion()
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        let card = Element("card")
        card.addSubview(Element("failure", entrance: .reveal(.layout)))
        root.subviews = [card]
        let shown = ShownElementsMotion.read(in: root, motion: motion)
        root.subviews = []

        ShownElementsMotion.play(from: shown, in: root, motion: motion)

        XCTAssertTrue(root.subviews.isEmpty)
    }

    func test_play_withReduceMotionLetsARevealedElementLeaveFadingWithoutMovingAndWhereItsMotionDoesntRunAtOnce() throws {
        let (reduced, _) = makeMotion(reduceMotion: true)
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        root.subviews = [Element("failure", entrance: .reveal(.layout)), Element("total", entrance: .reveal(.data))]
        let shown = ShownElementsMotion.read(in: root, motion: reduced)
        root.subviews = []

        ShownElementsMotion.play(from: shown, in: root, motion: reduced)

        let picture = try XCTUnwrap(root.subviews.first)
        XCTAssertEqual(root.subviews.count, 1)
        XCTAssertNotNil(picture.layer?.animation(forKey: MotionPlayer.opacityKey))
        XCTAssertNil(picture.layer?.animation(forKey: MotionPlayer.offsetKey))
    }

    // MARK: - Helpers

    /// Motion on a clock only the test moves.
    private func makeMotion(reduceMotion: Bool = false) -> (MotionPlayer, ManualAnimationClock) {
        let time = ManualAnimationClock()
        return (MotionPlayer(reduceMotion: { reduceMotion }, clock: time.clock), time)
    }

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
