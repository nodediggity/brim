import Foundation

/// Words a source's problem for the header.
public enum SourceProblemWording {
    public static func description(of problem: SourceHealth.Problem, locale: Locale, home: URL) -> String {
        switch problem {
        case .unreadableFile(let name, let reason):
            popoverLocalized("Can't read \(name): \(reason)", locale: locale)
        case .undecodableLines(let count, let firstLine):
            popoverLocalized("Skipped \(count) lines that didn't decode, starting at line \(firstLine).", locale: locale)
        case .simulatorsNotListed(let reason):
            popoverLocalized("Can't list simulators: \(reason)", locale: locale)
        case .unrecognisedLogLines(let count, let last):
            popoverLocalized("\(count) unrecognised Foundation Models log lines; last: \(last)", locale: locale)
        case .logFormatNotUnderstood:
            popoverLocalized("Foundation Models log lines are arriving, but none could be read. The log's format may have changed.", locale: locale)
        case .probeDegraded(let app, let detail):
            probeDegraded(in: app ?? popoverLocalized("an app", locale: locale), detail: detail, locale: locale)
        case .probeOff(let app, let detail):
            probeOff(in: app ?? popoverLocalized("an app", locale: locale), detail: detail, locale: locale)
        case .unreadableProbeLines(let count):
            popoverLocalized("\(count) unreadable probe lines", locale: locale)
        case .socketPathTooLong(let path, let limit):
            popoverLocalized("The socket path is longer than \(limit) bytes: \(HomePathWording.path(path, home: home))", locale: locale)
        case .socketDirectoryNotCreated(let directory, let reason):
            popoverLocalized("Couldn't create \(HomePathWording.path(directory, home: home)): \(reason)", locale: locale)
        case .anotherBrimListening(let path):
            popoverLocalized("Another Brim is already listening on \(HomePathWording.path(path, home: home)).", locale: locale)
        case .socketPathTaken(let path):
            popoverLocalized("Something other than a socket is at \(HomePathWording.path(path, home: home)).", locale: locale)
        case .socketNotSetUp(let reason):
            popoverLocalized("Couldn't set up the socket: \(reason)", locale: locale)
        }
    }

    private static func probeDegraded(in app: String, detail: String?, locale: Locale) -> String {
        guard let detail else { return popoverLocalized("Probe in \(app) is degraded.", locale: locale) }
        return popoverLocalized("Probe in \(app): \(detail)", locale: locale)
    }

    private static func probeOff(in app: String, detail: String?, locale: Locale) -> String {
        guard let detail else { return popoverLocalized("Probe off in \(app).", locale: locale) }
        return popoverLocalized("Probe off in \(app): \(detail)", locale: locale)
    }
}
