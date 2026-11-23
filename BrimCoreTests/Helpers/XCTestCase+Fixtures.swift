import XCTest

extension XCTestCase {
    /// The bytes of `<name>.ndjson` from the test bundle's fixtures.
    func fixture(_ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "ndjson"), "missing fixture \(name)", file: file, line: line)
        return try Data(contentsOf: url)
    }
}
