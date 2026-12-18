import BrimCore
import XCTest

@MainActor
final class LogStreamSourcePredicateTests: XCTestCase {
    func test_setPredicateOverride_whileRunning_restartsEveryStreamWithTheNewPredicate() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource(backoffsReturningAtOnce: .max)
        await startStreaming(sut, updates, udids: ["A", "B"])

        await sut.setPredicateOverride("category == \"x\"")

        await lines.waitUntilEnded([0, 1])
        XCTAssertEqual(lines.opened.count, 4)
        XCTAssertEqual(lines.opened.suffix(2).map(\.udid).sorted(), ["A", "B"])
        XCTAssertEqual(lines.opened.suffix(2).map(\.predicate), ["category == \"x\"", "category == \"x\""])
    }

    func test_setPredicateOverride_startsAWaitingStreamAtOnceWithItsAttemptsFromOne() async {
        let (sut, updates, lines, backoff, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A"])
        lines.finish(stream: 0)
        await backoff.waitUntilRecorded(1)

        await sut.setPredicateOverride("category == \"x\"")
        XCTAssertEqual(lines.opened.count, 2)
        let health = await sut.health
        XCTAssertEqual(health, .running)

        lines.finish(stream: 1)
        await backoff.waitUntilRecorded(2)
        XCTAssertEqual(backoff.recorded, [.seconds(1), .seconds(1)])
    }

    func test_setPredicateOverride_withThePredicateInEffect_changesNothing() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource(backoffsReturningAtOnce: .max)
        await startStreaming(sut, updates, udids: ["A"])

        await sut.setPredicateOverride(nil)
        await sut.setPredicateOverride("  ")
        await sut.setPredicateOverride(LogStreamCommand.defaultPredicate)

        XCTAssertEqual(lines.opened.count, 1)
        XCTAssertEqual(lines.ended, [])
    }

    func test_setPredicateOverride_whileIdle_isUsedOnStart() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource(backoffsReturningAtOnce: .max)

        await sut.setPredicateOverride(" category == \"x\" ")
        let health = await sut.health
        XCTAssertEqual(health, .idle)
        await startStreaming(sut, updates, udids: ["A"])

        XCTAssertEqual(lines.opened.map(\.predicate), ["category == \"x\""])
    }

    func test_setPredicateOverride_backToNone_usesTheDefault() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource(backoffsReturningAtOnce: .max)
        await sut.setPredicateOverride("category == \"x\"")
        await startStreaming(sut, updates, udids: ["A"])

        await sut.setPredicateOverride(nil)

        XCTAssertEqual(lines.opened.count, 2)
        XCTAssertEqual(lines.opened.last?.predicate, LogStreamCommand.defaultPredicate)
    }

}
