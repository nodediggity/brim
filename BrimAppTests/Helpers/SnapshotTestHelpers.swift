import Cocoa
import XCTest

/// The app runs sandboxed, so its tests can't read or write the source tree: stored snapshots are read from the test
/// bundle, which carries `BrimAppTests/snapshots`, and new ones are attached to the test's result, to be saved there.
extension XCTestCase {
    func assert(snapshot: Data, named name: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let url = Bundle(for: type(of: self)).url(forResource: name, withExtension: "png"),
            let stored = try? Data(contentsOf: url)
        else {
            return XCTFail("No snapshot \(name).png in the test bundle. Record it with record(snapshot:named:).", file: file, line: line)
        }
        if !snapshotsMatch(snapshot, stored) {
            attach(snapshot, named: name)
            XCTFail("New snapshot doesn't match \(name).png; the new one is attached to the test's result.", file: file, line: line)
        }
    }

    func record(snapshot: Data, named name: String, file: StaticString = #filePath, line: UInt = #line) {
        attach(snapshot, named: name)
        XCTFail(
            "Recorded \(name).png in the test's result. Save it to BrimAppTests/snapshots and switch to assert(snapshot:named:).", file: file,
            line: line)
    }

    /// PNG of `draw` at 2× in a context of `size` points, drawn in `appearance`.
    func snapshot(size: NSSize, appearance: NSAppearance, _ draw: (NSRect) -> Void) -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        appearance.performAsCurrentDrawingAppearance { draw(NSRect(origin: .zero, size: size)) }
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    /// Whether two snapshots show the same picture, each channel within one level, as GPUs round differently.
    func snapshotsMatch(_ snapshot: Data, _ stored: Data) -> Bool {
        if snapshot == stored { return true }
        guard let new = NSBitmapImageRep(data: snapshot), let old = NSBitmapImageRep(data: stored),
            new.pixelsWide == old.pixelsWide, new.pixelsHigh == old.pixelsHigh,
            new.bitsPerPixel == old.bitsPerPixel, new.bytesPerRow == old.bytesPerRow,
            let newBytes = new.bitmapData, let oldBytes = old.bitmapData
        else { return false }
        for index in 0..<(new.bytesPerRow * new.pixelsHigh) where abs(Int(newBytes[index]) - Int(oldBytes[index])) > 1 {
            return false
        }
        return true
    }

    private func attach(_ snapshot: Data, named name: String) {
        let attachment = XCTAttachment(data: snapshot, uniformTypeIdentifier: "public.png")
        attachment.name = "\(name).png"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension XCTestCase {
    /// A view drawn without a window takes the main display's scale, which no public API sets, so view snapshots, made
    /// at 2×, match only on a 2× display.
    func skipUnlessTheMainDisplayIs2x() throws {
        let scale = NSScreen.screens.first?.backingScaleFactor ?? 0
        try XCTSkipUnless(scale == 2, "View snapshots are made at 2×, and the main display is \(scale.formatted())×.")
    }
}

extension XCTestCase {
    /// Compares the light and dark snapshots of `view`, made for each, with the stored `<name>-light` and
    /// `<name>-dark`, or records them when `record` is set.
    func assertSnapshots(
        of view: () -> NSView, width: CGFloat, named name: String, record: Bool, file: StaticString = #filePath, line: UInt = #line
    ) {
        for (scheme, appearance) in [("light", NSAppearance.light), ("dark", .dark)] {
            let snapshot = snapshot(of: view(), width: width, appearance: appearance)
            let name = "\(name)-\(scheme)"
            if record {
                self.record(snapshot: snapshot, named: name, file: file, line: line)
            } else {
                assert(snapshot: snapshot, named: name, file: file, line: line)
            }
        }
    }

    /// PNG of `view` laid out at `width` and its fitting height, on the window background of `appearance`.
    func snapshot(of view: NSView, width: CGFloat, appearance: NSAppearance) -> Data {
        view.appearance = appearance
        // A Mac without a trackpad shows scroll bars always, which take room from the content.
        overlayScrollers(in: view)
        view.translatesAutoresizingMaskIntoConstraints = false
        let fit = view.widthAnchor.constraint(equalToConstant: width)
        fit.isActive = true
        defer { fit.isActive = false }
        view.layoutSubtreeIfNeeded()
        let size = NSSize(width: width, height: ceil(view.fittingSize.height))
        view.frame = NSRect(origin: .zero, size: size)
        view.layoutSubtreeIfNeeded()
        return snapshot(size: size, appearance: appearance) { rect in
            NSColor.windowBackgroundColor.setFill()
            rect.fill()
            view.displayIgnoringOpacity(rect, in: NSGraphicsContext.current!)
        }
    }

    private func overlayScrollers(in view: NSView) {
        (view as? NSScrollView)?.scrollerStyle = .overlay
        view.subviews.forEach(overlayScrollers)
    }
}
