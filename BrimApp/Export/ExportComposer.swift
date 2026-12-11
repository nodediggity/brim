import BrimCore
import Cocoa

/// Runs an export from the tracking through the save panel, alert and Finder that the dependencies give.
@MainActor
enum ExportComposer {
    static func export(
        _ prepare: @escaping @MainActor (Locale) async throws -> PreparedExport?, tracking: Tracking, dependencies: AppDependencies,
        window: NSWindow? = nil, locale: Locale = .current
    ) {
        let view = dependencies.exportView(window)
        Task { await ExportFlow.run(prepare: { try await prepare(locale) }, write: { try await tracking.writeExport($0, to: $1, locale: locale) }, view: view, locale: locale) }
    }
}
