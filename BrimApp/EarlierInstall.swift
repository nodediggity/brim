import Foundation

/// Brings the store and settings of a Brim installed under its earlier bundle identifier into this one, once. It only
/// reads the earlier container, and keeps whatever this install already has.
enum EarlierInstall {
    static let bundleIdentifier = "sh.brim.app"
    static let doneKey = "broughtOverEarlierInstall"
    private static let settingsKeys: Set = ["settings", "sessionNames", "inspectorView"]
    private static let windowFramePrefix = "NSWindow Frame "

    enum Outcome: Equatable {
        case alreadyDone, nothingToBring, broughtOver
    }

    static func bringOver(
        from container: URL, storeDirectory: URL, defaults: UserDefaults, fileManager: FileManager = .default
    ) throws -> Outcome {
        guard !defaults.bool(forKey: doneKey) else { return .alreadyDone }
        let data = container.appending(path: "Data", directoryHint: .isDirectory)
        let broughtStore = try bringOverStore(
            from: data.appending(path: "Library/Application Support/Brim/events", directoryHint: .isDirectory), to: storeDirectory,
            fileManager: fileManager)
        let broughtSettings = bringOverSettings(
            from: data.appending(path: "Library/Preferences/\(bundleIdentifier).plist"), to: defaults)
        defaults.set(true, forKey: doneKey)
        return broughtStore || broughtSettings ? .broughtOver : .nothingToBring
    }

    private static func bringOverStore(from earlier: URL, to storeDirectory: URL, fileManager: FileManager) throws -> Bool {
        guard fileManager.fileExists(atPath: earlier.path),
            !fileManager.fileExists(atPath: storeDirectory.appending(path: "events.sqlite").path)
        else { return false }
        try fileManager.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
        for item in try fileManager.contentsOfDirectory(at: earlier, includingPropertiesForKeys: nil) {
            let destination = storeDirectory.appending(path: item.lastPathComponent)
            if fileManager.fileExists(atPath: destination.path) { try fileManager.removeItem(at: destination) }
            try fileManager.copyItem(at: item, to: destination)
        }
        return true
    }

    private static func bringOverSettings(from preferences: URL, to defaults: UserDefaults) -> Bool {
        guard let data = try? Data(contentsOf: preferences),
            let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return false }
        let brought = values.filter { key, _ in
            (settingsKeys.contains(key) || key.hasPrefix(windowFramePrefix)) && defaults.object(forKey: key) == nil
        }
        for (key, value) in brought { defaults.set(value, forKey: key) }
        return !brought.isEmpty
    }
}
