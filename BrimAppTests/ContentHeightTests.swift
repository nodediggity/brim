import BrimCore
import CoreGraphics
import Testing

@testable import BrimApp

struct ContentHeightTests {
    @Test("Before the first measurement the content is 300 high") func initial() {
        #expect(ContentHeight().value == 300)
    }

    @Test("The content takes its measured height up to 560") func fitsUpTo560() {
        var sut = ContentHeight()

        sut.fit(measured: 240, layout: .empty)
        #expect(sut.value == 240)

        sut.fit(measured: 900, layout: .overview(chosenTile: nil))
        #expect(sut.value == 560)
    }

    @Test("An update to the same screen grows but never shrinks") func holdsWhileTheSame() {
        var sut = ContentHeight()
        sut.fit(measured: 200, layout: .overview(chosenTile: nil))

        sut.fit(measured: 320, layout: .overview(chosenTile: nil))
        #expect(sut.value == 320)

        sut.fit(measured: 180, layout: .overview(chosenTile: nil))
        #expect(sut.value == 320)
    }

    @Test("A changed screen or Live form takes its height at once, smaller or not") func changedLayout() {
        var sut = ContentHeight()
        sut.fit(measured: 400, layout: .overview(chosenTile: nil))

        sut.fit(measured: 180, layout: .session)
        #expect(sut.value == 180)

        sut.fit(measured: 90, layout: .ended)
        #expect(sut.value == 90)
    }

    @Test("Choosing another tile filter takes its height at once, as a changed form") func filter() {
        var sut = ContentHeight()
        sut.fit(measured: 500, layout: ContentHeight.Layout(.live(.overview(PopoverSamples.overview()), endedToday: nil)))

        sut.fit(measured: 200, layout: ContentHeight.Layout(.live(.overview(PopoverSamples.overview(filter: .critical)), endedToday: nil)))

        #expect(sut.value == 200)
    }

    @Test("Reopening releases the held height") func release() {
        var sut = ContentHeight()
        sut.fit(measured: 400, layout: .overview(chosenTile: nil))
        sut.fit(measured: 200, layout: .overview(chosenTile: nil))

        sut.release(measured: 200)
        #expect(sut.value == 200)

        sut.fit(measured: 150, layout: .overview(chosenTile: nil))
        #expect(sut.value == 200, "Expected the released height held again")
    }

    @Test("Released with less room than 560, the content stops there until released again") func releaseWithLessRoom() {
        var sut = ContentHeight()

        sut.release(measured: 500, limit: 300)
        #expect(sut.value == 300)
        sut.fit(measured: 450, layout: .session)
        #expect(sut.value == 300)

        sut.release(measured: 500)
        #expect(sut.value == 500)
    }

    @Test("With no room at all, the content is 0 high rather than less") func noRoom() {
        var sut = ContentHeight()

        sut.release(measured: 500, limit: -40)

        #expect(sut.value == 0)
    }
}
