import BrimCore
import XCTest

final class BuiltAppTests: XCTestCase {
    func test_read_findsAMacAppInItsContentsFolder() throws {
        let files = ["/build/Notes.app/Contents/Info.plist": info(bundleID: "com.example.Notes", platforms: ["MacOSX"])]

        XCTAssertEqual(
            try read("/build/Notes.app", files), BuiltApp(path: "/build/Notes.app", bundleID: "com.example.Notes", platform: .mac))
    }

    func test_read_findsASimulatorAppAtItsTop() throws {
        let files = ["/build/Chat.app/Info.plist": info(bundleID: "com.example.Chat", platforms: ["iPhoneSimulator"])]

        XCTAssertEqual(
            try read("/build/Chat.app", files), BuiltApp(path: "/build/Chat.app", bundleID: "com.example.Chat", platform: .simulator))
    }

    func test_read_goesByWhereTheInfoIsWhenItNamesNoPlatform() throws {
        XCTAssertEqual(try read("/a.app", ["/a.app/Contents/Info.plist": info(bundleID: "com.example.A")]).platform, .mac)
        XCTAssertEqual(try read("/b.app", ["/b.app/Info.plist": info(bundleID: "com.example.B")]).platform, .simulator)
    }

    func test_read_refusesAnAppBuiltForADevice() {
        let files = ["/build/Chat.app/Info.plist": info(bundleID: "com.example.Chat", platforms: ["iPhoneOS"])]

        XCTAssertThrowsError(try read("/build/Chat.app", files)) { error in
            XCTAssertEqual(error as? BuiltApp.Failure, .unsupportedPlatform(path: "/build/Chat.app", platforms: ["iPhoneOS"]))
        }
    }

    func test_read_refusesWhatIsNotAnApp() {
        let notAPlist = Data("not a plist".utf8)
        let cases: [(String, [String: Data])] = [
            ("nothing there", [:]),
            ("no bundle identifier", ["/x.app/Contents/Info.plist": info(bundleID: nil, platforms: ["MacOSX"])]),
            ("not a property list", ["/x.app/Info.plist": notAPlist]),
        ]
        for (name, files) in cases {
            XCTAssertThrowsError(try read("/x.app", files), name) { error in
                XCTAssertEqual(error as? BuiltApp.Failure, .notAnApp(path: "/x.app"), name)
            }
        }
    }

    // MARK: - Helpers

    private func read(_ path: String, _ files: [String: Data]) throws -> BuiltApp {
        try BuiltApp.read(at: path) { files[$0] }
    }

    private func info(bundleID: String?, platforms: [String]? = nil) -> Data {
        var plist: [String: Any] = [:]
        plist["CFBundleIdentifier"] = bundleID
        plist["CFBundleSupportedPlatforms"] = platforms
        return try! PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    }
}
