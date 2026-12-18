import BrimCore
import Cocoa

/// Runs an export through the save panel, alert and Finder that the dependencies give.
@MainActor
enum ExportComposer {
    /// The task ends with the export.
    @discardableResult
    static func export(
        _ run: @escaping @MainActor (any ExportView, Locale) async -> Void, dependencies: AppDependencies, window: NSWindow? = nil,
        locale: Locale = .current
    ) -> Task<Void, Never> {
        let view = dependencies.exportView(window)
        return Task.immediate { await run(view, locale) }
    }
}
