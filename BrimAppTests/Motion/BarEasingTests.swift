import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class BarEasingTests: XCTestCase {
    func test_ease_growsARowsBarFromItsOldFillToItsNewOneWithDataTiming() {
        let (motion, time) = makeMotion()
        let sut = makeSUT(fill: 0.6)

        sut.ease(EasedValue(from: 0.2, to: 0.6), from: ContextBarView(fill: 0.2, color: .systemBlue, key: "bar"), with: motion)

        XCTAssertEqual(sut.drawnFill, 0.2)
        XCTAssertEqual(sut.elementValue, 0.6)
        time.advance(by: 0.1)
        XCTAssertGreaterThan(sut.drawnFill, 0.2)
        XCTAssertLessThan(sut.drawnFill, 0.6)
        time.advance(by: 1)
        XCTAssertEqual(sut.drawnFill, 0.6)
    }

    func test_carryOn_whileEasingCarriesOnFromWhereItWasRatherThanJumpingToItsFillOrStartingAgain() {
        let (motion, time) = makeMotion()
        let old = makeSUT(fill: 0.6)
        old.ease(EasedValue(from: 0.2, to: 0.6), from: ContextBarView(fill: 0.2, color: .systemBlue, key: "bar"), with: motion)
        time.advance(by: 0.12)
        let sut = makeSUT(fill: 0.6)

        sut.carryOn(from: old, with: motion)

        XCTAssertEqual(sut.drawnFill, old.drawnFill, accuracy: 1e-9)
        XCTAssertGreaterThan(sut.drawnFill, 0.2)
        XCTAssertLessThan(sut.drawnFill, 0.6)
        time.advance(by: 1)
        XCTAssertEqual(sut.drawnFill, 0.6)
    }

    func test_ease_toANewFillWhileEasingEasesFromWhatWasDrawnNotFromTheOldFill() {
        let (motion, time) = makeMotion()
        let old = makeSUT(fill: 0.6)
        old.ease(EasedValue(from: 0.2, to: 0.6), from: ContextBarView(fill: 0.2, color: .systemBlue, key: "bar"), with: motion)
        time.advance(by: 0.1)
        let sut = makeSUT(fill: 0.8)

        sut.ease(EasedValue(from: 0.6, to: 0.8), from: old, with: motion)

        XCTAssertEqual(sut.drawnFill, old.drawnFill)
        XCTAssertGreaterThan(sut.drawnFill, 0.2)
        XCTAssertLessThan(sut.drawnFill, 0.6)
    }

    func test_ease_easesTheFocussBarDownToEmptyDrawingThePartsItHad() {
        let (motion, time) = makeMotion()
        let old = SegmentedContextBarView(bar(.parts([part(.instructions, 0.1), part(.latestResponse, 0.3)])))
        let sut = makeSegmentedSUT(bar(.parts([])))

        sut.ease(EasedValue(from: 0.4, to: 0), from: old, with: motion)

        XCTAssertEqual(sut.drawnFill, 0.4)
        XCTAssertNotEqual(image(sut), image(SegmentedContextBarView(bar(.parts([])))))
        time.advance(by: 1)
        XCTAssertEqual(sut.drawnFill, 0)
    }

    func test_carryOn_whileEasingCarriesTheFocussBarOn() {
        let (motion, time) = makeMotion()
        let old = SegmentedContextBarView(bar(.single(0.6)))
        old.ease(EasedValue(from: 0.2, to: 0.6), from: ContextBarView(fill: 0.2, color: .systemBlue, key: "bar"), with: motion)
        time.advance(by: 0.12)
        let sut = makeSegmentedSUT(bar(.single(0.6)))

        sut.carryOn(from: old, with: motion)

        XCTAssertEqual(sut.drawnFill, old.drawnFill, accuracy: 1e-9)
        XCTAssertGreaterThan(sut.drawnFill, 0.2)
        XCTAssertLessThan(sut.drawnFill, 0.6)
    }

    func test_ease_withReduceMotionTakesTheNewFillAtOnce() {
        let (motion, _) = makeMotion(reduceMotion: true)
        let sut = makeSUT(fill: 0.6)

        sut.ease(EasedValue(from: 0.2, to: 0.6), from: sut, with: motion)

        XCTAssertEqual(sut.drawnFill, 0.6)
    }

    func test_ease_easesTheFocussBarsWholeFillItsPartsInProportion() {
        let (motion, time) = makeMotion()
        let sut = makeSegmentedSUT(bar(.parts([part(.instructions, 0.1), part(.latestResponse, 0.3)])))
        XCTAssertEqual(sut.elementValue, 0.4)

        sut.ease(EasedValue(from: 0.2, to: 0.4), from: SegmentedContextBarView(bar(.single(0.2))), with: motion)

        XCTAssertEqual(sut.drawnFill, 0.2)
        time.advance(by: 1)
        XCTAssertEqual(sut.drawnFill, 0.4)
    }

    func test_elementKey_ofABarOfStripesIsntAFilledOnesSoItFadesInInItsPlace() {
        let filled = SegmentedContextBarView(bar(.single(0.9)))
        let striped = SegmentedContextBarView(bar(.stripes))

        XCTAssertNotEqual(filled.elementKey, striped.elementKey)
        XCTAssertNil(striped.elementValue)
        XCTAssertEqual(StripedBarView(height: 6, cornerRadius: 3, key: "row stripes").elementKey, "row stripes")
        XCTAssertNil(StripedBarView(height: 6, cornerRadius: 3).elementKey)
    }

    func test_elementKey_ofASessionRowsBarFilledOrStripedIsItsSessions() {
        let rows = (PopoverSamples.overview().groups + PopoverSamples.overview(sessions: 2).groups).flatMap(\.apps).flatMap(\.sessions)
        XCTAssertTrue(rows.contains { if case .fill = $0.bar { true } else { false } })
        XCTAssertTrue(rows.contains { $0.bar == .stripes })

        for row in rows {
            let view = SessionListRowView(row)
            let barKeys = descendants(of: view).filter { $0 is ContextBarView || $0 is StripedBarView }.compactMap {
                ($0 as? any ShownElement)?.elementKey
            }
            XCTAssertEqual(barKeys.count, 1)
            XCTAssertTrue(barKeys.allSatisfy { $0.hasSuffix("\(row.key)") && $0 != view.elementKey })
        }
    }

    // MARK: - Helpers

    private func makeSUT(fill: Double, file: StaticString = #filePath, line: UInt = #line) -> ContextBarView {
        let sut = ContextBarView(fill: fill, color: .systemBlue, key: "bar")
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private func makeSegmentedSUT(
        _ viewModel: SegmentedContextBarViewModel, file: StaticString = #filePath, line: UInt = #line
    ) -> SegmentedContextBarView {
        let sut = SegmentedContextBarView(viewModel)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    /// Motion on a clock only the test moves.
    private func makeMotion(reduceMotion: Bool = false) -> (MotionPlayer, ManualAnimationClock) {
        let time = ManualAnimationClock()
        return (MotionPlayer(reduceMotion: { reduceMotion }, clock: time.clock), time)
    }

    private func image(_ view: NSView) -> Data? {
        view.frame = NSRect(x: 0, y: 0, width: 300, height: 30)
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap.tiffRepresentation
    }

    private func bar(_ fill: SegmentedContextBarViewModel.Fill) -> SegmentedContextBarViewModel {
        SegmentedContextBarViewModel(fill: fill, level: .ok, markers: [], accessibilityLabel: "")
    }

    private func part(_ part: SessionInsights.Part, _ fraction: Double) -> SegmentedContextBarViewModel.Part {
        SegmentedContextBarViewModel.Part(part: part, fraction: fraction)
    }
}
