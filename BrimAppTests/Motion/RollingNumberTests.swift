import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct RollingNumberTests {
    @Test("A number that grew rolls up: the new one rises from below as the old one leaves upwards, on the data spring")
    func rollsUp() throws {
        let (old, new, container) = makeSUT(old: "400", new: "650")

        new.ease(EasedValue(from: 400, to: 650), from: old, with: MotionPlayer(reduceMotion: { false }))

        #expect(offset(entering: new) == 8)
        let leaving = try #require(container.subviews.compactMap { $0 as? NSTextField }.first { $0 !== new })
        #expect(leaving.stringValue == "400")
        #expect(leaving.frame.origin == new.frame.origin)
        #expect(offset(leaving: leaving) == -8)
        let spring = try #require(new.layer?.animation(forKey: MotionPlayer.offsetKey) as? CASpringAnimation)
        #expect((spring.perceptualDuration * 100).rounded() == 45)
    }

    @Test("A number rebuilt mid-roll carries its roll on: the old value still leaves and the new one still rises, from when they began")
    func carriesOn() throws {
        let (old, rolling, _) = makeSUT(old: "400", new: "650")
        rolling.ease(EasedValue(from: 400, to: 650), from: old, with: MotionPlayer(reduceMotion: { false }))
        let container = FlippedView(frame: NSRect(x: 0, y: 0, width: 200, height: 40))
        let sut = RollingNumberLabel("650", style: .body, value: 650, key: "n")
        sut.frame = rolling.frame
        container.addSubview(sut)

        sut.carryOn(from: rolling, with: MotionPlayer(reduceMotion: { false }))

        let leaving = try #require(container.subviews.compactMap { $0 as? NSTextField }.first { $0 !== sut })
        #expect(leaving.stringValue == "400")
        #expect(offset(leaving: leaving) == -8)
        #expect(offset(entering: sut) == 8)
        #expect((sut.layer?.animation(forKey: MotionPlayer.offsetKey)?.beginTime ?? 0) > 0)
    }

    @Test("A number whose roll has ended, or that never rolled, is shown at rest when rebuilt") func carriesNothingOn() async throws {
        let (old, rolled, _) = makeSUT(old: "400", new: "650")
        rolled.ease(EasedValue(from: 400, to: 650), from: old, with: MotionPlayer(reduceMotion: { false }))
        try await Task.sleep(for: .milliseconds(800))
        let afterRoll = FlippedView(frame: NSRect(x: 0, y: 0, width: 200, height: 40))
        let rebuilt = RollingNumberLabel("650", style: .body, value: 650, key: "n")
        afterRoll.addSubview(rebuilt)
        rebuilt.carryOn(from: rolled, with: MotionPlayer(reduceMotion: { false }))
        #expect(afterRoll.subviews == [rebuilt])

        let container = FlippedView(frame: NSRect(x: 0, y: 0, width: 200, height: 40))
        let sut = RollingNumberLabel("400", style: .body, value: 400, key: "n")
        container.addSubview(sut)

        sut.carryOn(from: old, with: MotionPlayer(reduceMotion: { false }))

        #expect(container.subviews == [sut])
        #expect(sut.layer?.animationKeys() ?? [] == [])
    }

    @Test("A number that fell rolls down") func rollsDown() throws {
        let (old, new, container) = makeSUT(old: "650", new: "400")

        new.ease(EasedValue(from: 650, to: 400), from: old, with: MotionPlayer(reduceMotion: { false }))

        #expect(offset(entering: new) == -8)
        let leaving = try #require(container.subviews.first { $0 !== new } as? NSTextField)
        #expect(offset(leaving: leaving) == 8)
    }

    @Test("A right-aligned number's old value keeps its trailing edge") func rightAligned() throws {
        let (old, new, container) = makeSUT(old: "400", new: "1,650")
        new.alignment = .right
        old.frame.size.width = 30

        new.ease(EasedValue(from: 400, to: 1650), from: old, with: MotionPlayer(reduceMotion: { false }))

        let leaving = try #require(container.subviews.first { $0 !== new })
        #expect(leaving.frame.maxX == new.frame.maxX)
    }

    @Test("The old number goes once it has left") func leavingGoes() async {
        let (old, new, container) = makeSUT(old: "400", new: "650")

        new.ease(EasedValue(from: 400, to: 650), from: old, with: MotionPlayer(reduceMotion: { false }))

        #expect(await eventually { container.subviews == [new] })
    }

    @Test("With Reduce Motion a number changes at once") func reduceMotion() {
        let (old, new, container) = makeSUT(old: "400", new: "650")

        new.ease(EasedValue(from: 400, to: 650), from: old, with: MotionPlayer(reduceMotion: { true }))

        #expect(container.subviews == [new])
        #expect(new.layer?.animationKeys() ?? [] == [])
    }

    @Test("It's an element by its key, with its value") func element() {
        let label = RollingNumberLabel("650", style: .body, value: 650, key: "tokens")

        #expect(label.elementKey == "tokens")
        #expect(label.elementValue == 650)
    }

    // MARK: - Helpers

    /// Flipped, as the popover's stacks lay out top down; an offset up is then a negative y.
    private func makeSUT(old: String, new: String) -> (RollingNumberLabel, RollingNumberLabel, NSView) {
        let container = FlippedView(frame: NSRect(x: 0, y: 0, width: 200, height: 40))
        let oldLabel = RollingNumberLabel(old, style: .body, value: nil, key: "n")
        oldLabel.frame = NSRect(x: 4, y: 6, width: 40, height: 18)
        let newLabel = RollingNumberLabel(new, style: .body, value: nil, key: "n")
        newLabel.frame = NSRect(x: 10, y: 6, width: 40, height: 18)
        container.addSubview(newLabel)
        return (oldLabel, newLabel, container)
    }

    /// Points it comes from, down the screen.
    private func offset(entering view: NSView) -> CGFloat? {
        ((view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)?.fromValue as? NSValue)?.sizeValue.height
    }

    private func offset(leaving view: NSView) -> CGFloat? {
        ((view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)?.toValue as? NSValue)?.sizeValue.height
    }
}
