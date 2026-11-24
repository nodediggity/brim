import BrimCore
import Cocoa

/// The glyph drawn at menu bar size, its tones picked for the appearance it is drawn in.
enum MenuBarGlyphImage {
    static func make(_ glyph: MenuBarGlyph) -> NSImage {
        let drawing = Drawing(glyph)
        let isTemplate = glyph.isTemplate
        let image = NSImage(size: drawing.size, flipped: true) { _ in
            drawing.draw(with: MenuBarGlyphPalette(isTemplate: isTemplate, appearance: .currentDrawing()))
            return true
        }
        image.isTemplate = isTemplate
        return image
    }
}

extension NSImage {
    /// The image in one colour, keeping the shapes cut out of it, as the menu bar shows a template.
    func tinted(_ color: NSColor) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            self.draw(in: rect)
            color.set()
            rect.fill(using: .sourceIn)
            return true
        }
    }
}

private struct Drawing {
    static let height: CGFloat = 16
    static let pane: CGFloat = 13
    /// Between the pane and its text.
    static let gap: CGFloat = 3
    /// Between the warning symbol and its text.
    static let symbolGap: CGFloat = 2
    /// How far the level line breaks out of the pane on each side.
    static let levelLineOverhang: CGFloat = 1.5
    /// How far the ring reaches past the pane's trailing edge.
    static let ringOverhang: CGFloat = 2
    /// How much two rows of text overlap.
    static let rowOverlap: CGFloat = 2
    static let rowFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
    static let severalFont = NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .bold)
    static let fullFont = NSFont.systemFont(ofSize: 11.5, weight: .bold)
    static let symbol = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 9.5, weight: .bold))

    let glyph: MenuBarGlyph
    let size: NSSize
    /// Room before the pane, for a level line that breaks out of it.
    private let leading: CGFloat
    /// Space between the capsule's edge and what it holds.
    private let padding: CGFloat
    private let lineWidth: CGFloat
    private let font: NSFont
    /// Each row's text, measured once in `font`.
    private let textSizes: [NSSize]

    init(_ glyph: MenuBarGlyph) {
        let (leading, padding, lineWidth, font): (CGFloat, CGFloat, CGFloat, NSFont) = switch glyph.style {
        case .exceeded: (0, 5, 1.5, Self.fullFont)
        case .warning: (Self.levelLineOverhang, 0, 1.5, Self.rowFont)
        case .critical: (0, 0, 1.7, Self.rowFont)
        case .several: (0, 0, 1.5, Self.severalFont)
        case .idle, .ok, .paused: (0, 0, 1.5, Self.rowFont)
        }
        let textSizes = glyph.rows.map { NSAttributedString(string: $0.text, attributes: [.font: font]).size() }
        let textWidth = textSizes.map(\.width).max()
        let width = switch glyph.style {
        case .exceeded:
            2 * padding + (Self.symbol.map { $0.size.width + Self.symbolGap } ?? 0) + (textWidth ?? 0)
        case .idle, .ok, .warning, .critical, .paused, .several:
            leading + Self.pane + max(textWidth.map { Self.gap + $0 } ?? 0, glyph.sourceProblem ? Self.ringOverhang : 0)
        }
        self.glyph = glyph
        self.leading = leading
        self.padding = padding
        self.lineWidth = lineWidth
        self.font = font
        self.textSizes = textSizes
        size = NSSize(width: ceil(width), height: Self.height)
    }

    func draw(with palette: MenuBarGlyphPalette) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        if glyph.isDimmed {
            context.saveGState()
            context.setAlpha(0.5)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        let color = palette.color(for: glyph.tone)
        switch glyph.style {
        case .exceeded:
            drawFull(color: color, palette: palette)
        case .idle, .ok, .warning, .critical, .paused, .several:
            drawPaneAndText(color: color, palette: palette)
        }
        if glyph.isDimmed {
            context.endTransparencyLayer()
            context.restoreGState()
        }
    }

    private func drawFull(color: NSColor, palette: MenuBarGlyphPalette) {
        // On the capsule's rounded end, as near its top-right corner as the image allows.
        withRing(at: NSPoint(x: size.width - 2.5, y: 2.5), color: color) {
            color.set()
            NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: Self.height / 2, yRadius: Self.height / 2).fill()
        }
        guard let row = glyph.rows.first, let textSize = textSizes.first else { return }
        let textColor = palette.color(for: glyph.tone(for: row))
        var x = padding
        if let symbol = Self.symbol {
            let rect = NSRect(x: x, y: (Self.height - symbol.size.height) / 2, width: symbol.size.width, height: symbol.size.height)
            symbol.tinted(textColor).draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            x += symbol.size.width + Self.symbolGap
        }
        drawText(row.text, color: textColor, at: NSPoint(x: x, y: (Self.height - textSize.height) / 2))
    }

    private func drawPaneAndText(color: NSColor, palette: MenuBarGlyphPalette) {
        let pane = NSRect(x: leading, y: (Self.height - Self.pane) / 2, width: Self.pane, height: Self.pane)
        withRing(at: NSPoint(x: pane.maxX - 0.5, y: pane.minY + 0.5), color: color) {
            drawPane(in: pane, color: color)
        }
        let rowsHeight = textSizes.map(\.height).reduce(0, +) - Self.rowOverlap * CGFloat(max(textSizes.count - 1, 0))
        var y = (Self.height - rowsHeight) / 2
        for (row, textSize) in zip(glyph.rows, textSizes) {
            drawText(row.text, color: palette.color(for: glyph.tone(for: row)), at: NSPoint(x: pane.maxX + Self.gap, y: y))
            y += textSize.height - Self.rowOverlap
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
        } else if let fill = glyph.fill, fill > 0 {
            let height = max(1.5, inner.height * min(fill, 1))
            let top = inner.maxY - height
            NSBezierPath(roundedRect: NSRect(x: inner.minX, y: top, width: inner.width, height: height), xRadius: 1.2, yRadius: 1.2).fill()
            if glyph.style == .warning {
                let line = NSRect(
                    x: rect.minX - Self.levelLineOverhang, y: top - 0.8, width: rect.width + 2 * Self.levelLineOverhang, height: 1.6)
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

    private func drawText(_ text: String, color: NSColor, at point: NSPoint) {
        NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]).draw(at: point)
    }
}
