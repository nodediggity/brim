import BrimProbeCore
import Synchronization
import XCTest

@MainActor
final class CountingChainTests: XCTestCase {
    func test_run_runsEachCountInTheOrderAskedOneAtATime() {
        let sut = makeSUT()
        let record = Mutex<(order: [Int], running: Int, mostAtOnce: Int)>(([], 0, 0))

        for number in 1...5 {
            sut.run {
                record.withLock {
                    $0.running += 1
                    $0.mostAtOnce = max($0.mostAtOnce, $0.running)
                }
                try? await Task.sleep(for: .milliseconds(5))
                record.withLock {
                    $0.order.append(number)
                    $0.running -= 1
                }
            }
        }

        let done = eventually { record.withLock { $0.order.count } == 5 }
        XCTAssertTrue(done)
        XCTAssertEqual(record.withLock { $0.order }, [1, 2, 3, 4, 5])
        XCTAssertEqual(record.withLock { $0.mostAtOnce }, 1)
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> CountingChain {
        let sut = CountingChain()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
