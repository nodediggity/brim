import BrimCore
import XCTest

final class CommandInputTests: XCTestCase {
    func test_merging_givesEveryStreamsElementsAndFinishesWithTheLast() async {
        let (log, probe) = (makeEvent(makeSessionStarted("a"), source: .log), makeEvent(makeSessionStarted("b")))

        let inputs = await allElements(
            of: CommandInput.merging(events: [stream([log]), stream([probe])], times: stream([.seconds(1), .seconds(2)])))

        XCTAssertEqual(
            Set(
                inputs.compactMap { input -> Event? in
                    if case .event(let event) = input { event } else { nil }
                }), [log, probe])
        XCTAssertEqual(
            inputs.compactMap { input -> Duration? in
                if case .time(let time) = input { time } else { nil }
            }, [.seconds(1), .seconds(2)])
    }

    private func stream<Element: Sendable>(_ elements: [Element]) -> AsyncStream<Element> {
        AsyncStream { continuation in
            for element in elements { continuation.yield(element) }
            continuation.finish()
        }
    }
}
