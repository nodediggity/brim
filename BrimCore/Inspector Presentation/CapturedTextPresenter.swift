import Foundation

/// Words the Captured text panel from the session's requests and the capture setting.
public enum CapturedTextPresenter {
    public static func map(session: Session, captureText: Bool, locale: Locale) -> CapturedTextViewModel {
        guard captureText else {
            return .off(
                .init(
                    title: inspectorLocalized("Text capture is off.", locale: locale),
                    message: inspectorLocalized(
                        "Turn it on in Settings to see prompts and responses here. Everything stays on this Mac.", locale: locale),
                    openSettingsTitle: inspectorLocalized("Open Privacy Settings", locale: locale)))
        }
        let rows = session.requests.enumerated().compactMap { index, request in
            request.text.map { row($0, number: index + 1, locale: locale) }
        }
        let emptyText =
            rows.isEmpty
            ? inspectorLocalized(
                "Capture is on. Relaunch the app with the probe (the ⋯ menu in Brim's popover) to capture this session's prompts and responses.",
                locale: locale)
            : nil
        return .on(.init(session: session.key, title: inspectorLocalized("Captured text", locale: locale), emptyText: emptyText, rows: rows))
    }

    private static func row(_ text: Event.RequestText, number: Int, locale: Locale) -> CapturedTextViewModel.Row {
        let passages = [
            text.prompt.map { CapturedTextViewModel.Passage(title: inspectorLocalized("Prompt", locale: locale), text: $0) },
            text.response.map { CapturedTextViewModel.Passage(title: inspectorLocalized("Response", locale: locale), text: $0) },
        ].compactMap(\.self)
        let limit = Event.RequestText.limit.formatted(.number.locale(locale))
        let preview = oneLine(text.prompt ?? text.response ?? "")
        return CapturedTextViewModel.Row(
            number: "#\(number)", preview: preview, accessibilityLabel: inspectorLocalized("Request \(number): \(preview)", locale: locale),
            passages: passages,
            truncation: text.truncated ? inspectorLocalized("Cut to \(limit) characters per field.", locale: locale) : nil)
    }

    private static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}
