import BrimCore
import XCTest

@MainActor
final class ProbeServerListeningTests: XCTestCase {
    func test_init_isAnIdleProbeSourceNotYetListening() async throws {
        let (sut, path) = try makeProbeServer()

        XCTAssertEqual(sut.kind, .probe)
        await assertHealth(sut, .idle)
        XCTAssertFalse(acceptsConnections(at: path))
    }

    func test_start_listensInAPrivateDirectoryOnASocketOnlyTheUserCanUse() async throws {
        let (sut, path) = try makeProbeServer()

        await sut.start()

        await assertHealth(sut, .running)
        XCTAssertTrue(acceptsConnections(at: path))
        XCTAssertEqual(try permissions(of: (path as NSString).deletingLastPathComponent), 0o700)
        XCTAssertEqual(try permissions(of: path), 0o600)
    }

    func test_start_makesAnExistingDirectoryPrivate() async throws {
        let (sut, path) = try makeProbeServer()
        let directory = (path as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])

        await sut.start()

        XCTAssertEqual(try permissions(of: directory), 0o700)
    }

    func test_start_failsWhenThePathIsLongerThanASocketAllows() async throws {
        let path = try makeSocketDirectory().appending(path: String(repeating: "a", count: 90) + "/probe.sock").path
        let sut = ProbeServer(path: path)
        trackServerForMemoryLeaks(sut)

        await sut.start()

        await assertHealth(sut, .failed(.socketPathTooLong(path: path, limit: 103)))
    }

    func test_start_failsWhenItCannotMakeTheDirectory() async throws {
        let parent = try makeSocketDirectory().appending(path: "Brim")
        try Data().write(to: parent)
        let sut = ProbeServer(path: parent.appending(path: "probe.sock").path)
        trackServerForMemoryLeaks(sut)

        await sut.start()

        guard case .failed(.socketDirectoryNotCreated(let directory, let reason)) = await sut.health else {
            return XCTFail("Expected the directory to fail, got \(await sut.health)")
        }
        XCTAssertEqual(directory, parent.path)
        XCTAssertFalse(reason.isEmpty)
    }

    func test_start_failsAndLeavesAnotherServerListeningOnThePath() async throws {
        let (first, path) = try makeProbeServer()
        await first.start()
        let second = ProbeServer(path: path)
        trackServerForMemoryLeaks(second)

        await second.start()

        await assertHealth(second, .failed(.anotherBrimListening(path: path)))
        await assertHealth(first, .running)
        XCTAssertTrue(acceptsConnections(at: path))
    }

    func test_start_replacesASocketLeftAtThePath() async throws {
        let (sut, path) = try makeProbeServer()
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try leaveSocket(at: path)

        await sut.start()

        await assertHealth(sut, .running)
        XCTAssertTrue(acceptsConnections(at: path))
    }

    func test_start_failsAndKeepsAFileThatIsNotASocket() async throws {
        let (sut, path) = try makeProbeServer()
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try Data("notes".utf8).write(to: URL(fileURLWithPath: path))

        await sut.start()

        await assertHealth(sut, .failed(.socketPathTaken(path: path)))
        XCTAssertEqual(try String(contentsOfFile: path, encoding: .utf8), "notes")
    }

    func test_start_leavesADirectoryItDoesNotOwnAsItIs() async throws {
        let directory = try makeSocketDirectory().appending(path: "dev").path
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        let sut = ProbeServer(path: directory + "/probe.sock", ownsDirectory: false)
        trackServerForMemoryLeaks(sut)

        await sut.start()

        await assertHealth(sut, .running)
        XCTAssertEqual(try permissions(of: directory), 0o755)
    }

    func test_start_makesPrivateADirectoryItCreates() async throws {
        let directory = try makeSocketDirectory().appending(path: "dev").path
        let sut = ProbeServer(path: directory + "/probe.sock", ownsDirectory: false)
        trackServerForMemoryLeaks(sut)

        await sut.start()

        await assertHealth(sut, .running)
        XCTAssertEqual(try permissions(of: directory), 0o700)
    }

    func test_stop_removesTheSocketAndGoesIdle() async throws {
        let (sut, path) = try makeProbeServer()
        await sut.start()

        await sut.stop()

        await assertHealth(sut, .idle)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
        XCTAssertFalse(acceptsConnections(at: path))
    }

    func test_stopNow_removesTheSocketBeforeReturning() async throws {
        let (sut, path) = try await makeListeningProbeServer()

        sut.stopNow()

        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
        XCTAssertFalse(acceptsConnections(at: path))
        await assertHealth(sut, .idle)
    }

    func test_start_afterAFailure_listensOnceThePathIsFree() async throws {
        let (first, path) = try makeProbeServer()
        await first.start()
        let second = ProbeServer(path: path)
        trackServerForMemoryLeaks(second)
        await second.start()
        await assertHealth(second, .failed(.anotherBrimListening(path: path)))

        await first.stop()
        await second.start()

        await assertHealth(second, .running)
        XCTAssertTrue(acceptsConnections(at: path))
    }

    func test_start_whenListening_listensAgain() async throws {
        let (sut, path) = try makeProbeServer()
        await sut.start()

        await sut.start()

        await assertHealth(sut, .running)
        XCTAssertTrue(acceptsConnections(at: path))
    }

    func test_deinit_removesTheSocket() async throws {
        let path = try makeSocketDirectory().appending(path: "Brim/probe.sock").path
        var sut: ProbeServer? = ProbeServer(path: path)
        await sut?.start()
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))

        sut = nil

        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
    }

    func test_healthUpdates_publishEachChangeOnce() async throws {
        let healthUpdates: AsyncStream<SourceHealth>
        do {
            let (sut, _) = try makeProbeServer()
            healthUpdates = sut.healthUpdates

            await sut.start()
            await sut.start()
            await sut.stop()
        }

        let updates = await allElements(of: healthUpdates)
        XCTAssertEqual(updates, [.running, .idle], "Expected every update, the stream finishing as the server goes")
    }
}
