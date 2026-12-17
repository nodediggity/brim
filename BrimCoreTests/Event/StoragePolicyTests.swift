import BrimCore
import XCTest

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

    func test_storable_removesCapturedTextAndNothingElseWhenCaptureIsOff() {
        let origin = Event.Origin(udid: "8A1F0C3E-0000-4000-8000-000000000001", pid: 4242, bundleID: "com.example.Sample", process: "SignalSample")
        let texts: [Event.RequestText] = [
            .init(prompt: "Hi", response: "Hello", truncated: true),
            .init(prompt: "Hi"),
            .init(response: "Hello"),
            .init(truncated: true),
        ]

        for text in texts {
            let event = makeEvent(.requestCompleted(completedWith(text: text)), origin: origin)

            XCTAssertEqual(
                StoragePolicy(captureText: false).storable(event), makeEvent(.requestCompleted(completedWith(text: nil)), origin: origin), "\(text)")
        }
    }

    func test_storable_keepsCapturedTextWhenCaptureIsOn() {
        let event = makeEvent(.requestCompleted(completedWith(text: .init(prompt: "Hi", response: "Hello"))))

        XCTAssertEqual(StoragePolicy(captureText: true).storable(event), event)
    }

    func test_init_leavesCaptureOffByDefault() {
        XCTAssertFalse(StoragePolicy().captureText)
    }

    // MARK: - Helpers

    private func completedWith(text: Event.RequestText?) -> Event.RequestCompleted {
        .init(
            session: "4242-1",
            request: "4242-1-3",
            usage: .init(input: 812, cached: 512, output: 140, total: 952, exactness: .exact),
            timing: .init(durationMs: 1830, ttftMs: 420),
            contextSize: 4096,
            text: text)
    }
}
