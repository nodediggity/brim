//
//  main.swift
//  BrimApp
//
//  Created by gordon on 21/11/2026.
//

import Cocoa

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
