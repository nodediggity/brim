import BrimProbeCore
import Synchronization
import XCTest

final class DeallocationObserverTests: XCTestCase {
    func test_observe_firesWhenAPureSwiftObjectGoes() {
        let calls = Mutex<[String]>([])
        var session: Session? = Session()
        DeallocationObserver.observe(session!) { calls.withLock { $0.append("ended") } }
        XCTAssertEqual(calls.withLock { $0 }, [], "Expected nothing while the object lives")

        session = nil

        XCTAssertNil(session)
        XCTAssertEqual(calls.withLock { $0 }, ["ended"])
    }

    func test_observe_firesEveryObservationOnce() {
        let calls = Mutex<[String]>([])
        var session: Session? = Session()
        DeallocationObserver.observe(session!) { calls.withLock { $0.append("a") } }
        DeallocationObserver.observe(session!) { calls.withLock { $0.append("b") } }
        XCTAssertEqual(calls.withLock { $0 }, [], "Expected nothing while the object lives")

        session = nil

        XCTAssertNil(session)
        XCTAssertEqual(calls.withLock { $0.sorted() }, ["a", "b"])
    }

    func test_observe_waitsForTheLastReference() {
        let calls = Mutex<[String]>([])
        var app: Session? = Session()
        var probe = app
        DeallocationObserver.observe(app!) { calls.withLock { $0.append("ended") } }

        app = nil
        XCTAssertEqual(calls.withLock { $0 }, [], "Expected nothing while another reference holds the object")
        probe = nil

        XCTAssertNil(app ?? probe)
        XCTAssertEqual(calls.withLock { $0 }, ["ended"])
    }

    // MARK: - Helpers

    /// A pure Swift class, as a session is.
    private final class Session {}
}
