import BrimCore
import XCTest

final class FoundationModelsLogParserSignpostTests: XCTestCase {
    func test_promptCompletion_beginsAndEndsARequestTimedWithoutUsage() {
        var sut = makeLogParser()
        sut.hostContextSize = 4096

        let started = sut.parse(line: signpostLine("begin", message: "SessionID=S RequestID=R", at: 0))
        let completed = sut.parse(line: signpostLine("end", message: "SessionID=S RequestID=R", at: 850))

        XCTAssertEqual(started.map(\.payload), [makeRequestStarted("S", "R")])
        XCTAssertEqual(completed.map(\.payload), [makeRequestCompleted("S", "R", timing: Event.RequestTiming(durationMs: 850), contextSize: 4096)])
        XCTAssertEqual(completed.map(\.timestamp), [logBaseTime + 850])
    }

    func test_promptCompletion_endWithoutABeginHasNoTiming() {
        var sut = makeLogParser()

        XCTAssertEqual(sut.parse(line: signpostLine("end", message: "SessionID=S RequestID=R")).map(\.payload), [makeRequestCompleted("S", "R")])
    }

    func test_promptCompletion_isTimedPerProcess() {
        var sut = makeLogParser()

        _ = sut.parse(line: signpostLine("begin", pid: 1, at: 0))
        _ = sut.parse(line: signpostLine("begin", pid: 2, at: 400))

        XCTAssertEqual(completedRequests(sut.parse(line: signpostLine("end", pid: 1, at: 1000))).map(\.timing?.durationMs), [1000])
        XCTAssertEqual(completedRequests(sut.parse(line: signpostLine("end", pid: 2, at: 1000))).map(\.timing?.durationMs), [600])
    }

    func test_promptCompletion_readsTheIDsInAnyOrderAmongOtherFields() {
        var sut = makeLogParser()

        XCTAssertEqual(
            sut.parse(line: signpostLine("begin", message: "Extra=1 RequestID=R SessionID=S")).map(\.payload),
            [makeRequestStarted("S", "R")])
    }

    func test_promptCompletion_withoutBothIDsGivesNothing() {
        var sut = makeLogParser()

        for message in ["SessionID=S", "RequestID=R", "SessionID= RequestID=R", "SessionID=S RequestID", ""] {
            XCTAssertEqual(sut.parse(line: signpostLine("begin", message: message)), [], message)
        }
    }

    func test_promptCompletion_ofAnotherTypeGivesNothing() {
        var sut = makeLogParser()

        XCTAssertEqual(sut.parse(line: signpostLine("event")), [])
        XCTAssertEqual(sut.parse(line: signpostLine(nil)), [])
    }
}
