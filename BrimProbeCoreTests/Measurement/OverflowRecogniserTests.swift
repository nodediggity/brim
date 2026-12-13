import BrimProbeCore
import FoundationModels
import XCTest

final class OverflowRecogniserTests: XCTestCase {
    func test_overflow_ofAContextSizeExceededErrorHasItsCounts() {
        let error = LanguageModelError.contextSizeExceeded(.init(contextSize: 4_096, tokenCount: 4_100, debugDescription: "full"))

        XCTAssertEqual(OverflowRecogniser.overflow(in: error, at: time), OverflowTracker.Overflow(tokenCount: 4_100, contextSize: 4_096, at: time))
    }

    func test_overflow_ofAnExceededContextWindowErrorHasNoCounts() {
        XCTAssertEqual(OverflowRecogniser.overflow(in: earlierErrors.exceededContextWindow, at: time), OverflowTracker.Overflow(at: time))
    }

    func test_overflow_ofOtherFoundationModelsErrorsIsNone() {
        XCTAssertNil(OverflowRecogniser.overflow(in: LanguageModelError.timeout(.init(debugDescription: "slow")), at: time))
        XCTAssertNil(OverflowRecogniser.overflow(in: earlierErrors.guardrailViolation, at: time))
    }

    func test_overflow_ofOtherErrorsIsNone() {
        XCTAssertNil(OverflowRecogniser.overflow(in: CocoaError(.fileNoSuchFile), at: time))
        XCTAssertNil(OverflowRecogniser.overflow(in: NSError(domain: "FoundationModels", code: 1), at: time))
        XCTAssertNil(OverflowRecogniser.overflow(in: URLError(.timedOut), at: time))
    }

    func test_overflow_inAnErrorBoxIsTheErrorsOverflow() {
        let error: any Error = LanguageModelError.contextSizeExceeded(.init(contextSize: 4_096, tokenCount: 4_100, debugDescription: "full"))

        let overflow = withErrorBox(error) { OverflowRecogniser.overflow(inErrorBox: $0, at: time) }

        XCTAssertEqual(overflow, OverflowTracker.Overflow(tokenCount: 4_100, contextSize: 4_096, at: time))
    }

    func test_overflow_inAnErrorBoxOfAnotherErrorIsNone() {
        XCTAssertNil(withErrorBox(CocoaError(.fileNoSuchFile)) { OverflowRecogniser.overflow(inErrorBox: $0, at: time) })
    }

    func test_overflow_readsTheTimeOnlyForAnOverflow() {
        var reads = 0
        func now() -> Date {
            reads += 1
            return time
        }

        _ = OverflowRecogniser.overflow(in: CocoaError(.fileNoSuchFile), at: now())
        _ = withErrorBox(CocoaError(.fileNoSuchFile)) { OverflowRecogniser.overflow(inErrorBox: $0, at: now()) }

        XCTAssertEqual(reads, 0)
    }

    // MARK: - Helpers

    private let time = Date(timeIntervalSince1970: 1_800_000_000)

    /// An `any Error` is one reference to its box, which is what the runtime's throw handler is given.
    private func withErrorBox<T>(_ error: any Error, _ body: (UnsafeMutableRawPointer) -> T) -> T {
        // Coerced so it isn't opened to the error's own type, which has another size.
        let box = unsafeBitCast(error as any Error, to: AnyObject.self)
        return withExtendedLifetime(box) { body(Unmanaged.passUnretained(box).toOpaque()) }
    }

    private var earlierErrors: any EarlierErrors.Type { EarlierError.self }
}

/// The errors Foundation Models threw before `LanguageModelError`, still thrown by apps that catch them.
// Read through this protocol, whose requirements aren't deprecated, so making the deprecated errors doesn't warn.
private protocol EarlierErrors {
    static var exceededContextWindow: any Error { get }
    static var guardrailViolation: any Error { get }
}

private enum EarlierError: EarlierErrors {
    @available(macOS, deprecated: 27.0)
    static var exceededContextWindow: any Error {
        LanguageModelSession.GenerationError.exceededContextWindowSize(.init(debugDescription: "full"))
    }

    @available(macOS, deprecated: 27.0)
    static var guardrailViolation: any Error {
        LanguageModelSession.GenerationError.guardrailViolation(.init(debugDescription: "unsafe"))
    }
}
