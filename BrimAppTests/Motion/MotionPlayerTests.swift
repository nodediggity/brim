import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct MotionPlayerTests {
    @Test("Appearing fades in and moves from its offset on the category's spring") func appearOnASpring() throws {
        let view = NSView()

        MotionPlayer(reduceMotion: { false }).play(.appear(from: MotionPlayer.Offset(x: 14, y: 0)), on: view, as: .layout)

        let opacity = try #require(view.layer?.animation(forKey: MotionPlayer.opacityKey) as? CASpringAnimation)
        #expect(opacity.keyPath == "opacity")
        #expect(opacity.fromValue as? Double == 0)
        #expect(opacity.toValue as? Double == 1)
        #expect(opacity.perceptualDuration == 0.3)
        #expect(opacity.bounce == 0)
        #expect(opacity.duration == opacity.settlingDuration)
        let offset = try #require(view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CASpringAnimation)
        #expect(offset.keyPath == "transform.translation")
        #expect(offset.fromValue as? NSValue == NSValue(size: CGSize(width: 14, height: 0)))
        #expect(offset.toValue as? NSValue == NSValue(size: .zero))
        #expect(offset.perceptualDuration == 0.3)
        #expect(view.layer?.opacity == 1)
    }

    @Test("Disappearing fades out and moves to its offset, an offset above moving up") func disappear() throws {
        let view = NSView()

        MotionPlayer(reduceMotion: { false }).play(.disappear(to: MotionPlayer.Offset(x: 0, y: 6)), on: view, as: .layout)

        let opacity = try #require(view.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)
        #expect(opacity.fromValue as? Double == 1)
        #expect(opacity.toValue as? Double == 0)
        let offset = try #require(view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        #expect(offset.fromValue as? NSValue == NSValue(size: .zero))
        #expect(offset.toValue as? NSValue == NSValue(size: CGSize(width: 0, height: 6)))
        #expect(view.layer?.opacity == 0)
    }

    @Test("In a flipped superview an offset above is a negative y") func flipped() throws {
        let superview = FlippedView()
        let view = NSView()
        superview.addSubview(view)

        MotionPlayer(reduceMotion: { false }).play(.appear(from: MotionPlayer.Offset(x: 0, y: 6)), on: view, as: .layout)

        let offset = try #require(view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        #expect(offset.fromValue as? NSValue == NSValue(size: CGSize(width: 0, height: -6)))
    }

    @Test("An eased category fades on its curve for its duration") func eased() throws {
        let view = NSView()

        MotionPlayer(reduceMotion: { false }).play(.appear(from: nil), on: view, as: .live)

        let opacity = try #require(view.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)
        #expect(!(opacity is CASpringAnimation))
        #expect(opacity.duration == 0.2)
        #expect(opacity.timingFunction == CAMediaTimingFunction(name: .easeOut))
        #expect(view.layer?.animation(forKey: MotionPlayer.offsetKey) == nil)
    }

    @Test("With Reduce Motion, movement drops to a fade on the shorter curve") func reduceMotion() throws {
        let view = NSView()

        MotionPlayer(reduceMotion: { true }).play(.appear(from: MotionPlayer.Offset(x: 14, y: 0)), on: view, as: .layout)

        let opacity = try #require(view.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation)
        #expect(!(opacity is CASpringAnimation))
        #expect(opacity.duration == 0.15)
        #expect(opacity.timingFunction == CAMediaTimingFunction(name: .easeInEaseOut))
        #expect(view.layer?.animation(forKey: MotionPlayer.offsetKey) == nil)
    }

    @Test("A cross-fade blends what the view draws into what it draws next, on the category's curve") func crossFade() throws {
        let view = NSView()

        MotionPlayer(reduceMotion: { false }).crossFade(view, as: .hover)

        let fade = try #require(view.layer?.animation(forKey: MotionPlayer.crossFadeKey) as? CATransition)
        #expect(fade.type == .fade)
        #expect(fade.duration == 0.12)
        #expect(fade.timingFunction == CAMediaTimingFunction(name: .easeOut))
    }

    @Test("Right to left, the trailing side is on the left") func rightToLeft() throws {
        let view = NSView()
        view.userInterfaceLayoutDirection = .rightToLeft

        MotionPlayer(reduceMotion: { false }).play(.appear(from: .init(x: 14, y: 0)), on: view, as: .layout)

        let move = try #require(view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)
        #expect(move.fromValue as? NSValue == NSValue(size: CGSize(width: -14, height: 0)))
    }

    @Test("A change animates where its kind has a timing now and the view isn't in a hidden window") func animates() {
        let view = NSView()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 10, height: 10), styleMask: [], backing: .buffered, defer: true)

        #expect(MotionPlayer(reduceMotion: { false }).animates(view, as: .layout))
        #expect(!MotionPlayer(reduceMotion: { true }).animates(view, as: .data))
        window.contentView?.addSubview(view)
        #expect(!MotionPlayer(reduceMotion: { false }).animates(view, as: .layout))
    }

    @Test("A view in a hidden window takes its end state at once, as it's shown at rest") func hiddenWindow() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let view = NSView()
        window.contentView?.addSubview(view)
        var completed = 0

        MotionPlayer(reduceMotion: { false }).play(.disappear(to: nil), on: view, as: .layout) { completed += 1 }
        MotionPlayer(reduceMotion: { false }).crossFade(view, as: .hover)

        #expect(view.layer?.animationKeys() ?? [] == [])
        #expect(view.layer?.opacity == 0)
        #expect(completed == 1)
    }

    @Test("What shouldn't animate takes its end state at once, and its completion runs") func noTiming() {
        let view = NSView()
        var completed = 0

        MotionPlayer(reduceMotion: { true }).play(.disappear(to: nil), on: view, as: .data) { completed += 1 }

        #expect(view.layer?.animationKeys() ?? [] == [])
        #expect(view.layer?.opacity == 0)
        #expect(completed == 1)
    }
}
