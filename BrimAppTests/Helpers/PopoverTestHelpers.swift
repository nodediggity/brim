import AppKit
import BrimCore
import Foundation

@testable import BrimApp

@MainActor
func cards(host availability: HostModel.Availability = .available, simulators: [SimulatorDevice] = [], sourcesOff: Bool = false) -> [EmptyStateCard] {
    EmptyStatePresenter.map(
        host: HostModel(majorVersion: 27, minorVersion: 1, availability: availability), simulators: simulators, sourcesOff: sourcesOff,
        locale: Locale(identifier: "en_US"))
}

func device(_ name: String, runtime: String = "iOS-27-1", booted: Bool = true) -> SimulatorDevice {
    SimulatorDevice(
        udid: name, name: name, state: booted ? "Booted" : "Shutdown", isAvailable: true, deviceTypeIdentifier: nil,
        runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.\(runtime)"))
}

/// A session of Notes starting now.
func makeSessionStarted(_ session: SessionID) -> Event {
    Event(
        timestamp: Date().timeIntervalSince1970 * 1000, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"),
        payload: .sessionStarted(.init(session: session)))
}

@MainActor
func descendants(of view: NSView) -> [NSView] {
    view.subviews.flatMap { [$0] + descendants(of: $0) }
}

@MainActor
func labels(in view: NSView) -> [String] {
    descendants(of: view).compactMap { ($0 as? NSTextField)?.stringValue }
}

/// A Notes session started `offset` milliseconds into the last ten seconds, with one completed request that has a token
/// total, so it can be compared.
@MainActor
func startComparableRun(_ id: SessionID, at offset: Double, in tracking: Tracking) {
    let timestamp = Date().timeIntervalSince1970 * 1000 - 10_000 + offset
    let request = RequestID(rawValue: "\(id.rawValue)-r1")
    let origin = Event.Origin(pid: 4242, process: "Notes")
    for payload: Event.Payload in [
        .sessionStarted(.init(session: id)), .requestStarted(.init(session: id, request: request)),
        .requestCompleted(.init(session: id, request: request, usage: .init(input: 900, output: 100, total: 1_000, exactness: .exact))),
    ] {
        tracking.apply(Event(timestamp: timestamp, source: .probe, origin: origin, payload: payload))
    }
}

@MainActor
func button(titled title: String, in view: NSView) -> NSButton? {
    descendants(of: view).compactMap { $0 as? NSButton }.first { $0.title == title }
}

extension NSStatusBar {
    /// A status bar of the tests' own. Its items have buttons in windows, as the menu bar's do, but never go on screen.
    @MainActor static let offScreen = NSStatusBar()
}

/// An off-screen status item sits at the screen's bottom with no room below, so it's moved to the menu bar's place.
@MainActor
func placeUnderTheMenuBar(_ statusItem: NSStatusItem) {
    guard let window = statusItem.button?.window, let visible = NSScreen.main?.visibleFrame else { return }
    window.setFrame(CGRect(x: visible.midX, y: visible.maxY, width: 40, height: 24), display: false)
}

/// A menu bar that shows nothing, for tests of what Tracking drives elsewhere.
final class MenuBarGlyphViewDummy: MenuBarGlyphView {
    func display(_ glyph: MenuBarGlyph) {}
}

extension NSMenuItem {
    func performAction() {
        _ = NSApp.sendAction(action!, to: target, from: self)
    }
}

/// The stack as a window's content, so it can take focus.
@MainActor
func inWindow(_ stack: PopoverContentStack) -> (PopoverContentStack, NSWindow) {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = stack
    return (stack, window)
}
