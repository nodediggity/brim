import BrimCore
import BrimProbeCore
import XCTest

/// Holds the probe's lines to what Brim reads and writes.
final class ProbeEventEncoderTests: XCTestCase {
    func test_encode_status() throws {
        try assertLine(
            of: .status(.init(state: .degraded, detail: "symbol not found", runtime: "iOS 27.1", dropped: 3)),
            is: .probeStatus(.init(state: .degraded, detail: "symbol not found", runtime: "iOS 27.1", dropped: 3)))
        try assertLine(of: .status(.init(state: .loaded)), is: .probeStatus(.init(state: .loaded)))
        try assertLine(of: .status(.init(state: .hooked)), is: .probeStatus(.init(state: .hooked)))
        try assertLine(of: .status(.init(state: .disabled)), is: .probeStatus(.init(state: .disabled)))
    }

    func test_encode_sessionStarted() throws {
        try assertLine(
            of: .sessionStarted(session: "4242-1", model: "system", contextSize: 4096),
            is: .sessionStarted(.init(session: "4242-1", model: "system", contextSize: 4096)))
        try assertLine(
            of: .sessionStarted(session: "4242-1", model: "system", contextSize: nil),
            is: .sessionStarted(.init(session: "4242-1", model: "system")))
    }

    func test_encode_requestStarted() throws {
        try assertLine(
            of: .requestStarted(session: "4242-1", request: "4242-1-2"),
            is: .requestStarted(.init(session: "4242-1", request: "4242-1-2")))
    }

    func test_encode_contextExceeded() throws {
        try assertLine(
            of: .contextExceeded(session: "4242-1", tokenCount: 4210, contextSize: 4096),
            is: .contextExceeded(.init(session: "4242-1", tokenCount: 4210, contextSize: 4096)))
        try assertLine(
            of: .contextExceeded(session: "4242-1", tokenCount: nil, contextSize: nil),
            is: .contextExceeded(.init(session: "4242-1")))
    }

    func test_encode_requestCompleted() throws {
        try assertLine(
            of: .requestCompleted(
                .init(
                    session: "4242-1", request: "4242-1-2", usage: .init(input: 812, cached: 512, output: 140, total: 952, exactness: .exact),
                    durationMs: 1830.5, contextSize: 4096, text: .init(prompt: "Hi \"there\"\n", response: "Hello", truncated: true))),
            is: .requestCompleted(
                .init(
                    session: "4242-1", request: "4242-1-2", usage: .init(input: 812, cached: 512, output: 140, total: 952, exactness: .exact),
                    timing: .init(durationMs: 1830.5), contextSize: 4096, text: .init(prompt: "Hi \"there\"\n", response: "Hello", truncated: true))))
    }

    func test_encode_requestCompletedWithOnlyWhatsKnown() throws {
        try assertLine(
            of: .requestCompleted(.init(session: "4242-1", request: "4242-1-2", durationMs: 12)),
            is: .requestCompleted(.init(session: "4242-1", request: "4242-1-2", timing: .init(durationMs: 12))))
        try assertLine(
            of: .requestCompleted(
                .init(
                    session: "4242-1", request: "4242-1-2", usage: .init(input: 1, cached: 0, output: 2, total: 3, exactness: .estimated),
                    durationMs: 12, text: .init(prompt: "Hi", response: nil, truncated: false))),
            is: .requestCompleted(
                .init(
                    session: "4242-1", request: "4242-1-2", usage: .init(input: 1, cached: 0, output: 2, total: 3, exactness: .estimated),
                    timing: .init(durationMs: 12), text: .init(prompt: "Hi"))))
    }

    func test_encode_requestCompletedFailed_writingFailedOnlyWhenTrue() throws {
        try assertLine(
            of: .requestCompleted(.init(session: "4242-1", request: "4242-1-2", durationMs: 12, failed: true)),
            is: .requestCompleted(.init(session: "4242-1", request: "4242-1-2", timing: .init(durationMs: 12), failed: true)))
        let succeeded = try ProbeEventEncoder.encode(
            ProbeEvent(time: time, origin: origin, payload: .requestCompleted(.init(session: "4242-1", request: "4242-1-2", durationMs: 12))))
        XCTAssertFalse(String(decoding: succeeded, as: UTF8.self).contains("failed"))
    }

    func test_encode_requestCompletedWithCountedUsage() throws {
        try assertLine(
            of: .requestCompleted(
                .init(
                    session: "4242-1", request: "4242-1-2", usage: .init(input: 300, cached: 0, output: 100, total: 400, exactness: .counted),
                    durationMs: 12)),
            is: .requestCompleted(
                .init(
                    session: "4242-1", request: "4242-1-2", usage: .init(input: 300, cached: 0, output: 100, total: 400, exactness: .counted),
                    timing: .init(durationMs: 12))))
    }

    func test_encode_transcriptMeasured() throws {
        try assertLine(
            of: .transcriptMeasured(session: "4242-1", tokens: 1200, entries: 7),
            is: .transcriptMeasured(.init(session: "4242-1", tokens: 1200, entries: 7, exactness: .counted)))
    }

    func test_encode_setupMeasured() throws {
        try assertLine(
            of: .setupMeasured(.init(session: "4242-1", instructions: 118, toolDefinitions: 240, toolCount: 2, outputFormat: 60)),
            is: .setupMeasured(.init(session: "4242-1", instructions: 118, toolDefinitions: 240, toolCount: 2, outputFormat: 60, exactness: .counted))
        )
        try assertLine(of: .setupMeasured(.init(session: "4242-1")), is: .setupMeasured(.init(session: "4242-1", exactness: .counted)))
    }

    func test_encode_sessionEnded() throws {
        try assertLine(of: .sessionEnded(session: "4242-1"), is: .sessionEnded(.init(session: "4242-1")))
    }

    func test_encode_anOriginWithoutItsSimulatorOrBundle() throws {
        let origin = ProbeEvent.Origin(udid: nil, pid: 7, bundleID: nil, process: "Notes/Beta")

        try assertLine(
            of: .sessionEnded(session: "7-1"), from: origin,
            is: .sessionEnded(.init(session: "7-1")), from: Event.Origin(pid: 7, process: "Notes/Beta"))
    }

    // MARK: - Helpers

    private let time = Date(timeIntervalSince1970: 1_760_178_000.123)
    private let origin = ProbeEvent.Origin(udid: "6D2C-11", pid: 4242, bundleID: "com.example.notes", process: "Notes")
    private let expectedOrigin = Event.Origin(udid: "6D2C-11", pid: 4242, bundleID: "com.example.notes", process: "Notes")

    /// The probe's line is one line, as Brim would write the event, and reads back as it.
    private func assertLine(
        of payload: ProbeEvent.Payload, from origin: ProbeEvent.Origin? = nil, is expected: Event.Payload, from expectedOrigin: Event.Origin? = nil,
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let expected = Event(
            timestamp: time.timeIntervalSince1970 * 1_000, source: .probe, origin: expectedOrigin ?? self.expectedOrigin, payload: expected)

        let encoded = try ProbeEventEncoder.encode(ProbeEvent(time: time, origin: origin ?? self.origin, payload: payload))

        XCTAssertEqual(encoded.last, UInt8(ascii: "\n"), "Expected the line to end with a newline", file: file, line: line)
        let body = encoded.dropLast()
        XCTAssertFalse(body.contains(UInt8(ascii: "\n")), "Expected one line", file: file, line: line)
        XCTAssertEqual(
            String(decoding: body, as: UTF8.self), String(decoding: try EventEncoder.encode(expected), as: UTF8.self), file: file, line: line)
        XCTAssertEqual(try EventMapper.map(Data(body)), expected, file: file, line: line)
    }
}
