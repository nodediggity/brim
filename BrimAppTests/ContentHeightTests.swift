import BrimCore
import CoreGraphics
import XCTest

@testable import BrimApp

final class ContentHeightTests: XCTestCase {
    func test_init_is300HighBeforeTheFirstMeasurement() {
        XCTAssertEqual(ContentHeight().value, 300)
    }

    func test_fit_takesTheMeasuredHeightUpTo560() {
        var sut = ContentHeight()

        sut.fit(measured: 240, layout: .empty)
        XCTAssertEqual(sut.value, 240)

        sut.fit(measured: 900, layout: .overview(chosenTile: nil))
        XCTAssertEqual(sut.value, 560)
    }

    func test_fit_toTheSameScreenGrowsButNeverShrinks() {
        var sut = ContentHeight()
        sut.fit(measured: 200, layout: .overview(chosenTile: nil))

        sut.fit(measured: 320, layout: .overview(chosenTile: nil))
        XCTAssertEqual(sut.value, 320)

        sut.fit(measured: 180, layout: .overview(chosenTile: nil))
        XCTAssertEqual(sut.value, 320)
    }

    func test_fit_toAChangedScreenOrLiveFormTakesItsHeightAtOnceSmallerOrNot() {
        var sut = ContentHeight()
        sut.fit(measured: 400, layout: .overview(chosenTile: nil))

        sut.fit(measured: 180, layout: .session)
        XCTAssertEqual(sut.value, 180)

        sut.fit(measured: 90, layout: .ended)
        XCTAssertEqual(sut.value, 90)
    }

    func test_fit_toAnotherTileFilterTakesItsHeightAtOnceAsAChangedForm() {
        var sut = ContentHeight()
        sut.fit(measured: 500, layout: ContentHeight.Layout(.live(.overview(PopoverSamples.overview()), endedToday: nil)))

        sut.fit(measured: 200, layout: ContentHeight.Layout(.live(.overview(PopoverSamples.overview(filter: .critical)), endedToday: nil)))

        XCTAssertEqual(sut.value, 200)
    }

    func test_release_onReopeningReleasesTheHeldHeight() {
        var sut = ContentHeight()
        sut.fit(measured: 400, layout: .overview(chosenTile: nil))
        sut.fit(measured: 200, layout: .overview(chosenTile: nil))

        sut.release(measured: 200)
        XCTAssertEqual(sut.value, 200)

        sut.fit(measured: 150, layout: .overview(chosenTile: nil))
        XCTAssertEqual(sut.value, 200, "Expected the released height held again")
    }

    func test_release_withLessRoomThan560StopsThereUntilReleasedAgain() {
        var sut = ContentHeight()

        sut.release(measured: 500, limit: 300)
        XCTAssertEqual(sut.value, 300)
        sut.fit(measured: 450, layout: .session)
        XCTAssertEqual(sut.value, 300)

        sut.release(measured: 500)
        XCTAssertEqual(sut.value, 500)
    }

    func test_release_withNoRoomAtAllIs0HighRatherThanLess() {
        var sut = ContentHeight()

        sut.release(measured: 500, limit: -40)

        XCTAssertEqual(sut.value, 0)
    }
}
