import Cocoa
import XCTest

/// What the app's bundle says about it, where Finder, the Dock, notifications and the About window read it.
final class AppBundleTests: XCTestCase {
    func test_bundle_namesBrimAsItsBundleAndOnDisk() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)

        XCTAssertEqual(info["CFBundleName"] as? String, "Brim")
        XCTAssertEqual(Bundle.main.bundleURL.lastPathComponent, "Brim.app")
    }

    func test_bundle_namesItsIconAndCarriesIt() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)

        XCTAssertEqual(info["CFBundleIconName"] as? String, "AppIcon")
        let icon = try XCTUnwrap(Bundle.main.url(forResource: "AppIcon", withExtension: "icns"))
        XCTAssertEqual(NSImage(contentsOf: icon)?.representations.isEmpty, false)
    }
}
