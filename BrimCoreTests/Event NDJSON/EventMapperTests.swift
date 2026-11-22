import XCTest
import BrimCore

final class EventMapperTests: XCTestCase {
    func test_map_throwsInvalidUTF8OnBytesThatAreNotUTF8() {
        let line = Data(#"{"v":1,"ts":1,"source":"probe","origin":{"pid":1},"type":"x"#.utf8) + Data([0xFF, 0xFE]) + Data(#""}"#.utf8)

        XCTAssertThrowsError(try EventMapper.map(line)) { error in
            XCTAssertEqual(error as? EventMapper.Error, .invalidUTF8)
        }
    }

    func test_map_throwsMalformedOnInputThatIsNotAJSONObject() {
        for text in ["", "not json", "[1,2]", "42", #""text""#, "null", #"{"v":1"#] {
            XCTAssertThrowsError(try EventMapper.map(Data(text.utf8)), "for \(text)") { error in
                guard case .malformed = error as? EventMapper.Error else {
                    return XCTFail("Expected malformed for \(text), got \(error)")
                }
            }
        }
    }

    func test_map_throwsMalformedNamingTheMissingEnvelopeKey() {
        let expected: [(line: String, detail: String)] = [
            (#"{"ts":1,"source":"probe","origin":{"pid":1},"type":"x"}"#, "missing key 'v'"),
            (#"{"v":1,"source":"probe","origin":{"pid":1},"type":"x"}"#, "missing key 'ts'"),
            (#"{"v":1,"ts":1,"origin":{"pid":1},"type":"x"}"#, "missing key 'source'"),
            (#"{"v":1,"ts":1,"source":"probe","type":"x"}"#, "missing key 'origin'"),
            (#"{"v":1,"ts":1,"source":"probe","origin":{},"type":"x"}"#, "missing key 'pid' at origin"),
            (#"{"v":1,"ts":1,"source":"probe","origin":{"pid":1}}"#, "missing key 'type'"),
        ]

        for (line, detail) in expected {
            XCTAssertThrowsError(try EventMapper.map(Data(line.utf8)), "for \(line)") { error in
                XCTAssertEqual(error as? EventMapper.Error, .malformed(detail), "for \(line)")
            }
        }
    }

    func test_map_throwsUnsupportedVersionOnAnyVersionOtherThanOne() {
        let expected: [(line: String, version: Int)] = [
            (#"{"v":2,"ts":1,"source":"probe","origin":{"pid":1},"type":"x"}"#, 2),
            (#"{"v":2}"#, 2),
            (#"{"v":0,"ts":1,"source":"probe","origin":{"pid":1},"type":"x"}"#, 0),
            (#"{"v":-1,"ts":1,"source":"probe","origin":{"pid":1},"type":"x"}"#, -1),
        ]

        for (line, version) in expected {
            XCTAssertThrowsError(try EventMapper.map(Data(line.utf8)), "for \(line)") { error in
                XCTAssertEqual(error as? EventMapper.Error, .unsupportedVersion(version), "for \(line)")
            }
        }
    }

    func test_map_decodesTheEnvelopeAtVersionOne() throws {
        let line = #"{"v":1,"ts":1760178000123,"source":"probe","origin":{"pid":4242},"type":"x"}"#

        let event = try EventMapper.map(Data(line.utf8))

        XCTAssertEqual(event, Event(version: 1, timestamp: 1_760_178_000_123, source: .probe, origin: .init(pid: 4242), payload: .unknown(type: "x")))
    }
}
