@testable import BrimApp
import CoreGraphics
import Testing

struct ContentHeightTests {
    @Test("Before the first measurement the content is 300 high") func initial() {
        #expect(ContentHeight().value == 300)
    }

    @Test("The content takes its measured height up to 560") func fitsUpTo560() {
        var sut = ContentHeight()

        sut.fit(measured: 240, layout: .empty)
        #expect(sut.value == 240)

        sut.fit(measured: 900, layout: .overview)
        #expect(sut.value == 560)
    }

    @Test("An update to the same screen grows but never shrinks") func holdsWhileTheSame() {
        var sut = ContentHeight()
        sut.fit(measured: 200, layout: .overview)

        sut.fit(measured: 320, layout: .overview)
        #expect(sut.value == 320)

        sut.fit(measured: 180, layout: .overview)
        #expect(sut.value == 320)
    }

    @Test("A changed screen or Live form takes its height at once, smaller or not") func changedLayout() {
        var sut = ContentHeight()
        sut.fit(measured: 400, layout: .overview)

        sut.fit(measured: 180, layout: .focus)
        #expect(sut.value == 180)

        sut.fit(measured: 90, layout: .ended)
        #expect(sut.value == 90)
    }

    @Test("Reopening releases the held height") func release() {
        var sut = ContentHeight()
        sut.fit(measured: 400, layout: .overview)
        sut.fit(measured: 200, layout: .overview)

        sut.release(measured: 200)
        #expect(sut.value == 200)

        sut.fit(measured: 150, layout: .overview)
        #expect(sut.value == 200, "Expected the released height held again")
    }
}
