import Foundation

/// Words the save panel and the failure alert.
public enum ExportPresenter {
    public static func panel(app: String?, title: String, locale: Locale) -> ExportPanelViewModel {
        ExportPanelViewModel(
            title: exportLocalized("Export Session", locale: locale),
            message: exportLocalized("Saves the session's events (.ndjson) and a readable summary (.summary.json) next to it.", locale: locale),
            suggestedName: ExportFileNames.suggestedName(app: app, title: title))
    }

    public static func failure(_ error: any Error, locale: Locale) -> ExportAlertViewModel {
        let message = (error as? SessionExportError) == .nothingStored
            ? exportLocalized("Brim has no stored events for this session. History is kept for the retention period only.", locale: locale)
            : error.localizedDescription
        return ExportAlertViewModel(title: exportLocalized("Couldn't export the session", locale: locale), message: message)
    }
}
