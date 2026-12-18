import BrimCore
import XCTest

extension XCTestCase {
    /// The bytes of `<name>.<type>` from the test bundle's fixtures.
    func fixture(_ name: String, type: String = "ndjson", file: StaticString = #filePath, line: UInt = #line) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: type), "missing fixture \(name)", file: file, line: line)
        return try Data(contentsOf: url)
    }

    /// The events of `<name>.ndjson`, one a line; a line that doesn't decode throws.
    func fixtureEvents(_ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> [Event] {
        try fixture(name, file: file, line: line).split(separator: UInt8(ascii: "\n")).map { try EventMapper.map(Data($0)) }
    }
}
