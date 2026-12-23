import Foundation

/// Words a finished run for the terminal.
enum RunReportPresenter {
    static func text(of report: RunReport, bundleID: String, includeText: Bool, locale: Locale) -> String {
        let requests = report.sessions.reduce(0) { $0 + $1.requests.count }
        let app = report.sessions.lazy.compactMap(\.appName).first ?? bundleID
        let place = report.device.map { CommandWording.simulator($0, locale: locale) } ?? CommandWording.thisMac(locale: locale)
        let heading = [app, place, commandLocalized("\(requests) requests", locale: locale)].compactMap(\.self).joined(separator: " · ")
        var blocks = [[heading]]
        for (index, session) in report.sessions.enumerated() {
            let title = report.sessions.count > 1 ? [commandLocalized("Session \(index + 1)", locale: locale)] : []
            blocks.append(title + table(of: session, locale: locale))
            if includeText { blocks += capturedText(of: session, locale: locale) }
        }
        if report.ending == .quiet {
            blocks.append([commandLocalized("Stopped after 10 quiet seconds. Use --requests to say how many requests to wait for.", locale: locale)])
        }
        blocks.append([verdict(of: report, locale: locale)])
        return blocks.map { $0.joined(separator: "\n") }.joined(separator: "\n\n")
    }

    private static func table(of session: Session, locale: Locale) -> [String] {
        let headings = [
            "#", commandLocalized("Input", locale: locale), commandLocalized("Output", locale: locale), commandLocalized("Context", locale: locale),
            commandLocalized("Time", locale: locale),
        ]
        let rows = session.requests.enumerated().map { index, request in
            [
                RequestWording.number(index + 1, locale: locale), TokenWording.count(request.usage?.input, locale: locale),
                TokenWording.count(request.usage?.output, locale: locale), context(after: request, in: session, locale: locale),
                DurationWording.duration(request.timing?.durationMs, locale: locale),
            ]
        }
        return TextTable.lines([headings] + rows)
    }

    /// The tokens and how full they make the context. Only counts that aren't exact say what they are.
    static func context(after request: Session.Request, in session: Session, locale: Locale) -> String {
        guard let usage = request.usage, let total = usage.effectiveTotal else {
            return request.failed ? commandLocalized("failed", locale: locale) : TokenWording.missing
        }
        let fill = ContextBudget.fill(tokens: total, contextSize: session.contextSize).map { "(\(TokenWording.percent($0, locale: locale)))" }
        let exactness = usage.exactness == .exact ? nil : TokenWording.text(for: usage.exactness, locale: locale)
        return [TokenWording.count(total, locale: locale), fill, exactness].compactMap(\.self).joined(separator: " ")
    }

    private static func capturedText(of session: Session, locale: Locale) -> [[String]] {
        session.requests.enumerated().flatMap { index, request in
            [
                request.text?.prompt.map { [commandLocalized("Request \(index + 1), prompt:", locale: locale), $0] },
                request.text?.response.map { [commandLocalized("Request \(index + 1), response:", locale: locale), $0] },
            ].compactMap(\.self)
        }
    }

    private static func verdict(of report: RunReport, locale: Locale) -> String {
        let reason = reason(for: report, locale: locale)
        return report.verdict == .passed
            ? commandLocalized("PASSED  \(reason)", locale: locale) : commandLocalized("FAILED  \(reason)", locale: locale)
    }

    private static func reason(for report: RunReport, locale: Locale) -> String {
        switch report.verdict {
        case .passed, .overLimit:
            let peak = fullest(report)
            guard let limit = report.limit else { return commandLocalized("the most context used was \(peak(locale))", locale: locale) }
            return commandLocalized("the most context used was \(peak(locale)); the limit is \(limit.description)", locale: locale)
        case .overflowed: return commandLocalized("a session ran out of context", locale: locale)
        case .requestFailed: return commandLocalized("a request failed", locale: locale)
        case .unmeasured: return commandLocalized("not every request could be measured", locale: locale)
        }
    }

    /// The session that came nearest its limit, or used the most tokens when the limit is in tokens.
    private static func fullest(_ report: RunReport) -> (Locale) -> String {
        let bySize: (Session) -> Double = { session in
            if case .percent = report.limit { return ContextBudget.fill(tokens: session.peakContext, contextSize: session.contextSize) ?? 0 }
            return Double(session.peakContext ?? 0)
        }
        let session = report.sessions.max { bySize($0) < bySize($1) }
        return { locale in
            let tokens = TokenWording.count(session?.peakContext, locale: locale)
            guard let fill = ContextBudget.fill(tokens: session?.peakContext, contextSize: session?.contextSize) else { return tokens }
            return "\(tokens) (\(TokenWording.percent(fill, locale: locale)))"
        }
    }
}
