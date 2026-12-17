import BrimCore
import Synchronization
import XCTest

final class HostContextSizeReaderTests: XCTestCase {
    func test_read_whenTheModelIsUnavailableGivesNoSizeWithoutReadingIt() async {
        let model = ModelSpy(isAvailable: false, sizes: [4096])

        let size = await model.reader.read()

        XCTAssertNil(size)
        XCTAssertEqual(model.reads, 0)
    }

    func test_read_givesTheFirstSizeAboveZeroAtOnce() async {
        let model = ModelSpy(sizes: [4096])

        let size = await model.reader.read()

        XCTAssertEqual(size, 4096)
        XCTAssertEqual(model.waits, 0)
    }

    func test_read_waitsBetweenReadsWhileTheSizeIsZero() async {
        let model = ModelSpy(sizes: [0, 0, 4096])

        let size = await model.reader.read()

        XCTAssertEqual(size, 4096)
        XCTAssertEqual(model.reads, 3)
        XCTAssertEqual(model.waits, 2)
    }

    func test_read_givesNoSizeAfterTwentyReadsOfZero() async {
        let model = ModelSpy(sizes: Array(repeating: 0, count: 25))

        let size = await model.reader.read()

        XCTAssertNil(size)
        XCTAssertEqual(model.reads, 20)
        XCTAssertEqual(model.waits, 19)
    }

    // MARK: - Helpers

    /// A model whose availability is fixed and whose size reads give `sizes` in turn, counting reads and waits.
    private final class ModelSpy: Sendable {
        private let isAvailable: Bool
        private let state: Mutex<(sizes: [Int], reads: Int, waits: Int)>

        init(isAvailable: Bool = true, sizes: [Int]) {
            self.isAvailable = isAvailable
            state = Mutex((sizes, 0, 0))
        }

        var reads: Int { state.withLock { $0.reads } }
        var waits: Int { state.withLock { $0.waits } }

        var reader: HostContextSizeReader {
            HostContextSizeReader(
                isAvailable: { self.isAvailable },
                size: {
                    self.state.withLock {
                        $0.reads += 1
                        return $0.sizes.removeFirst()
                    }
                },
                wait: { self.state.withLock { $0.waits += 1 } })
        }
    }
}
