import XCTest

extension XCTestCase {
    /// Waits a little, since a pending retry or a watched socket holds the client until it fires or is cancelled.
    @MainActor
    func trackForMemoryLeaks(_ instance: AnyObject, file: StaticString = #filePath, line: UInt = #line) {
        addTeardownBlock { @MainActor [weak instance] in
            let freed = self.eventually(timeout: .seconds(1)) { instance == nil }
            XCTAssertTrue(freed, "Instance should have been deallocated. Potential memory leak.", file: file, line: line)
        }
    }
}
