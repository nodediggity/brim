import BrimCore
import Cocoa

@testable import BrimApp

/// Frames a view's picture for the docs: on a soft backdrop, with rounded corners and a shadow, and for the popover,
/// hanging from a menu bar.
@MainActor
enum DocFrame {
    static let margin: CGFloat = 48
    static let cornerRadius: CGFloat = 12

    /// `content` on the backdrop.
    static func panel(_ content: NSImage, in appearance: NSAppearance) -> Data {
        let size = NSSize(width: content.size.width + margin * 2, height: content.size.height + margin * 2)
        return render(size: size, in: appearance) { bounds in
            drawBackdrop(in: bounds, appearance: appearance)
            drawPanel(content, at: NSPoint(x: margin, y: margin), appearance: appearance)
        }
    }

    /// `panel` hanging below `glyph` in a menu bar across the top.
    static func hero(panel: NSImage, glyph: NSImage, in appearance: NSAppearance) -> Data {
        let barHeight: CGFloat = 26
        let width = panel.size.width + margin * 2
        let size = NSSize(width: width, height: barHeight + 8 + panel.size.height + margin)
        return render(size: size, in: appearance) { bounds in
            drawBackdrop(in: bounds, appearance: appearance)
            let bar = NSRect(x: 0, y: bounds.maxY - barHeight, width: bounds.width, height: barHeight)
            NSColor(white: appearance.isDark ? 0 : 1, alpha: appearance.isDark ? 0.32 : 0.5).setFill()
            bar.fill()

            let tint = appearance.isDark ? NSColor(white: 1, alpha: 0.92) : NSColor(white: 0, alpha: 0.85)
            var x = bar.maxX - 14
            x = drawText("Fri Dec 19  9:41 AM", color: tint, rightEdge: x, in: bar) - 16
            for symbol in ["battery.75percent", "wifi"] {
                x = drawSymbol(symbol, color: tint, rightEdge: x, in: bar) - 16
            }
            let slot = NSRect(x: x - glyph.size.width, y: bar.minY, width: glyph.size.width, height: bar.height)
            NSColor(white: appearance.isDark ? 1 : 0, alpha: 0.12).setFill()
            NSBezierPath(roundedRect: slot.insetBy(dx: -6, dy: 2), xRadius: 5, yRadius: 5).fill()
            let glyphRect = drawGlyph(glyph, centeredIn: slot, appearance: appearance)

            let panelX = min(max(glyphRect.midX - panel.size.width / 2, margin / 2), bounds.width - panel.size.width - margin / 2)
            drawPanel(panel, at: NSPoint(x: panelX, y: bar.minY - 8 - panel.size.height), appearance: appearance)
        }
    }

    /// `content` in a window whose title bar shows `title`, `subtitle` and the toolbar's `items`, on the backdrop.
    static func window(title: String, subtitle: String, items: [NSImage], content: NSImage, in appearance: NSAppearance) -> Data {
        let barHeight: CGFloat = 52
        let window = NSImage(size: NSSize(width: content.size.width, height: content.size.height + barHeight), flipped: false) { bounds in
            NSColor.windowBackgroundColor.setFill()
            bounds.fill()
            let bar = NSRect(x: 0, y: bounds.maxY - barHeight, width: bounds.width, height: barHeight)
            NSColor(white: appearance.isDark ? 1 : 0, alpha: 0.03).setFill()
            bar.fill()
            NSColor.separatorColor.setFill()
            NSRect(x: 0, y: bar.minY, width: bounds.width, height: 0.5).fill()

            let lights = [
                NSColor(srgbRed: 1, green: 0.37, blue: 0.34, alpha: 1), NSColor(srgbRed: 1, green: 0.74, blue: 0.18, alpha: 1),
                NSColor(srgbRed: 0.16, green: 0.78, blue: 0.25, alpha: 1),
            ]
            for (index, color) in lights.enumerated() {
                color.setFill()
                NSBezierPath(ovalIn: NSRect(x: 20 + CGFloat(index) * 20, y: bar.midY - 6, width: 12, height: 12)).fill()
            }

            let titleAttributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13, weight: .bold), .foregroundColor: NSColor.labelColor,
            ]
            let subtitleAttributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor,
            ]
            if subtitle.isEmpty {
                let size = title.size(withAttributes: titleAttributes)
                title.draw(at: NSPoint(x: 96, y: bar.midY - size.height / 2), withAttributes: titleAttributes)
            } else {
                title.draw(at: NSPoint(x: 96, y: bar.midY), withAttributes: titleAttributes)
                subtitle.draw(at: NSPoint(x: 96, y: bar.midY - 15), withAttributes: subtitleAttributes)
            }

            var x = bar.maxX - 16
            for item in items.reversed() {
                item.draw(in: NSRect(x: x - item.size.width, y: bar.midY - item.size.height / 2, width: item.size.width, height: item.size.height))
                x -= item.size.width + 10
            }
            content.draw(in: NSRect(origin: .zero, size: content.size))
            return true
        }
        return panel(window, in: appearance)
    }

    /// The site's link preview: the name and the promise beside the top of `panel`, which runs off the bottom edge.
    static func linkPreview(panel: NSImage, in appearance: NSAppearance) -> Data {
        render(size: NSSize(width: 1200, height: 630), in: appearance) { bounds in
            drawBackdrop(in: bounds, appearance: appearance)
            let ink = NSColor(srgbRed: 0.07, green: 0.07, blue: 0.09, alpha: 1)
            let left: CGFloat = 80

            let logo = NSRect(x: left, y: bounds.maxY - 128, width: 48, height: 48)
            ink.setStroke()
            let frame = NSBezierPath(roundedRect: logo.insetBy(dx: 2.4, dy: 2.4), xRadius: 11, yRadius: 11)
            frame.lineWidth = 4.8
            frame.stroke()
            NSColor(srgbRed: 0.23, green: 0.36, blue: 0.86, alpha: 1).setFill()
            NSBezierPath(roundedRect: NSRect(x: logo.minX + 13, y: logo.minY + 13, width: 22, height: 13), xRadius: 3.6, yRadius: 3.6).fill()
            "Brim".draw(
                at: NSPoint(x: logo.maxX + 16, y: logo.minY + 1),
                withAttributes: [.font: NSFont.systemFont(ofSize: 38, weight: .bold), .foregroundColor: ink])

            let grey = NSColor(srgbRed: 0.53, green: 0.56, blue: 0.62, alpha: 1)
            let headline = NSFont.systemFont(ofSize: 58, weight: .heavy)
            "Your context window,".draw(at: NSPoint(x: left, y: 360), withAttributes: [.font: headline, .foregroundColor: ink])
            "at a glance.".draw(at: NSPoint(x: left, y: 292), withAttributes: [.font: headline, .foregroundColor: grey])
            let body: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 25), .foregroundColor: NSColor(srgbRed: 0.23, green: 0.25, blue: 0.28, alpha: 1),
            ]
            "A menu bar meter for your on-device model's".draw(at: NSPoint(x: left, y: 220), withAttributes: body)
            "4,096-token context window.".draw(at: NSPoint(x: left, y: 186), withAttributes: body)
            "brim.bar".draw(
                at: NSPoint(x: left, y: 72),
                withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: 22, weight: .medium), .foregroundColor: ink])

            drawPanel(panel, at: NSPoint(x: bounds.maxX - 80 - panel.size.width, y: bounds.maxY - 64 - panel.size.height), appearance: appearance)
        }
    }

    /// `glyph` in a piece of menu bar, as the usage guide's table shows it.
    static func glyph(_ glyph: NSImage, in appearance: NSAppearance) -> Data {
        let size = NSSize(width: ceil(glyph.size.width) + 20, height: 26)
        return render(size: size, in: appearance) { bounds in
            let path = NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6)
            (appearance.isDark
                ? NSColor(srgbRed: 0.13, green: 0.13, blue: 0.16, alpha: 1) : NSColor(srgbRed: 0.93, green: 0.93, blue: 0.95, alpha: 1))
                .setFill()
            path.fill()
            drawGlyph(glyph, centeredIn: bounds, appearance: appearance)
        }
    }

    // MARK: - Drawing

    @discardableResult
    private static func drawGlyph(_ glyph: NSImage, centeredIn rect: NSRect, appearance: NSAppearance) -> NSRect {
        let shown = glyph.isTemplate ? glyph.tinted(MenuBarGlyphPalette(isTemplate: false, appearance: appearance).color(for: .neutral)) : glyph
        let frame = NSRect(
            x: rect.midX - shown.size.width / 2, y: rect.midY - shown.size.height / 2, width: shown.size.width, height: shown.size.height)
        shown.draw(in: frame)
        return frame
    }

    private static func render(size: NSSize, in appearance: NSAppearance, _ draw: (NSRect) -> Void) -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        appearance.performAsCurrentDrawingAppearance { draw(NSRect(origin: .zero, size: size)) }
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    private static func drawBackdrop(in bounds: NSRect, appearance: NSAppearance) {
        let colors: [NSColor] =
            appearance.isDark
            ? [NSColor(srgbRed: 0.07, green: 0.09, blue: 0.17, alpha: 1), NSColor(srgbRed: 0.17, green: 0.10, blue: 0.21, alpha: 1)]
            : [NSColor(srgbRed: 0.80, green: 0.86, blue: 0.95, alpha: 1), NSColor(srgbRed: 0.95, green: 0.86, blue: 0.89, alpha: 1)]
        NSGradient(colors: colors)!.draw(in: bounds, angle: -35)
        let glow = NSColor(white: 1, alpha: appearance.isDark ? 0.06 : 0.35)
        NSGradient(colors: [glow, glow.withAlphaComponent(0)])!
            .draw(in: NSBezierPath(rect: bounds), relativeCenterPosition: NSPoint(x: 0, y: 0.3))
    }

    private static func drawPanel(_ content: NSImage, at origin: NSPoint, appearance: NSAppearance) {
        let rect = NSRect(origin: origin, size: content.size)
        let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(white: 0, alpha: appearance.isDark ? 0.55 : 0.22)
        shadow.shadowBlurRadius = 28
        shadow.shadowOffset = NSSize(width: 0, height: -10)
        shadow.set()
        NSColor.windowBackgroundColor.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        content.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()

        NSColor(white: appearance.isDark ? 1 : 0, alpha: appearance.isDark ? 0.16 : 0.1).setStroke()
        let border = NSBezierPath(roundedRect: rect.insetBy(dx: 0.25, dy: 0.25), xRadius: cornerRadius, yRadius: cornerRadius)
        border.lineWidth = 0.5
        border.stroke()
    }

    private static func drawText(_ text: String, color: NSColor, rightEdge: CGFloat, in bar: NSRect) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: color]
        let size = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: rightEdge - size.width, y: bar.midY - size.height / 2), withAttributes: attributes)
        return rightEdge - size.width
    }

    private static func drawSymbol(_ name: String, color: NSColor, rightEdge: CGFloat, in bar: NSRect) -> CGFloat {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else {
            return rightEdge
        }
        let tinted = symbol.tinted(color)
        tinted.draw(
            in: NSRect(x: rightEdge - symbol.size.width, y: bar.midY - symbol.size.height / 2, width: symbol.size.width, height: symbol.size.height))
        return rightEdge - symbol.size.width
    }
}
