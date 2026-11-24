import XCTest
import BrimCore

final class LogTimestampTests: XCTestCase {
    func test_milliseconds_keepsTheFractionAndAppliesTheOffset() throws {
        let milliseconds = try XCTUnwrap(LogTimestamp.milliseconds("2026-10-11 17:44:44.112215+0100"))

        XCTAssertEqual(milliseconds, 1_791_737_084_112.215, accuracy: 0.001)
    }

    func test_milliseconds_acceptsAnyNumberOfFractionDigitsOrNone() {
        XCTAssertEqual(LogTimestamp.milliseconds("2026-10-11 16:44:44+0000"), 1_791_737_084_000)
        XCTAssertEqual(LogTimestamp.milliseconds("2026-10-11 16:44:44.5+0000"), 1_791_737_084_500)
        XCTAssertEqual(LogTimestamp.milliseconds("2026-10-11 16:44:44.123456789+0000") ?? 0, 1_791_737_084_123.456789, accuracy: 0.001)
    }

    func test_milliseconds_appliesANegativeOffset() {
        XCTAssertEqual(LogTimestamp.milliseconds("2026-10-11 17:44:44-0530"), 1_791_760_484_000)
    }

    func test_milliseconds_crossesYearsAndLeapDays() {
        XCTAssertEqual(LogTimestamp.milliseconds("2000-01-01 00:59:59+0100"), 946_684_799_000)
        XCTAssertEqual(LogTimestamp.milliseconds("2028-02-29 12:00:00+0000"), 1_835_438_400_000)
    }

    func test_milliseconds_acceptsALeapSecond() {
        XCTAssertEqual(LogTimestamp.milliseconds("2026-10-11 16:44:60+0000"), 1_791_737_100_000)
    }

    func test_milliseconds_rejectsOtherFormats() {
        let rejected = [
            "",
            "2026-10-11T16:44:44.112215Z",
            "2026-10-11 16:44:44.112215",
            "2026-10-11 16:44:44.112215+01",
            "2026-10-11 16:44:44.112215+01:00",
            "2026-10-11 16:44:44.+0000x",
            "2026-10-11 16:44:44.+0000",
            "2026/10/11 16:44:44+0000",
            "2026-1a-11 16:44:44+0000",
        ]
        for text in rejected {
            XCTAssertNil(LogTimestamp.milliseconds(text), text)
        }
    }

    func test_milliseconds_rejectsFieldsOutOfRange() {
        let rejected = [
            "2026-00-11 16:44:44+0000",
            "2026-13-11 16:44:44+0000",
            "2026-10-00 16:44:44+0000",
            "2026-10-32 16:44:44+0000",
            "2026-10-11 24:44:44+0000",
            "2026-10-11 16:60:44+0000",
            "2026-10-11 16:44:61+0000",
            "2026-10-11 16:44:44+2400",
            "2026-10-11 16:44:44+0060",
            "2026-10-11 16:44:44-9999",
        ]
        for text in rejected {
            XCTAssertNil(LogTimestamp.milliseconds(text), text)
        }
    }
}
