import BrimCore
import Cocoa

/// Runs an export through the save panel, alert and Finder that the dependencies give.
@MainActor
enum ExportComposer {
    static func export(
        _ run: @escaping @MainActor (any ExportView, Locale) async -> Void, dependencies: AppDependencies, window: NSWindow? = nil,
        locale: Locale = .current
    ) {
        let view = dependencies.exportView(window)
        Task { await run(view, locale) }
    }
}
