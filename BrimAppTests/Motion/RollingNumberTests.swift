import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class RollingNumberTests: XCTestCase {
    func test_ease_ofANumberThatGrewRollsItUpTheNewOneRisingFromBelowAsTheOldOneLeavesUpwardsOnTheDataSpring() throws {
        let (old, new, container, motion, _) = makeSUT(old: "400", new: "650")

        new.ease(EasedValue(from: 400, to: 650), from: old, with: motion)

        XCTAssertEqual(offset(entering: new), 8)
        let leaving = try XCTUnwrap(container.subviews.compactMap { $0 as? NSTextField }.first { $0 !== new })
        XCTAssertEqual(leaving.stringValue, "400")
        XCTAssertEqual(leaving.frame.origin, new.frame.origin)
        XCTAssertEqual(offset(leaving: leaving), -8)
        let spring = try XCTUnwrap(new.layer?.animation(forKey: MotionPlayer.offsetKey) as? CASpringAnimation)
        XCTAssertEqual((spring.perceptualDuration * 100).rounded(), 45)
    }

    func test_carryOn_midRollCarriesTheRollOnTheOldValueStillLeavingAndTheNewOneStillRisingFromWhenTheyBegan() throws {
        let (old, rolling, _, motion, time) = makeSUT(old: "400", new: "650")
        rolling.ease(EasedValue(from: 400, to: 650), from: old, with: motion)
        time.advance(by: 0.1)
        let container = FlippedView(frame: NSRect(x: 0, y: 0, width: 200, height: 40))
        let sut = RollingNumberLabel("650", style: .body, value: 650, key: "n")
        sut.frame = rolling.frame
        container.addSubview(sut)

        let before = CACurrentMediaTime()
        sut.carryOn(from: rolling, with: motion)
        let after = CACurrentMediaTime()

        let leaving = try XCTUnwrap(container.subviews.compactMap { $0 as? NSTextField }.first { $0 !== sut })
        XCTAssertEqual(leaving.stringValue, "400")
        XCTAssertEqual(offset(leaving: leaving), -8)
        XCTAssertEqual(offset(entering: sut), 8)
        let layer = try XCTUnwrap(sut.layer)
        // Begun 0.1 s back in Core Animation's time, which runs on while the roll is carried on.
        let began = try XCTUnwrap(layer.animation(forKey: MotionPlayer.offsetKey)?.beginTime)
        XCTAssertGreaterThanOrEqual(began, layer.convertTime(before, from: nil) - 0.1 - 1e-9)
        XCTAssertLessThanOrEqual(began, layer.convertTime(after, from: nil) - 0.1 + 1e-9)
    }

    func test_carryOn_ofANumberWhoseRollHasEndedOrThatNeverRolledShowsItAtRest() {
        let (old, rolled, _, motion, time) = makeSUT(old: "400", new: "650")
        rolled.ease(EasedValue(from: 400, to: 650), from: old, with: motion)
        time.advance(by: 1)
        let afterRoll = FlippedView(frame: NSRect(x: 0, y: 0, width: 200, height: 40))
        let rebuilt = RollingNumberLabel("650", style: .body, value: 650, key: "n")
        afterRoll.addSubview(rebuilt)
        rebuilt.carryOn(from: rolled, with: motion)
        XCTAssertEqual(afterRoll.subviews, [rebuilt])

        let container = FlippedView(frame: NSRect(x: 0, y: 0, width: 200, height: 40))
        let sut = RollingNumberLabel("400", style: .body, value: 400, key: "n")
        container.addSubview(sut)

        sut.carryOn(from: old, with: motion)

        XCTAssertEqual(container.subviews, [sut])
        XCTAssertEqual(sut.layer?.animationKeys() ?? [], [])
    }

    func test_ease_ofANumberThatFellRollsItDown() throws {
        let (old, new, container, motion, _) = makeSUT(old: "650", new: "400")

        new.ease(EasedValue(from: 650, to: 400), from: old, with: motion)

        XCTAssertEqual(offset(entering: new), -8)
        let leaving = try XCTUnwrap(container.subviews.first { $0 !== new } as? NSTextField)
        XCTAssertEqual(offset(leaving: leaving), 8)
    }

    func test_ease_ofARightAlignedNumberKeepsTheOldValuesTrailingEdge() throws {
        let (old, new, container, motion, _) = makeSUT(old: "400", new: "1,650")
        new.alignment = .right
        old.frame.size.width = 30

        new.ease(EasedValue(from: 400, to: 1650), from: old, with: motion)

        let leaving = try XCTUnwrap(container.subviews.first { $0 !== new })
        XCTAssertEqual(leaving.frame.maxX, new.frame.maxX)
    }

    func test_ease_removesTheOldNumberOnceItHasLeft() throws {
        let (old, new, container, motion, time) = makeSUT(old: "400", new: "650")

        new.ease(EasedValue(from: 400, to: 650), from: old, with: motion)

        let leaving = try XCTUnwrap(container.subviews.first { $0 !== new })
        let duration = try XCTUnwrap(leaving.layer?.animation(forKey: MotionPlayer.opacityKey)?.duration)
        time.advance(by: duration - 0.01)
        XCTAssertEqual(container.subviews, [new, leaving])
        time.advance(by: 0.02)
        XCTAssertEqual(container.subviews, [new])
    }

    func test_ease_withReduceMotionChangesANumberAtOnce() {
        let (old, new, container, motion, _) = makeSUT(old: "400", new: "650", reduceMotion: true)

        new.ease(EasedValue(from: 400, to: 650), from: old, with: motion)

        XCTAssertEqual(container.subviews, [new])
        XCTAssertEqual(new.layer?.animationKeys() ?? [], [])
    }

    func test_init_makesAnElementByItsKeyWithItsValue() {
        let label = RollingNumberLabel("650", style: .body, value: 650, key: "tokens")

        XCTAssertEqual(label.elementKey, "tokens")
        XCTAssertEqual(label.elementValue, 650)
    }

    // MARK: - Helpers

    /// Flipped, as the popover's stacks lay out top down; an offset up is then a negative y.
    private func makeSUT(
        old: String, new: String, reduceMotion: Bool = false, file: StaticString = #filePath, line: UInt = #line
    ) -> (RollingNumberLabel, RollingNumberLabel, NSView, MotionPlayer, ManualAnimationClock) {
        let container = FlippedView(frame: NSRect(x: 0, y: 0, width: 200, height: 40))
        let oldLabel = RollingNumberLabel(old, style: .body, value: nil, key: "n")
        oldLabel.frame = NSRect(x: 4, y: 6, width: 40, height: 18)
        let newLabel = RollingNumberLabel(new, style: .body, value: nil, key: "n")
        newLabel.frame = NSRect(x: 10, y: 6, width: 40, height: 18)
        container.addSubview(newLabel)
        let time = ManualAnimationClock()
        trackForMemoryLeaks(newLabel, file: file, line: line)
        trackForMemoryLeaks(container, file: file, line: line)
        return (oldLabel, newLabel, container, MotionPlayer(reduceMotion: { reduceMotion }, clock: time.clock), time)
    }

    /// Points it comes from, down the screen.
    private func offset(entering view: NSView) -> CGFloat? {
        ((view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)?.fromValue as? NSValue)?.sizeValue.height
    }

    private func offset(leaving view: NSView) -> CGFloat? {
        ((view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)?.toValue as? NSValue)?.sizeValue.height
    }
}
