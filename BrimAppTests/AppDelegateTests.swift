//
//  AppDelegateTests.swift
//  BrimAppTests
//
//  Created by gordon on 22/11/2026.
//

import AppKit
import BrimCore
import Testing
@testable import BrimApp

@MainActor
struct AppDelegateTests {

    @Test("Configure status item sets an image on the button")
    func configuresStatusItemImage() throws {
        let (_, statusItem, cleanup) = makeSUT()
        defer { cleanup() }

        let button = try #require(statusItem.button, "Expected a status item button")

        #expect(button.image != nil, "Expected the status item button to have an image")
    }

    @Test("Configure status item wires the button action to the delegate")
    func configuresStatusItemAction() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }

        let button = try #require(statusItem.button, "Expected a status item button")

        #expect(button.target === sut, "Expected the delegate to be the button target")
        #expect(button.action != nil, "Expected the button to have an action")
    }

    @Test("Configure sets the view controller as popover content")
    func configuresPopoverContent() {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }

        #expect(sut.popover.contentViewController is ViewController, "Expected a 'view controller' as popover content, got \(String(describing: sut.popover.contentViewController)) instead")
    }

    @Test("Toggle popover shows the popover when it is hidden")
    func togglePopoverShowsWhenHidden() throws {
        let (sut, popover, statusItem, cleanup) = makeSUTWithPopoverSpy()
        defer { cleanup() }
        let button = try #require(statusItem.button)

        sut.togglePopover(button)

        #expect(popover.showCallCount == 1, "Expected the popover to be shown")
        #expect(popover.performCloseCallCount == 0, "Expected the popover not to be closed")
    }

    @Test("Toggle popover closes the popover when it is shown")
    func togglePopoverClosesWhenShown() throws {
        let (sut, popover, statusItem, cleanup) = makeSUTWithPopoverSpy()
        defer { cleanup() }
        let button = try #require(statusItem.button)
        popover.stubbedIsShown = true

        sut.togglePopover(button)

        #expect(popover.performCloseCallCount == 1, "Expected the popover to be closed")
        #expect(popover.showCallCount == 0, "Expected the popover not to be shown")
    }

    @Test("Start shows the idle glyph's label on the status item")
    func startShowsIdleGlyph() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }
        let button = try #require(statusItem.button)

        sut.start(environment: [:])

        #expect(button.title == "")
        #expect(button.accessibilityLabel() == "Brim, no active session.")
    }

    @Test("The status item shows the glyph's text and label as sessions arrive")
    func showsGlyphTextAndLabel() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }
        let button = try #require(statusItem.button)
        sut.start(environment: [:])

        sut.model?.apply(makeSessionStarted("s1"))
        #expect(button.title == "—")
        #expect(button.accessibilityLabel() == "Notes, context use unknown.")

        sut.model?.apply(makeSessionStarted("s2"))
        #expect(button.title == "— —")
    }

    @Test("SIGNAL_DEMO=1 starts the demo, and nothing else does")
    func demoFromEnvironment() {
        for (value, starts) in [("1", true), ("0", false), ("yes", false)] {
            let (sut, _, cleanup) = makeSUT()
            defer { cleanup() }

            sut.start(environment: ["SIGNAL_DEMO": value])

            #expect(sut.model?.isDemoRunning == starts, "For \(value)")
        }
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        sut.start(environment: [:])
        #expect(sut.model?.isDemoRunning == false)
    }

    @Test("The menu offers Start Demo, a disabled Stop Demo and Quit Brim while no demo runs")
    func menuWithoutDemo() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        sut.start(environment: [:])

        let menu = sut.makeMenu()

        try #require(menu.items.count == 4)
        #expect(menu.items.map(\.title) == ["Start Demo", "Stop Demo", "", "Quit Brim"])
        #expect(menu.items[2].isSeparatorItem)
        #expect(menu.items.filter { !$0.isSeparatorItem }.map(\.isEnabled) == [true, false, true])
    }

    @Test("The menu offers Restart Demo and an enabled Stop Demo while a demo runs")
    func menuWithDemo() {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        sut.start(environment: ["SIGNAL_DEMO": "1"])

        let menu = sut.makeMenu()

        #expect(menu.items.prefix(2).map(\.title) == ["Restart Demo", "Stop Demo"])
        #expect(menu.items.prefix(2).map(\.isEnabled) == [true, true])
    }

    @Test("The menu's demo items start and stop the demo")
    func menuStartsAndStopsDemo() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        sut.start(environment: [:])

        try perform(sut.makeMenu().item(withTitle: "Start Demo"))
        #expect(sut.model?.isDemoRunning == true)

        try perform(sut.makeMenu().item(withTitle: "Stop Demo"))
        #expect(sut.model?.isDemoRunning == false)
    }
}

// MARK: - Helpers

private extension AppDelegateTests {
    typealias Cleanup = () -> Void

    func makeSUT() -> (AppDelegate, NSStatusItem, Cleanup) {
        let (sut, _, statusItem, cleanup) = makeSUTWithPopoverSpy()
        return (sut, statusItem, cleanup)
    }

    func makeSUTWithPopoverSpy() -> (AppDelegate, NSPopoverSpy, NSStatusItem, Cleanup) {
        let sut = AppDelegate()
        let popover = NSPopoverSpy()
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        sut.configure(statusItem: statusItem, popover: popover, makeDemo: { EventSourceStub() })

        return (sut, popover, statusItem, { NSStatusBar.system.removeStatusItem(statusItem) })
    }

    func makeSessionStarted(_ session: SessionID) -> Event {
        Event(timestamp: Date().timeIntervalSince1970 * 1000, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"), payload: .sessionStarted(.init(session: session)))
    }

    func perform(_ item: NSMenuItem?) throws {
        let item = try #require(item)
        let action = try #require(item.action)
        #expect(NSApp.sendAction(action, to: item.target, from: item), "Expected \(item.title) to be handled")
    }

    /// A source that sends nothing.
    final class EventSourceStub: EventSource {
        let kind = Event.SourceKind.demo
        let events = AsyncStream<Event> { _ in }
        let healthUpdates = AsyncStream<SourceHealth> { _ in }

        func start() async {}
        func stop() async {}
    }

    class NSPopoverSpy: NSPopover {
        var showCallCount = 0
        var performCloseCallCount = 0
        var stubbedIsShown = false

        override var isShown: Bool { stubbedIsShown }

        override func show(relativeTo positioningRect: NSRect, of positioningView: NSView, preferredEdge: NSRectEdge) {
            showCallCount += 1
        }

        override func performClose(_ sender: Any?) {
            performCloseCallCount += 1
        }
    }
}
