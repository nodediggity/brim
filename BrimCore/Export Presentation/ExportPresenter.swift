import Foundation

/// Words the save panel and the failure alert.
public enum ExportPresenter {
    public static func panel(app: String?, title: String, hasText: Bool, locale: Locale) -> ExportPanelViewModel {
        ExportPanelViewModel(
            title: exportLocalized("Export Session", locale: locale),
            message: exportLocalized("Saves a folder with the session's events (.ndjson) and a readable summary (.summary.json).", locale: locale),
            suggestedName: ExportFileNames.suggestedName(app: app, title: title),
            includeTextTitle: hasText ? exportLocalized("Include captured text", locale: locale) : nil)
    }

    public static func failure(_ error: any Error, locale: Locale) -> ExportAlertViewModel {
        let message =
            (error as? SessionExportError) == .nothingStored
            ? exportLocalized("Brim has no stored events for this session. History is kept for the retention period only.", locale: locale)
            : error.localizedDescription
        return ExportAlertViewModel(title: exportLocalized("Couldn't export the session", locale: locale), message: message)
    }
}
