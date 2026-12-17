import Foundation

/// Words the conversation card from the session's timeline.
public enum ConversationPresenter {
    public static func map(session: Session, budget: ContextBudget, locale: Locale) -> ConversationViewModel {
        let timeline = SessionTimeline(session: session, budget: budget)
        var rows = setupRows(of: timeline, locale: locale)
        for (index, turn) in timeline.turns.enumerated() {
            rows += turnRows(turn, isLast: index == timeline.turns.count - 1, needed: session.overflow?.tokenCount, locale: locale)
        }
        let total = TokenWording.count(session.contextTokens, locale: locale)
        let title = inspectorLocalized("Context used", locale: locale)
        let exactness = session.contextMeasurement?.exactness
        return ConversationViewModel(
            title: inspectorLocalized("Conversation, in order", locale: locale),
            key: [
                .init(exactness: .exact, title: inspectorLocalized("Exact", locale: locale)),
                .init(exactness: .counted, title: inspectorLocalized("Counted", locale: locale)),
                .init(exactness: .estimated, title: inspectorLocalized("Estimate", locale: locale)),
            ],
            longTag: inspectorLocalized("long", locale: locale),
            rows: rows,
            total: .init(
                title: title, value: total, tokens: session.contextTokens, mark: TokenWording.badge(for: exactness, locale: locale),
                accessibilityLabel: session.contextTokens == nil
                    ? inspectorLocalized("\(title), unknown", locale: locale)
                    : spoken(title, total, exactness: exactness, locale: locale)),
            caption: timeline.turns.contains(where: \.includesSetup)
                ? inspectorLocalized(
                    "Prompts include the framework's per-turn overhead. The first also carries the session's setup (instructions, tools, output format) until the probe has measured it.",
                    locale: locale)
                : nil)
    }

    private static func setupRows(of timeline: SessionTimeline, locale: Locale) -> [ConversationViewModel.Row] {
        let tools =
            timeline.toolCount == 1
            ? inspectorLocalized("Tool description", locale: locale)
            : inspectorLocalized("Tool descriptions (\(timeline.toolCount ?? 0))", locale: locale)
        let parts: [(SessionInsights.Part, String, Int?)] = [
            (.instructions, PartWording.title(.instructions, locale: locale), timeline.instructions),
            (.toolDefinitions, tools, timeline.toolDefinitions),
            (.outputFormat, PartWording.title(.outputFormat, locale: locale), timeline.outputFormat),
        ]
        return parts.compactMap { part, title, tokens in
            tokens.map { row(.part(part), title, TokenWording.count($0, locale: locale), exactness: .counted, locale: locale) }
        }
    }

    private static func turnRows(_ turn: SessionTimeline.Turn, isLast: Bool, needed: Int?, locale: Locale) -> [ConversationViewModel.Row] {
        if turn.ranOutOfContext {
            let title = inspectorLocalized("Request \(turn.number) ran out of context", locale: locale)
            let count = needed.map { TokenWording.count($0, locale: locale) }
            return [
                ConversationViewModel.Row(
                    swatch: .warning, title: title, value: count.map { inspectorLocalized("needed \($0)", locale: locale) } ?? TokenWording.missing,
                    isFailure: true, mark: nil,
                    accessibilityLabel: count.map {
                        inspectorLocalized("Request \(turn.number) ran out of context, needed \($0) tokens", locale: locale)
                    }
                        ?? title)
            ]
        }
        if turn.failed {
            let title = inspectorLocalized("Request \(turn.number) failed", locale: locale)
            return [
                ConversationViewModel.Row(
                    swatch: .warning, title: title, value: TokenWording.missing, isFailure: true, mark: nil, accessibilityLabel: title)
            ]
        }
        if turn.prompt == nil, turn.response == nil {
            return [
                ConversationViewModel.Row(
                    swatch: .part(.earlierTurns), title: inspectorLocalized("Request \(turn.number)", locale: locale), value: TokenWording.missing,
                    mark: TokenWording.badge(for: nil, locale: locale),
                    accessibilityLabel: inspectorLocalized("Request \(turn.number), no token counts", locale: locale))
            ]
        }
        let promptTitle =
            turn.includesSetup
            ? inspectorLocalized("Setup + prompt \(turn.number)", locale: locale)
            : inspectorLocalized("Prompt \(turn.number)", locale: locale)
        let responseTitle = inspectorLocalized("Response \(turn.number)", locale: locale)
        let prompt = TokenWording.count(turn.prompt, locale: locale)
        let response = TokenWording.count(turn.response, locale: locale)
        guard isLast else {
            return [
                row(
                    .part(.earlierTurns), inspectorLocalized("\(promptTitle) · \(responseTitle)", locale: locale),
                    inspectorLocalized("\(prompt) · \(response)", locale: locale), exactness: turn.exactness, isLong: turn.isLongPrompt,
                    locale: locale)
            ]
        }
        return [
            row(.part(.earlierTurns), promptTitle, prompt, exactness: turn.exactness, isLong: turn.isLongPrompt, locale: locale),
            row(.part(.latestResponse), responseTitle, response, exactness: turn.exactness, locale: locale),
        ]
    }

    private static func row(
        _ swatch: ConversationViewModel.Swatch, _ title: String, _ value: String, exactness: Event.Exactness?, isLong: Bool = false, locale: Locale
    ) -> ConversationViewModel.Row {
        var spoken = spoken(title, value, exactness: exactness, locale: locale)
        if isLong { spoken = inspectorLocalized("\(spoken), long", locale: locale) }
        return ConversationViewModel.Row(
            swatch: swatch, title: title, value: value, isLong: isLong, mark: TokenWording.badge(for: exactness, locale: locale),
            accessibilityLabel: spoken)
    }

    private static func spoken(_ title: String, _ value: String, exactness: Event.Exactness?, locale: Locale) -> String {
        inspectorLocalized("\(title), \(value) tokens, \(TokenWording.text(for: exactness, locale: locale))", locale: locale)
    }
}
