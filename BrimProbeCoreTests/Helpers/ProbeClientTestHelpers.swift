import BrimProbeCore
import XCTest

extension XCTestCase {
    /// A client retrying every 10 ms, whose reports carry their drops, tracked for leaks and closed when the test ends.
    @MainActor
    func makeSUT(
        path: String, capacity: Int = ProbeClient.defaultCapacity, backoff: @escaping ProbeClient.Backoff = { _ in .milliseconds(10) },
        statusReport: @escaping ProbeClient.StatusReport = { makeReport(dropped: $0) }, stateHandler: ProbeClient.StateHandler? = nil,
        file: StaticString = #filePath, line: UInt = #line
    ) -> ProbeClient {
        let sut = ProbeClient(path: path, capacity: capacity, backoff: backoff, statusReport: statusReport, stateHandler: stateHandler)
        trackForMemoryLeaks(sut, file: file, line: line)
        addTeardownBlock { [weak sut] in sut?.close() }
        return sut
    }
}
