import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct PopoverContentMotionTests {
    @Test("Going deeper slides the new screen in from the trailing side and the old one, as a picture, out to the leading side")
    func deeper() throws {
        let sut = makeSUT()
        sut.display(overview)

        sut.display(session)

        #expect(sut.arrangedSubviews.map { offset(entering: $0) } == [14, 14])
        let picture = try #require(picture(in: sut))
        #expect(offset(leaving: picture) == -14)
        #expect(picture.frame == sut.bounds)
        #expect(!picture.isAccessibilityElement())
        #expect(timing(of: picture) == Motion.layout.timing(reduceMotion: false))
    }

    @Test("The old screen's picture stays at the top as the new screen sets the content's height") func pictureAtTheTop() throws {
        let sut = makeSUT()
        sut.display(overview)
        sut.display(session)
        let picture = try #require(picture(in: sut))

        sut.setFrameSize(NSSize(width: 340, height: 600))

        #expect(picture.frame.size == NSSize(width: 340, height: 400))
        #expect(sut.isFlipped ? picture.frame.minY == 0 : picture.frame.maxY == 600)
    }

    @Test("Going back slides the new screen in from the leading side and the old one out to the trailing side") func back() throws {
        let sut = makeSUT()
        sut.display(session)

        sut.display(overview)

        #expect(sut.arrangedSubviews.map { offset(entering: $0) } == [-14])
        #expect(offset(leaving: try #require(picture(in: sut))) == 14)
    }

    @Test("The old screen's picture goes once it has left") func pictureRemoved() async {
        let sut = makeSUT()
        sut.display(overview)
        sut.display(session)

        #expect(await eventually { picture(in: sut) == nil })
    }

    @Test("An update during a slide carries its views on through what's left of it") func updateDuringASlide() throws {
        var now: CFTimeInterval = 100
        let sut = makeSUT()
        sut.motion.clock.now = { now }
        sut.display(overview)
        sut.display(session)
        now = 100.1

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")))

        for view in sut.arrangedSubviews {
            let move = try #require(view.layer?.animation(forKey: MotionPlayer.offsetKey))
            #expect(offset(entering: view) == 14)
            let slideBegan = try #require(view.layer?.convertTime(CACurrentMediaTime(), from: nil)) - 0.1
            #expect(abs(move.beginTime - slideBegan) < 0.05)
            #expect(view.layer?.animation(forKey: MotionPlayer.opacityKey)?.beginTime == move.beginTime)
        }
    }

    @Test("An update once the slide is over animates nothing") func updateAfterASlide() {
        var now: CFTimeInterval = 100
        let sut = makeSUT()
        sut.motion.clock.now = { now }
        sut.display(overview)
        sut.display(session)
        now = 101

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")))

        #expect(sut.arrangedSubviews.allSatisfy { $0.layer?.animationKeys() ?? [] == [] })
    }

    @Test("An update of the same screen fades in what it adds, and leaves what it kept") func updateFadesInWhatsNew() throws {
        let sut = makeSUT()
        sut.display(.live(.overview(PopoverSamples.overview(sessions: 2)), endedToday: nil))
        let keptKeys = Set(rows(in: sut).map(\.key))

        sut.display(.live(.overview(PopoverSamples.overview(sessions: 3)), endedToday: nil))

        let (kept, new) = (rows(in: sut).filter { keptKeys.contains($0.key) }, rows(in: sut).filter { !keptKeys.contains($0.key) })
        #expect(kept.count == 2)
        #expect(kept.allSatisfy { fade(of: $0, in: sut) == nil })
        let newRow = try #require(new.first)
        let fade = try #require(fade(of: newRow, in: sut))
        #expect(fade.duration == 0.2)
    }

    @Test("A new app fades in as a whole card, and the sessions' count rolls up") func overviewUpdate() throws {
        let sut = makeSUT()
        sut.display(.live(.overview(PopoverSamples.overview(sessions: 2)), endedToday: nil))
        let before = Set(descendants(of: sut).compactMap { ($0 as? any ShownElement)?.elementKey })

        sut.display(.live(.overview(PopoverSamples.overview(sessions: 3)), endedToday: nil))

        let new = descendants(of: sut).compactMap { $0 as? any ShownElement }.filter { $0.elementKey.map { !before.contains($0) } ?? false }
        let card = try #require(new.first { $0.elementKey?.hasPrefix("app ") == true })
        #expect(card.layer?.animation(forKey: MotionPlayer.opacityKey) != nil)
        #expect(new.filter { $0.layer?.animation(forKey: MotionPlayer.opacityKey) != nil }.count == 1)
        let count = try #require(descendants(of: sut).first { ($0 as? any ShownElement)?.elementKey == "tile-number 0" })
        #expect(count.superview?.subviews.contains { ($0 as? NSTextField)?.stringValue == "2" && $0 !== count } == true)
    }

    @Test("Starting to rename fades the field in with layout timing in the title's place, and ending it fades the title back")
    func rename() throws {
        let sut = makeSUT()
        sut.display(session)

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, renaming: true)))

        let field = try #require(descendants(of: sut).first { $0 is RenameField })
        let fade = try #require(field.layer?.animation(forKey: MotionPlayer.opacityKey) as? CASpringAnimation)
        #expect((fade.perceptualDuration * 1_000).rounded() == 300)
        #expect(field.layer?.animation(forKey: MotionPlayer.offsetKey) == nil)

        sut.display(session)

        let title = try #require(descendants(of: sut).first { ($0 as? any ShownElement)?.elementKey == "session-title" })
        #expect((title.layer?.animation(forKey: MotionPlayer.opacityKey) as? CASpringAnimation) != nil)
    }

    @Test("Navigating fades nothing in inside the arriving screen, which slides as a whole") func navigationFadesNothingInside() {
        let sut = makeSUT()
        sut.display(.ended(back: "All sessions", groups: [], emptyText: nil))

        sut.display(overview)

        #expect(
            rows(in: sut).allSatisfy { row in
                sequence(first: row, next: \.superview).prefix { !sut.arrangedSubviews.contains($0) }.allSatisfy {
                    $0.layer?.animation(forKey: MotionPlayer.opacityKey) == nil
                }
            })
    }

    @Test("With Reduce Motion the screens only cross-fade") func reduceMotion() throws {
        let sut = makeSUT(reduceMotion: true)
        sut.display(overview)

        sut.display(session)

        for view in sut.arrangedSubviews {
            #expect(view.layer?.animation(forKey: MotionPlayer.offsetKey) == nil)
            #expect(timing(of: view) == Motion.layout.timing(reduceMotion: true))
        }
        let picture = try #require(picture(in: sut))
        #expect(picture.layer?.animation(forKey: MotionPlayer.offsetKey) == nil)
        #expect(picture.layer?.animation(forKey: MotionPlayer.opacityKey) != nil)
    }

    @Test("A change of the live screen's form swaps: the old goes at once and the new fades in") func reformed() {
        let sut = makeSUT()
        sut.display(.live(.empty(cards()), endedToday: nil))

        sut.display(overview)

        #expect(picture(in: sut) == nil)
        #expect(sut.arrangedSubviews.map { timing(of: $0) } == [Motion.live.timing(reduceMotion: false)])
        #expect(sut.arrangedSubviews.allSatisfy { $0.layer?.animation(forKey: MotionPlayer.offsetKey) == nil })
    }

    @Test("An update of the same screen, and the first screen shown, don't animate") func updated() {
        let sut = makeSUT()
        sut.display(overview)
        #expect(sut.arrangedSubviews.allSatisfy { $0.layer?.animationKeys() ?? [] == [] })

        sut.display(.live(.overview(PopoverSamples.overview(sessions: 2)), endedToday: nil))

        #expect(picture(in: sut) == nil)
        #expect(sut.arrangedSubviews.allSatisfy { $0.layer?.animationKeys() ?? [] == [] })
    }

    // MARK: - Helpers

    private let overview = PopoverContentViewModel.live(.overview(PopoverSamples.overview()), endedToday: nil)
    private let session = PopoverContentViewModel.session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner))

    private func makeSUT(reduceMotion: Bool = false) -> PopoverContentStack {
        let sut = PopoverContentStack()
        sut.motion = MotionPlayer(reduceMotion: { reduceMotion })
        sut.frame = NSRect(x: 0, y: 0, width: 340, height: 400)
        return sut
    }

    /// The fade of `view`, or of what holds it, below the stack.
    private func fade(of view: NSView, in sut: PopoverContentStack) -> CAAnimation? {
        sequence(first: view, next: \.superview).prefix { $0 !== sut }.lazy.compactMap { $0.layer?.animation(forKey: MotionPlayer.opacityKey) }.first
    }

    private func rows(in sut: PopoverContentStack) -> [SessionListRowView] {
        descendants(of: sut).compactMap { $0 as? SessionListRowView }
    }

    private func picture(in sut: PopoverContentStack) -> NSView? {
        sut.subviews.first { !sut.arrangedSubviews.contains($0) }
    }

    private func offset(entering view: NSView) -> CGFloat? {
        ((view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)?.fromValue as? NSValue)?.sizeValue.width
    }

    private func offset(leaving view: NSView) -> CGFloat? {
        ((view.layer?.animation(forKey: MotionPlayer.offsetKey) as? CABasicAnimation)?.toValue as? NSValue)?.sizeValue.width
    }

    private func timing(of view: NSView) -> Motion.Timing? {
        switch view.layer?.animation(forKey: MotionPlayer.opacityKey) {
        case let spring as CASpringAnimation: Motion.Timing(.spring, spring.perceptualDuration)
        case let eased as CABasicAnimation:
            Motion.Timing(eased.timingFunction == CAMediaTimingFunction(name: .easeOut) ? .easeOut : .easeInOut, eased.duration)
        default: nil
        }
    }
}
