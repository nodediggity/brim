import AppKit
import BrimCore
import Foundation

@MainActor
func cards(host availability: HostModel.Availability = .available, simulators: [SimulatorDevice] = []) -> [EmptyStateCard] {
    EmptyStatePresenter.map(
        host: HostModel(majorVersion: 27, minorVersion: 1, availability: availability), simulators: simulators, locale: Locale(identifier: "en_US"))
}

func device(_ name: String, runtime: String = "iOS-27-1", booted: Bool = true) -> SimulatorDevice {
    SimulatorDevice(
        udid: name, name: name, state: booted ? "Booted" : "Shutdown", isAvailable: true, deviceTypeIdentifier: nil,
        runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.\(runtime)"))
}

/// A session of Notes starting now.
func makeSessionStarted(_ session: SessionID) -> Event {
    Event(timestamp: Date().timeIntervalSince1970 * 1000, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"), payload: .sessionStarted(.init(session: session)))
}

@MainActor
func descendants(of view: NSView) -> [NSView] {
    view.subviews.flatMap { [$0] + descendants(of: $0) }
}

@MainActor
func button(titled title: String, in view: NSView) -> NSButton? {
    descendants(of: view).compactMap { $0 as? NSButton }.first { $0.title == title }
}

/// A test host lays no status item out in the menu bar, leaving it at the screen's bottom with no room below.
@MainActor
func placeUnderTheMenuBar(_ statusItem: NSStatusItem) {
    guard let window = statusItem.button?.window, let visible = NSScreen.main?.visibleFrame else { return }
    window.setFrame(CGRect(x: visible.midX, y: visible.maxY, width: 40, height: 24), display: false)
}

/// A source that sends nothing.
final class EventSourceStub: EventSource {
    let kind = Event.SourceKind.demo
    let events = AsyncStream<Event> { _ in }
    let healthUpdates = AsyncStream<SourceHealth> { _ in }

    func start() async {}
    func stop() async {}
}
