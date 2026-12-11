import XCTest

extension XCTestCase {
    /// Waits up to a second, since a pending retry holds a client until it fires.
    @MainActor
    func trackForMemoryLeaks(_ instance: AnyObject, file: StaticString = #filePath, line: UInt = #line) {
        addTeardownBlock { @MainActor [weak instance] in
            let freed = self.eventually(timeout: .seconds(1)) { instance == nil }
            XCTAssertTrue(freed, "Instance should have been deallocated. Potential memory leak.", file: file, line: line)
        }
    }
}
