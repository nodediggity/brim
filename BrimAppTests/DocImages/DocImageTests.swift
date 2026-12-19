import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

/// The pictures in `docs/images`: the real views, drawn with sessions a reader would recognise, framed on a backdrop.
/// They're attached to the test's result, and `scripts/doc-images.sh` saves them.
@MainActor
final class DocImageTests: XCTestCase {
    override func setUpWithError() throws {
        let scale = NSScreen.screens.first?.backingScaleFactor ?? 0
        try XCTSkipUnless(scale == 2, "The doc images are made at 2×, and the main display is \(scale.formatted())×.")
    }

    func test_popover() {
        for (scheme, appearance) in schemes {
            let popover = popover(content: .live(.overview(DocSamples.overview()), endedToday: nil))
            let glyph = MenuBarGlyphImage.make(DocSamples.glyph())
            attach(
                DocFrame.hero(panel: image(of: popover.view, width: 360, in: appearance), glyph: glyph, in: appearance), named: "popover-\(scheme)")
        }
    }

    func test_session() {
        for (scheme, appearance) in schemes {
            let popover = popover(content: .session(back: "All sessions", session: DocSamples.focus(.chat, name: "Trip planner chat")))
            attach(DocFrame.panel(image(of: popover.view, width: 360, in: appearance), in: appearance), named: "session-\(scheme)")
        }
    }

    func test_linkPreview() {
        let appearance = NSAppearance(named: .aqua)!
        let popover = popover(content: .session(back: "All sessions", session: DocSamples.focus(.chat, name: "Trip planner chat")))
        attach(DocFrame.linkPreview(panel: image(of: popover.view, width: 360, in: appearance), in: appearance), named: "link-preview")
    }

    func test_sessionThatRanOutOfContext() {
        for (scheme, appearance) in schemes {
            let popover = popover(content: .session(back: "All sessions", session: DocSamples.focus(.stories, name: "The lighthouse keeper")))
            attach(DocFrame.panel(image(of: popover.view, width: 360, in: appearance), in: appearance), named: "session-full-\(scheme)")
        }
    }

    func test_inspector() {
        let session = PopoverSamples.aggregator([.chat]).sessionsByRecentActivity[0]
        let inputs = PopoverSamples.inputs(numbers: [:])
        let header = InspectorHeaderPresenter.map(
            session: session, number: 1, name: "Trip planner chat", simulators: inputs.simulators, host: DocSamples.host, budget: .default,
            locale: locale, calendar: inputs.calendar)
        for (scheme, appearance) in schemes {
            let content = InspectorContentStack()
            content.display(InspectorContentPresenter.map(session: session, view: .tokens, captureText: false, budget: .default, locale: locale))
            let viewSwitch = InspectorViewSwitch()
            viewSwitch.display(header, view: .tokens)
            let compare = ActionButton(title: header.compareTitle)
            compare.bezelStyle = .push
            let items = [InspectorFillView.make(header.fill), viewSwitch, compare, ActionButton.share()].map { image(ofFitting: $0, in: appearance) }
            attach(
                DocFrame.window(
                    title: header.title, subtitle: header.windowSubtitle, items: items, content: image(of: content, width: 1040, in: appearance),
                    in: appearance),
                named: "inspector-\(scheme)")
        }
    }

    func test_compare() {
        for (scheme, appearance) in schemes {
            let content = CompareContentView()
            content.display(DocSamples.compareContent(locale: locale))
            attach(
                DocFrame.window(
                    title: "Compare Runs", subtitle: "", items: [], content: image(of: content, width: 1040, in: appearance), in: appearance),
                named: "compare-\(scheme)")
        }
    }

    func test_menuBarGlyphs() {
        let glyphs: [(String, MenuBarGlyph)] = [
            ("idle", DocSamples.glyph([])),
            ("ok", DocSamples.glyph([1556])),
            ("warning", DocSamples.glyph([2621])),
            ("critical", DocSamples.glyph([3727])),
            ("full", DocSamples.glyph([nil])),
            ("several", DocSamples.glyph([2621, nil])),
            ("paused", DocSamples.glyph([2621], isPaused: true)),
            ("source-problem", DocSamples.glyph([1556], sourceProblem: true)),
        ]
        for (name, glyph) in glyphs {
            for (scheme, appearance) in schemes {
                attach(DocFrame.glyph(MenuBarGlyphImage.make(glyph), in: appearance), named: "glyph-\(name)-\(scheme)")
            }
        }
    }

    // MARK: - Helpers

    private let schemes: [(String, NSAppearance)] = [("light", .light), ("dark", .dark)]
    private let locale = Locale(identifier: "en_US")

    private func popover(content: PopoverContentViewModel) -> PopoverViewController {
        let sut = PopoverViewController()
        _ = sut.view
        sut.header.display(
            PopoverHeaderPresenter.map(
                host: DocSamples.host, sourceHealth: [.log: .running, .probe: .running], isPaused: false, locale: locale,
                home: URL(fileURLWithPath: "/Users/someone", isDirectory: true)))
        sut.banner.display(nil)
        sut.content.display(content)
        sut.menuRows.display(PopoverMenuPresenter.map(latency: LatencyStatistics(), canOpenInspector: true, canCompare: true, locale: locale))
        sut.fitContent()
        return sut
    }

    private func image(of view: NSView, width: CGFloat, in appearance: NSAppearance) -> NSImage {
        NSImage(data: snapshot(of: view, width: width, appearance: appearance))!
    }

    /// The control at its fitting size, on a clear background, as a toolbar shows it.
    private func image(ofFitting view: NSView, in appearance: NSAppearance) -> NSImage {
        view.appearance = appearance
        view.layoutSubtreeIfNeeded()
        let size = view.fittingSize
        view.frame = NSRect(origin: .zero, size: size)
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        appearance.performAsCurrentDrawingAppearance { view.cacheDisplay(in: view.bounds, to: rep) }
        let image = NSImage(size: size)
        image.addRepresentation(rep)
        return image
    }

    private func attach(_ png: Data, named name: String) {
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = "\(name).png"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
