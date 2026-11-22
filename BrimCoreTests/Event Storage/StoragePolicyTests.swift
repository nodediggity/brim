import XCTest
import BrimCore

final class StoragePolicyTests: XCTestCase {
    func test_storable_dropsUnknownTypesWhateverTheCaptureSetting() {
        let event = makeEvent(.unknown(type: "session.paused"))

        for captureText in [false, true] {
            XCTAssertNil(StoragePolicy(captureText: captureText).storable(event), "captureText: \(captureText)")
        }
    }

    func test_storable_keepsKnownTypesWithoutTextUnchangedWhateverTheCaptureSetting() {
        let payloads: [Event.Payload] = [
            .sessionStarted(.init(session: "4242-1", model: "system", contextSize: 4096)),
            .sessionEnded(.init(session: "4242-1")),
            .requestStarted(.init(session: "4242-1", request: "4242-1-3")),
            .requestCompleted(.init(session: "4242-1", request: "4242-1-3", usage: .init(input: 812, output: 140, exactness: .exact))),
            .transcriptMeasured(.init(session: "4242-1", tokens: 1234, exactness: .counted)),
            .setupMeasured(.init(session: "4242-1", instructions: 412, exactness: .counted)),
            .contextExceeded(.init(tokenCount: 4102, contextSize: 4096)),
            .probeStatus(.init(state: .hooked)),
        ]

        for captureText in [false, true] {
            for payload in payloads {
                let event = makeEvent(payload)

                XCTAssertEqual(StoragePolicy(captureText: captureText).storable(event), event, "\(payload.type), captureText: \(captureText)")
            }
        }
    }
}
