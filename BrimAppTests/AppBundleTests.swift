import Cocoa
import Testing

/// What the app's bundle says about it, where Finder, the Dock, notifications and the About window read it.
struct AppBundleTests {
    @Test("Brim is called Brim, as its bundle and on disk") func name() throws {
        let info = try #require(Bundle.main.infoDictionary)

        #expect(info["CFBundleName"] as? String == "Brim")
        #expect(Bundle.main.bundleURL.lastPathComponent == "Brim.app")
    }

    @Test("Brim names its icon and carries it") func shipsItsIcon() throws {
        let info = try #require(Bundle.main.infoDictionary)

        #expect(info["CFBundleIconName"] as? String == "AppIcon")
        let icon = try #require(Bundle.main.url(forResource: "AppIcon", withExtension: "icns"))
        #expect(NSImage(contentsOf: icon)?.representations.isEmpty == false)
    }
}
