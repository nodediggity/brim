import BrimProbeCore
import XCTest

final class GoldenEventFileTests: XCTestCase {
    func test_decode_readsEachEventAsTheProbeWritesIt() throws {
        let events = everyKindOfEvent()

        let decoded = try GoldenEventFile.decode(events.reduce(into: Data()) { $0.append(try ProbeEventEncoder.encode($1)) })

        XCTAssertEqual(decoded, events)
    }

    func test_decode_namesTheLineItCantRead() throws {
        let started = String(decoding: try ProbeEventEncoder.encode(everyKindOfEvent()[2]), as: UTF8.self)
        let data =
            try ProbeEventEncoder.encode(everyKindOfEvent()[0])
            + Data(started.replacingOccurrences(of: "session.started", with: "session.paused").utf8)

        XCTAssertThrowsError(try GoldenEventFile.decode(data)) { error in
            XCTAssertTrue("\(error)".hasPrefix("line 2: "), "\(error)")
        }
    }

    func test_write_writesWhatReadReads() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("golden-\(UUID().uuidString).ndjson")
        defer { try? FileManager.default.removeItem(at: url) }

        try GoldenEventFile.write(everyKindOfEvent(), to: url)

        XCTAssertEqual(try GoldenEventFile.read(url), everyKindOfEvent())
    }

    // MARK: - Helpers

    private func everyKindOfEvent() -> [ProbeEvent] {
        let origin = ProbeEvent.Origin(udid: "6D2C-11", pid: 4242, bundleID: "sh.brim.BrimDemo", process: "BrimDemo")
        let bare = ProbeEvent.Origin(udid: nil, pid: 4242, bundleID: nil, process: "BrimDemo")
        let payloads: [ProbeEvent.Payload] = [
            .status(.init(state: .hooked, detail: "symbols found", runtime: "iOS 27.1", dropped: 2)),
            .status(.init(state: .loaded)),
            .sessionStarted(session: "4242-1", model: "system", contextSize: 4_096),
            .sessionStarted(session: "4242-2", model: "system", contextSize: nil),
            .setupMeasured(.init(session: "4242-1", instructions: 67, toolDefinitions: 120, toolCount: 2, outputFormat: 40)),
            .setupMeasured(.init(session: "4242-2")),
            .requestStarted(session: "4242-1", request: "4242-1-1"),
            .contextExceeded(session: "4242-1", tokenCount: 4_099, contextSize: 4_096),
            .contextExceeded(session: "4242-1", tokenCount: nil, contextSize: nil),
            .requestCompleted(
                .init(
                    session: "4242-1", request: "4242-1-1",
                    usage: .init(input: 89, cached: 12, output: 39, total: 128, exactness: .estimated),
                    durationMs: 1_234.5, contextSize: 4_096,
                    text: .init(prompt: "Hi", response: "Hello", truncated: true))),
            .requestCompleted(
                .init(session: "4242-1", request: "4242-1-2", durationMs: 2, text: .init(prompt: nil, response: nil, truncated: false))),
            .transcriptMeasured(session: "4242-1", tokens: 300, entries: 5),
            .sessionEnded(session: "4242-1"),
        ]
        return payloads.enumerated().map { n, payload in
            ProbeEvent(time: Date(timeIntervalSince1970: 1_760_178_000 + Double(n)), origin: n.isMultiple(of: 2) ? origin : bare, payload: payload)
        }
    }
}
