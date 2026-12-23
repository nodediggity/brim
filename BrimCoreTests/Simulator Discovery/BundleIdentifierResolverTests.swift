import BrimCore
import Synchronization
import XCTest

final class BundleIdentifierResolverTests: XCTestCase {
    func test_bundleIdentifier_readsTheInfoPlistNextToTheExecutable() throws {
        let root = try makeTemporaryDirectory()
        let executable = try makeApp("Sample.app", in: root, bundleIdentifier: "com.example.Sample")

        XCTAssertEqual(BundleIdentifierResolver().bundleIdentifier(forExecutable: executable), "com.example.Sample")
    }

    func test_bundleIdentifier_readsAnAppExtensionsOwnInfoPlist() throws {
        let root = try makeTemporaryDirectory()
        _ = try makeApp("Sample.app", in: root, bundleIdentifier: "com.example.Sample")
        let executable = try makeApp("Sample.app/PlugIns/Widget.appex", in: root, bundleIdentifier: "com.example.Sample.Widget")

        XCTAssertEqual(BundleIdentifierResolver().bundleIdentifier(forExecutable: executable), "com.example.Sample.Widget")
    }

    func test_bundleIdentifier_readsAMacAppsInfoPlistInItsContents() throws {
        let contents = try makeTemporaryDirectory().appendingPathComponent("Notes.app/Contents")
        try FileManager.default.createDirectory(at: contents.appendingPathComponent("MacOS"), withIntermediateDirectories: true)
        try plistData(["CFBundleIdentifier": "com.example.Notes"]).write(to: contents.appendingPathComponent("Info.plist"))

        XCTAssertEqual(BundleIdentifierResolver().bundleIdentifier(forExecutable: contents.path + "/MacOS/Notes"), "com.example.Notes")
    }

    func test_bundleIdentifier_rejectsPathsOutsideAnAppBundleWithoutReading() {
        let paths = [
            "relative/App.app/App",
            "",
            "/usr/bin/xcrun",
            "/a/../x/App.app/App",
            "/x/App.app/../App.app/App",
            "/x/App.app/Contents/App",
            "/x/App.app/Contents/MacOS/Tools/App",
            "/x/Contents/MacOS/App",
            "/x/App.app/../Contents/MacOS/App",
            "/x/App.app",
            "/x/App.application/App",
        ]
        let reader = ReadCounter()
        let resolver = BundleIdentifierResolver(readFile: reader.read)

        for path in paths {
            XCTAssertNil(resolver.bundleIdentifier(forExecutable: path), path)
        }
        XCTAssertEqual(reader.paths, [])
    }

    func test_bundleIdentifier_isAbsentWithoutAStringBundleIdentifier() throws {
        let root = try makeTemporaryDirectory()
        let plists: [String: Data] = [
            "Missing.app": try plistData(["CFBundleName": "Missing"]),
            "Number.app": try plistData(["CFBundleIdentifier": 1]),
            "Array.app": try plistData(["com.example.Array"]),
            "Garbage.app": Data("not a plist".utf8),
        ]

        for (app, data) in plists {
            let executable = try makeApp(app, in: root, infoPlist: data)
            XCTAssertNil(BundleIdentifierResolver().bundleIdentifier(forExecutable: executable), app)
        }
        XCTAssertNil(BundleIdentifierResolver().bundleIdentifier(forExecutable: root.path + "/NoPlist.app/NoPlist"))
    }

    func test_bundleIdentifier_readsAnyPropertyListFormat() throws {
        let root = try makeTemporaryDirectory()
        let binary = try plistData(["CFBundleIdentifier": "com.example.Binary"], format: .binary)
        let executable = try makeApp("Binary.app", in: root, infoPlist: binary)

        XCTAssertEqual(BundleIdentifierResolver().bundleIdentifier(forExecutable: executable), "com.example.Binary")
    }

    func test_bundleIdentifier_readsAnInfoPlistUpTo1MiBOnly() throws {
        let root = try makeTemporaryDirectory()
        let limit = 1 << 20
        let atLimit = try makeApp("AtLimit.app", in: root, infoPlist: try padded(plistData(["CFBundleIdentifier": "com.example.AtLimit"]), to: limit))
        let overLimit = try makeApp(
            "OverLimit.app", in: root, infoPlist: try padded(plistData(["CFBundleIdentifier": "com.example.OverLimit"]), to: limit + 1))

        XCTAssertEqual(BundleIdentifierResolver().bundleIdentifier(forExecutable: atLimit), "com.example.AtLimit")
        XCTAssertNil(BundleIdentifierResolver().bundleIdentifier(forExecutable: overLimit))
    }

    func test_bundleIdentifier_readsOnlyARegularFile() throws {
        let root = try makeTemporaryDirectory()
        let directoryApp = root.appendingPathComponent("Directory.app")
        try FileManager.default.createDirectory(at: directoryApp.appendingPathComponent("Info.plist"), withIntermediateDirectories: true)
        let pipeApp = root.appendingPathComponent("Pipe.app")
        try FileManager.default.createDirectory(at: pipeApp, withIntermediateDirectories: true)
        XCTAssertEqual(mkfifo(pipeApp.appendingPathComponent("Info.plist").path, 0o600), 0)

        XCTAssertNil(BundleIdentifierResolver().bundleIdentifier(forExecutable: directoryApp.path + "/Directory"))
        XCTAssertNil(BundleIdentifierResolver().bundleIdentifier(forExecutable: pipeApp.path + "/Pipe"))
    }

    func test_bundleIdentifier_readsEachBundleOnceIncludingMisses() {
        let reader = ReadCounter(files: ["/x/Hit.app/Info.plist": try! plistData(["CFBundleIdentifier": "com.example.Hit"])])
        let resolver = BundleIdentifierResolver(readFile: reader.read)

        for _ in 0..<3 {
            XCTAssertEqual(resolver.bundleIdentifier(forExecutable: "/x/Hit.app/Hit"), "com.example.Hit")
            XCTAssertEqual(resolver.bundleIdentifier(forExecutable: "/x/Hit.app/Helper"), "com.example.Hit")
            XCTAssertNil(resolver.bundleIdentifier(forExecutable: "/x/Miss.app/Miss"))
        }
        XCTAssertEqual(reader.paths, ["/x/Hit.app/Info.plist", "/x/Miss.app/Info.plist"])
    }

    func test_bundleIdentifier_startsAfreshOnceItKeeps1024Bundles() {
        let reader = ReadCounter()
        let resolver = BundleIdentifierResolver(readFile: reader.read)
        for index in 0..<1024 {
            _ = resolver.bundleIdentifier(forExecutable: "/x/\(index).app/App")
        }

        _ = resolver.bundleIdentifier(forExecutable: "/x/0.app/App")
        XCTAssertEqual(reader.paths.count, 1024, "kept up to the limit")

        _ = resolver.bundleIdentifier(forExecutable: "/x/1024.app/App")
        _ = resolver.bundleIdentifier(forExecutable: "/x/0.app/App")
        XCTAssertEqual(reader.paths.suffix(2), ["/x/1024.app/Info.plist", "/x/0.app/Info.plist"])
    }

    func test_bundleIdentifier_readsEachBundleOnceFromManyThreads() {
        let reader = ReadCounter(files: ["/x/Hit.app/Info.plist": try! plistData(["CFBundleIdentifier": "com.example.Hit"])])
        let resolver = BundleIdentifierResolver(readFile: reader.read)
        let results = Mutex<[String?]>([])

        DispatchQueue.concurrentPerform(iterations: 200) { _ in
            let identifier = resolver.bundleIdentifier(forExecutable: "/x/Hit.app/Hit")
            results.withLock { $0.append(identifier) }
        }

        XCTAssertEqual(results.withLock { $0 }, Array(repeating: "com.example.Hit", count: 200))
        XCTAssertEqual(reader.paths, ["/x/Hit.app/Info.plist"])
    }

    // MARK: - Helpers

    private final class ReadCounter: Sendable {
        private let files: [String: Data]
        private let reads = Mutex<[String]>([])

        init(files: [String: Data] = [:]) {
            self.files = files
        }

        var paths: [String] { reads.withLock { $0 } }

        func read(_ path: String) -> Data? {
            reads.withLock { $0.append(path) }
            return files[path]
        }
    }

    /// Makes `<bundle>/Info.plist` and returns the path of the executable inside it.
    private func makeApp(_ bundle: String, in root: URL, bundleIdentifier: String) throws -> String {
        try makeApp(bundle, in: root, infoPlist: plistData(["CFBundleIdentifier": bundleIdentifier]))
    }

    private func makeApp(_ bundle: String, in root: URL, infoPlist: Data) throws -> String {
        let directory = root.appendingPathComponent(bundle)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try infoPlist.write(to: directory.appendingPathComponent("Info.plist"))
        return directory.appendingPathComponent(directory.deletingPathExtension().lastPathComponent).path
    }

    /// An XML plist grown to exactly `size` bytes with trailing whitespace, which the parser ignores.
    private func padded(_ data: Data, to size: Int) -> Data {
        data + Data(repeating: UInt8(ascii: " "), count: size - data.count)
    }
}
