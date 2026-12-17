import Cocoa
import Testing

/// The app ships its icon, compiled from `AppIcon.icon`, where Finder, the Dock and the About window find it.
struct AppIconTests {
    @Test("Brim names its icon and carries it") func shipsItsIcon() throws {
        let info = try #require(Bundle.main.infoDictionary)

        #expect(info["CFBundleIconName"] as? String == "AppIcon")
        let icon = try #require(Bundle.main.url(forResource: "AppIcon", withExtension: "icns"))
        #expect(NSImage(contentsOf: icon)?.representations.isEmpty == false)
    }
}
