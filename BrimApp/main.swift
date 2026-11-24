//
//  main.swift
//  BrimApp
//
//  Created by gordon on 21/11/2026.
//

import Cocoa

/// Unit tests run inside the app and make their own delegates; the app's own would open the real store, start the
/// log source and exit on SIGTERM under them.
private final class UnitTestingAppDelegate: NSObject, NSApplicationDelegate {}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate: any NSApplicationDelegate = NSClassFromString("XCTestCase") == nil ? AppDelegate() : UnitTestingAppDelegate()
    app.delegate = delegate
    app.run()
}
