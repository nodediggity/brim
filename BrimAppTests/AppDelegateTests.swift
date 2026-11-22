//
//  AppDelegateTests.swift
//  BrimAppTests
//
//  Created by gordon on 22/11/2026.
//

import AppKit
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
        sut.configure(statusItem: statusItem, popover: popover)

        return (sut, popover, statusItem, { NSStatusBar.system.removeStatusItem(statusItem) })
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
