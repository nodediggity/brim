import BrimProbeCore
import XCTest

final class DropOldestBufferTests: XCTestCase {
    func test_append_belowCapacityKeepsEveryElementInOrder() {
        var sut = DropOldestBuffer<Int>(capacity: 3)

        sut.append(1)
        sut.append(2)

        XCTAssertEqual(removeAll(from: &sut), [1, 2])
        XCTAssertEqual(sut.dropped, 0)
    }

    func test_append_whenFullDropsTheOldestAndCountsIt() {
        var sut = DropOldestBuffer<Int>(capacity: 3)

        (1...5).forEach { sut.append($0) }

        XCTAssertEqual(sut.count, 3)
        XCTAssertEqual(sut.dropped, 2)
        XCTAssertEqual(removeAll(from: &sut), [3, 4, 5])
    }

    func test_removeFirst_onAnEmptyBufferGivesNothing() {
        var sut = DropOldestBuffer<Int>(capacity: 2)

        XCTAssertNil(sut.removeFirst())
        XCTAssertTrue(sut.isEmpty)
        XCTAssertNil(sut.first)
    }

    func test_first_isTheOldestWithoutRemovingIt() {
        var sut = DropOldestBuffer<Int>(capacity: 2)
        (1...3).forEach { sut.append($0) }

        XCTAssertEqual(sut.first, 2)
        XCTAssertEqual(sut.count, 2)
    }

    func test_acknowledgeDropped_keepsTheDropsMadeSinceTheReport() {
        var sut = DropOldestBuffer<Int>(capacity: 1)
        (1...4).forEach { sut.append($0) }
        let reported = sut.dropped
        sut.append(5)

        sut.acknowledgeDropped(reported)

        XCTAssertEqual(sut.dropped, 1)
    }

    func test_acknowledgeDropped_neverGoesBelowZero() {
        var sut = DropOldestBuffer<Int>(capacity: 1)
        sut.append(1)
        sut.append(2)

        sut.acknowledgeDropped(5)

        XCTAssertEqual(sut.dropped, 0)
    }

    func test_append_wrapsAroundRepeatedly() {
        var sut = DropOldestBuffer<Int>(capacity: 3)
        var removed: [Int] = []

        for value in 1...10 {
            sut.append(value)
            if value.isMultiple(of: 2) { removed += sut.removeFirst().map { [$0] } ?? [] }
        }

        XCTAssertEqual(removed, [1, 2, 4, 6, 8])
        XCTAssertEqual(removeAll(from: &sut), [9, 10])
        XCTAssertEqual(sut.dropped, 3)
    }

    func test_recordDrop_countsADropMadeElsewhere() {
        var sut = DropOldestBuffer<Int>(capacity: 2)
        sut.append(1)

        sut.recordDrop()

        XCTAssertEqual(sut.dropped, 1)
        XCTAssertEqual(removeAll(from: &sut), [1])
    }

    func test_init_keepsAtLeastOneElement() {
        var sut = DropOldestBuffer<Int>(capacity: 0)

        sut.append(1)
        sut.append(2)

        XCTAssertEqual(sut.capacity, 1)
        XCTAssertEqual(removeAll(from: &sut), [2])
        XCTAssertEqual(sut.dropped, 1)
    }

    // MARK: - Helpers

    private func removeAll(from buffer: inout DropOldestBuffer<Int>) -> [Int] {
        var elements: [Int] = []
        while let element = buffer.removeFirst() { elements.append(element) }
        return elements
    }
}
