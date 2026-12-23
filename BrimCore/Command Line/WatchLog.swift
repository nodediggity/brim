import Foundation

/// Words what `brim watch` sees as lines that are only ever added to, each launch of an app under a heading of its own.
struct WatchLog {
    /// One app on one simulator or on the Mac, whose launches are numbered and compared with each other.
    private struct App: Hashable {
        var udid: String?
        var name: String
    }

    private struct RequestPlace: Hashable {
        var session: Int
        var request: Int
    }

    private struct Run {
        var heading: String
        /// In the order they were first seen, so a session's number never changes once printed.
        var sessions: [Session.Key] = []
        var contexts: [RequestPlace: Int] = [:]
        var previous: ProcessID?
    }

    /// The smallest change from the last run that's shown, as responses vary from run to run anyway.
    private static let smallestShownChange = 0.1

    private let limit: ContextLimit?
    private let locale: Locale
    private let timeZone: TimeZone
    private var runs: [ProcessID: Run] = [:]
    private var launches: [App: [ProcessID]] = [:]
    /// What the last line printed was about.
    private var current: (process: ProcessID, session: Int)?

    init(limit: ContextLimit?, locale: Locale, timeZone: TimeZone) {
        self.limit = limit
        self.locale = locale
        self.timeZone = timeZone
    }

    /// What to print for an event that `session` has already taken in. `device` is the simulator as named, or this Mac.
    mutating func lines(for event: Event, in session: Session, device: String?) -> [String] {
        let process = session.key.processID
        switch event.payload {
        case .contextExceeded:
            let place = place(of: session, device: device)
            return place.headings + ["  " + commandLocalized("ran out of context", locale: locale)]
        case .requestCompleted(let completed):
            guard let request = session.request(completed.request), let index = session.requests.firstIndex(of: request) else { return [] }
            let (headings, number) = place(of: session, device: device)
            let place = RequestPlace(session: number, request: index + 1)
            let notes = [change(to: request, at: place, in: process), excess(of: request, in: session)].compactMap(\.self)
            runs[process]?.contexts[place] = request.usage?.effectiveTotal
            return headings + [([row(for: request, number: index + 1, in: session)] + notes).joined(separator: Self.gap)]
        default:
            return []
        }
    }

    /// The session's number in its run, and the headings it needs when the last line was about something else.
    private mutating func place(of session: Session, device: String?) -> (headings: [String], session: Int) {
        let process = session.key.processID
        var run = runs[process] ?? newRun(of: session, device: device)
        if !run.sessions.contains(session.key) { run.sessions.append(session.key) }
        runs[process] = run
        let number = (run.sessions.firstIndex(of: session.key) ?? 0) + 1

        var headings: [String] = []
        if current?.process != process {
            headings = (current == nil ? [] : [""]) + [run.heading]
        }
        // A run's first session goes without saying until there's another.
        let assumed = current.flatMap { $0.process == process ? $0.session : nil } ?? 1
        if number != assumed {
            headings.append("  " + commandLocalized("Session \(number)", locale: locale))
        }
        current = (process, number)
        return (headings, number)
    }

    private mutating func newRun(of session: Session, device: String?) -> Run {
        let process = session.key.processID
        let name = AppNameWording.appName(session.appName, pid: process.pid, locale: locale)
        let app = App(udid: process.udid, name: session.bundleID ?? name)
        let previous = launches[app]?.last
        launches[app, default: []].append(process)
        let start = Date(timeIntervalSince1970: (session.requests.first?.startedAt ?? session.startedAt) / 1000)
        let heading = [
            name, device, commandLocalized("run \(launches[app]?.count ?? 1)", locale: locale),
            start.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: locale, timeZone: timeZone)),
        ]
        return Run(heading: heading.compactMap(\.self).joined(separator: " · "), previous: previous)
    }
}

extension WatchLog {
    private static let gap = "   "

    private func row(for request: Session.Request, number: Int, in session: Session) -> String {
        let number = padded(RequestWording.number(number, locale: locale), to: 3)
        let duration = padded(DurationWording.duration(request.timing?.durationMs, locale: locale), to: 7)
        let input = commandLocalized("\(TokenWording.count(request.usage?.input, locale: locale)) in", locale: locale)
        let output = commandLocalized("\(TokenWording.count(request.usage?.output, locale: locale)) out", locale: locale)
        let context = padded(RunReportPresenter.context(after: request, in: session, locale: locale), to: 11)
        let measured = [padded(input, to: 8), padded(output, to: 9), commandLocalized("context \(context)", locale: locale)].joined(
            separator: Self.gap)
        guard request.usage?.effectiveTotal == nil else { return [number, measured, duration].joined(separator: Self.gap) }
        let outcome = request.failed ? commandLocalized("failed", locale: locale) : commandLocalized("not measured", locale: locale)
        return [number, outcome.padding(toLength: max(measured.count, outcome.count), withPad: " ", startingAt: 0), duration]
            .joined(separator: Self.gap)
    }

    private func change(to request: Session.Request, at place: RequestPlace, in process: ProcessID) -> String? {
        guard let total = request.usage?.effectiveTotal, let previous = runs[process]?.previous,
            let before = runs[previous]?.contexts[place], before > 0,
            abs(Double(total - before)) >= Double(before) * Self.smallestShownChange
        else { return nil }
        let change = (total - before).formatted(.number.sign(strategy: .always()).locale(locale))
        return commandLocalized("\(change) context", locale: locale)
    }

    private func excess(of request: Session.Request, in session: Session) -> String? {
        guard let limit, let total = request.usage?.effectiveTotal, limit.allows(tokens: total, of: session.contextSize) == false else { return nil }
        return commandLocalized("over \(limit.description)", locale: locale)
    }

    private func padded(_ text: String, to width: Int) -> String {
        String(repeating: " ", count: max(0, width - text.count)) + text
    }
}
