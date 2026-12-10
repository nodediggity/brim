@testable import BrimApp
import AppKit
import Testing

@MainActor
struct PopoverStyleTests {
    @Test("A fill resolves in the popover's vibrant appearances as in their plain ones, so cards and tracks show there as in a window")
    func fillsIgnoreVibrancy() throws {
        for (vibrant, plain) in [(NSAppearance.Name.vibrantDark, NSAppearance.Name.darkAqua), (.vibrantLight, .aqua)] {
            for fill in [NSColor.quaternaryFill(0.5), .secondaryFill(0.3)] {
                #expect(try components(of: fill, in: vibrant) == components(of: fill, in: plain))
            }
        }
    }

    private func components(of color: NSColor, in name: NSAppearance.Name) throws -> [CGFloat] {
        var resolved: NSColor?
        try #require(NSAppearance(named: name)).performAsCurrentDrawingAppearance { resolved = color.usingColorSpace(.sRGB) }
        let sRGB = try #require(resolved)
        return [sRGB.redComponent, sRGB.greenComponent, sRGB.blueComponent, sRGB.alphaComponent]
    }
}
