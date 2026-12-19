import Foundation

/// Words what `brim watch` sees, a line for each request that finishes and each session that runs out of context.
enum WatchPresenter {
    static func line(for event: Event, in session: Session, locale: Locale) -> String? {
        let app = AppNameWording.appName(session.appName, pid: session.key.processID.pid, locale: locale)
        switch event.payload {
        case .contextExceeded:
            return commandLocalized("\(app) · ran out of context", locale: locale)
        case .requestCompleted(let completed):
            guard let index = session.requests.firstIndex(where: { $0.id == completed.request }) else { return nil }
            let request = session.requests[index]
            let name = commandLocalized("request \(index + 1)", locale: locale)
            let duration = DurationWording.duration(request.timing?.durationMs, locale: locale)
            guard request.usage?.effectiveTotal != nil else {
                let outcome = request.failed ? commandLocalized("failed", locale: locale) : commandLocalized("not measured", locale: locale)
                return [app, name, outcome, duration].joined(separator: " · ")
            }
            let tokens = commandLocalized(
                "\(TokenWording.count(request.usage?.input, locale: locale)) in, \(TokenWording.count(request.usage?.output, locale: locale)) out",
                locale: locale)
            let context = RunReportPresenter.context(after: request, in: session, locale: locale)
            return [app, name, tokens, commandLocalized("context \(context)", locale: locale), duration].joined(separator: " · ")
        default:
            return nil
        }
    }
}
