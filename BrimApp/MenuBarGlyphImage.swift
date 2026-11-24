import BrimCore
import Cocoa

/// The glyph drawn at menu bar size, its tones picked for the appearance it is drawn in.
enum MenuBarGlyphImage {
    static func make(_ glyph: MenuBarGlyph) -> NSImage {
        let drawing = Drawing(glyph)
        let image = NSImage(size: drawing.size, flipped: true) { _ in
            drawing.draw(with: MenuBarGlyphPalette(isTemplate: glyph.isTemplate, appearance: .currentDrawing()))
            return true
        }
        image.isTemplate = glyph.isTemplate
        return image
    }
}

private struct Drawing {
    static let height: CGFloat = 16
    static let pane: CGFloat = 13
    static let gap: CGFloat = 3

    let glyph: MenuBarGlyph
    let size: NSSize
    private let lineWidth: CGFloat = 1.5
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)

    init(_ glyph: MenuBarGlyph) {
        self.glyph = glyph
        let textWidth = glyph.rows.first.map { NSAttributedString(string: $0.text, attributes: [.font: Self.font]).size().width }
        size = NSSize(width: ceil(Self.pane + (textWidth.map { Self.gap + $0 } ?? 0)), height: Self.height)
    }

    func draw(with palette: MenuBarGlyphPalette) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        if glyph.isDimmed {
            context.setAlpha(0.5)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        let color = palette.color(for: glyph.tone)
        drawPane(in: NSRect(x: 0, y: (Self.height - Self.pane) / 2, width: Self.pane, height: Self.pane), color: color)
        if let row = glyph.rows.first {
            drawText(row.text, font: Self.font, color: palette.color(for: glyph.tone(for: row)), x: Self.pane + Self.gap)
        }
        if glyph.isDimmed {
            context.endTransparencyLayer()
        }
    }

    private func drawPane(in rect: NSRect, color: NSColor) {
        color.set()
        let outline = NSBezierPath(
            roundedRect: rect.insetBy(dx: lineWidth / 2, dy: lineWidth / 2),
            xRadius: 3.5 - lineWidth / 2, yRadius: 3.5 - lineWidth / 2)
        outline.lineWidth = lineWidth
        if glyph.style == .paused {
            outline.setLineDash([1.6, 1.4], count: 2, phase: 0)
        }
        outline.stroke()

        let inner = rect.insetBy(dx: lineWidth + 1.2, dy: lineWidth + 1.2)
        if glyph.style == .paused {
            drawPauseBars(in: inner)
        } else if glyph.style != .idle, let fill = glyph.fill, fill > 0 {
            let height = max(1.5, inner.height * min(fill, 1))
            NSBezierPath(
                roundedRect: NSRect(x: inner.minX, y: inner.maxY - height, width: inner.width, height: height),
                xRadius: 1.2, yRadius: 1.2
            ).fill()
        }
    }

    private func drawPauseBars(in inner: NSRect) {
        let (width, spacing, height) = (1.6, 2.0, inner.height * 0.7)
        let left = inner.midX - spacing / 2 - width
        for x in [left, left + width + spacing] {
            let bar = NSRect(x: x, y: inner.midY - height / 2, width: width, height: height)
            NSBezierPath(roundedRect: bar, xRadius: width / 2, yRadius: width / 2).fill()
        }
    }

    private func drawText(_ text: String, font: NSFont, color: NSColor, x: CGFloat) {
        let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        string.draw(at: NSPoint(x: x, y: (Self.height - string.size().height) / 2))
    }
}
