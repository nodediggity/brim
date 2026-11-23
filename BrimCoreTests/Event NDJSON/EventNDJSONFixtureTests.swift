import XCTest
import BrimCore

/// Real captures from the sample app, recorded by the POC's probe on iOS 27.1.
final class EventNDJSONFixtureTests: XCTestCase {
    func test_probeCaptures_decodeWithoutErrorsAndEncodeBackToTheSameBytes() throws {
        for name in ["probe-ios27.1-multi-turn", "probe-ios27.1-overflow"] {
            let ndjson = try fixture(name)

            let decoded = EventStreamMapper.map(ndjson)

            XCTAssertEqual(decoded.errors, [], "for \(name)")
            XCTAssertFalse(decoded.events.isEmpty, "for \(name)")
            XCTAssertEqual(
                String(decoding: try EventEncoder.encode(decoded.events), as: UTF8.self),
                String(decoding: ndjson, as: UTF8.self),
                "for \(name)")
        }
    }
}
