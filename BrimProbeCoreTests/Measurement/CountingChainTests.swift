import BrimProbeCore
import Synchronization
import XCTest

@MainActor
final class CountingChainTests: XCTestCase {
    func test_run_runsEachCountInTheOrderAskedOneAtATime() async {
        let sut = makeSUT()
        let record = Mutex<(order: [Int], running: Int, mostAtOnce: Int)>(([], 0, 0))
        var last: Task<Void, Never>?

        for number in 1...5 {
            last = sut.run {
                record.withLock {
                    $0.running += 1
                    $0.mostAtOnce = max($0.mostAtOnce, $0.running)
                }
                await Task.yield()
                record.withLock {
                    $0.order.append(number)
                    $0.running -= 1
                }
            }
        }

        await last?.value
        XCTAssertEqual(record.withLock { $0.order }, [1, 2, 3, 4, 5])
        XCTAssertEqual(record.withLock { $0.mostAtOnce }, 1)
    }

    func test_run_givesATaskThatEndsOnceItsCountAndEveryCountBeforeHaveRun() async {
        let sut = makeSUT()
        let gate = Gate()
        let ran = Mutex<[Int]>([])
        sut.run {
            await gate.wait()
            ran.withLock { $0.append(1) }
        }
        let second = sut.run { ran.withLock { $0.append(2) } }

        gate.open()
        await second.value

        XCTAssertEqual(ran.withLock { $0 }, [1, 2])
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> CountingChain {
        let sut = CountingChain()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
