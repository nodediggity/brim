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
    static let rowFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
    static let severalFont = NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .bold)
    static let fullFont = NSFont.systemFont(ofSize: 11.5, weight: .bold)
    static let symbol = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 9.5, weight: .bold))

    let glyph: MenuBarGlyph
    let size: NSSize
    /// Room on the leading side, for a level line that breaks out of the pane.
    private let leading: CGFloat
    /// Space between the capsule's edge and what it holds.
    private let padding: CGFloat
    private let lineWidth: CGFloat

    init(_ glyph: MenuBarGlyph) {
        self.glyph = glyph
        leading = glyph.style == .warning ? 1.5 : 0
        lineWidth = glyph.style == .critical ? 1.7 : 1.5
        padding = switch glyph.style {
        case .exceeded: 5
        case .critical: 4
        case .idle, .ok, .warning, .paused, .several: 0
        }
        let content: CGFloat
        switch glyph.style {
        case .exceeded:
            content = (Self.symbol?.size.width ?? 0) + 2 + Self.text(glyph.rows.first?.text ?? "", font: Self.fullFont).size().width
        case .idle, .ok, .warning, .critical, .paused, .several:
            let font = glyph.style == .several ? Self.severalFont : Self.rowFont
            let textWidth = glyph.rows.map { Self.text($0.text, font: font).size().width }.max()
            content = Self.pane + (textWidth.map { Self.gap + $0 } ?? 0)
        }
        size = NSSize(width: ceil(leading + 2 * padding + content), height: Self.height)
    }

    func draw(with palette: MenuBarGlyphPalette) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        if glyph.isDimmed {
            context.setAlpha(0.5)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        let color = palette.color(for: glyph.tone)
        switch glyph.style {
        case .exceeded:
            drawFull(color: color, onRed: palette.color(for: .onRed))
        case .critical:
            let capsule = NSRect(origin: .zero, size: size).insetBy(dx: 0.6, dy: 0.6)
            color.set()
            let outline = NSBezierPath(roundedRect: capsule, xRadius: capsule.height / 2, yRadius: capsule.height / 2)
            outline.lineWidth = 1.2
            outline.stroke()
            drawPaneAndText(color: color, palette: palette)
        case .idle, .ok, .warning, .paused, .several:
            drawPaneAndText(color: color, palette: palette)
        }
        if glyph.isDimmed {
            context.endTransparencyLayer()
        }
    }

    private func drawFull(color: NSColor, onRed: NSColor) {
        // On the capsule's rounded end, as near its top-right corner as the image allows.
        withRing(at: NSPoint(x: size.width - 2.5, y: 2.5), color: color) {
            color.set()
            NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: Self.height / 2, yRadius: Self.height / 2).fill()
        }
        var x = padding
        if let symbol = Self.symbol {
            let rect = NSRect(x: x, y: (Self.height - symbol.size.height) / 2, width: symbol.size.width, height: symbol.size.height)
            Self.tinted(symbol, onRed).draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            x += symbol.size.width + 2
        }
        if let row = glyph.rows.first {
            drawText(row.text, font: Self.fullFont, color: onRed, x: x)
        }
    }

    private func drawPaneAndText(color: NSColor, palette: MenuBarGlyphPalette) {
        let x = leading + padding
        let pane = NSRect(x: x, y: (Self.height - Self.pane) / 2, width: Self.pane, height: Self.pane)
        withRing(at: NSPoint(x: pane.maxX - 0.5, y: pane.minY + 0.5), color: color) {
            drawPane(in: pane, color: color)
        }
        let textX = x + Self.pane + Self.gap
        if glyph.style == .several {
            let lineHeight = Self.text("0", font: Self.severalFont).size().height
            let top = (Self.height - (2 * lineHeight - 2)) / 2
            for (index, row) in glyph.rows.enumerated() {
                drawText(row.text, font: Self.severalFont, color: palette.color(for: glyph.tone(for: row)),
                         x: textX, y: top + CGFloat(index) * (lineHeight - 2))
            }
        } else if let row = glyph.rows.first {
            drawText(row.text, font: Self.rowFont, color: palette.color(for: glyph.tone(for: row)), x: textX)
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
            let top = inner.maxY - height
            NSBezierPath(roundedRect: NSRect(x: inner.minX, y: top, width: inner.width, height: height), xRadius: 1.2, yRadius: 1.2).fill()
            if glyph.style == .warning {
                let line = NSRect(x: rect.minX - 1.5, y: top - 0.8, width: rect.width + 3, height: 1.6)
                NSBezierPath(roundedRect: line, xRadius: 0.8, yRadius: 0.8).fill()
            }
        }
    }

    /// With a source problem, draws `parts` with a circle cut out of them and a ring in it, so the ring reads as cut in.
    private func withRing(at center: NSPoint, color: NSColor, _ parts: () -> Void) {
        guard glyph.sourceProblem, let context = NSGraphicsContext.current?.cgContext else { return parts() }
        func circle(diameter: CGFloat) -> NSRect {
            NSRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
        }
        context.saveGState()
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        parts()
        context.setBlendMode(.clear)
        context.fillEllipse(in: circle(diameter: 7.5))
        context.endTransparencyLayer()
        context.restoreGState()

        color.set()
        let ring = NSBezierPath(ovalIn: circle(diameter: 5).insetBy(dx: 0.65, dy: 0.65))
        ring.lineWidth = 1.3
        ring.stroke()
    }

    private func drawPauseBars(in inner: NSRect) {
        let (width, spacing, height) = (1.6, 2.0, inner.height * 0.7)
        let left = inner.midX - spacing / 2 - width
        for x in [left, left + width + spacing] {
            let bar = NSRect(x: x, y: inner.midY - height / 2, width: width, height: height)
            NSBezierPath(roundedRect: bar, xRadius: width / 2, yRadius: width / 2).fill()
        }
    }

    /// At `y` from the top, or centred when `nil`.
    private func drawText(_ text: String, font: NSFont, color: NSColor, x: CGFloat, y: CGFloat? = nil) {
        let string = Self.text(text, font: font, color: color)
        string.draw(at: NSPoint(x: x, y: y ?? (Self.height - string.size().height) / 2))
    }

    /// A symbol in one colour, keeping the shapes cut out of it.
    private static func tinted(_ symbol: NSImage, _ color: NSColor) -> NSImage {
        NSImage(size: symbol.size, flipped: false) { rect in
            symbol.draw(in: rect)
            color.set()
            rect.fill(using: .sourceIn)
            return true
        }
    }

    private static func text(_ text: String, font: NSFont, color: NSColor = .black) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
    }
}
