import Foundation

/// How a session is named and described wherever it is shown.
public enum SessionWording {
    /// The user's name for the session, else `Session <number> · <start time>`, the time in the locale's short style.
    public static func title(of session: Session, number: Int?, name: String?, locale: Locale, calendar: Calendar) -> String {
        if let name { return name }
        let style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        let time = Date(timeIntervalSince1970: session.startedAt / 1000).formatted(style)
        guard let number else { return popoverLocalized("Session · \(time)", locale: locale) }
        return popoverLocalized("Session \(number) · \(time)", locale: locale)
    }

    /// The session's simulator with its runtime, the start of its UDID when the simulator isn't listed, or the Mac.
    public static func deviceLine(of session: Session, simulators: [SimulatorDevice], locale: Locale) -> String {
        guard let udid = session.key.processID.udid else { return popoverLocalized("This Mac", locale: locale) }
        guard let device = simulators.first(where: { $0.udid == udid }) else {
            return popoverLocalized("Simulator \(String(udid.prefix(8)))", locale: locale)
        }
        return popoverLocalized("\(device.name) · \(device.runtime.description)", locale: locale)
    }

    /// `now` under 5 seconds, then whole seconds, minutes or hours, rounded down; a later timestamp is `now`.
    public static func timeSince(_ timestamp: Double, now: Double, locale: Locale) -> String {
        let seconds = Int(max(0, now - timestamp) / 1000)
        switch seconds {
        case ..<5: return popoverLocalized("now", locale: locale)
        case ..<60: return popoverLocalized("\(seconds)s ago", locale: locale)
        case ..<3_600: return popoverLocalized("\(seconds / 60)m ago", locale: locale)
        default: return popoverLocalized("\(seconds / 3_600)h ago", locale: locale)
        }
    }

    /// How many colours an avatar can take.
    public static let avatarColorCount = 5

    /// The avatar's colour, stable across launches: a 32-bit DJB2 hash of the bundle id, else the app name, by Unicode scalar.
    public static func avatarColorIndex(bundleID: String?, appName: String) -> Int {
        let hash = (bundleID ?? appName).unicodeScalars.reduce(UInt32(5381)) { $0 &* 33 &+ $1.value }
        return Int(hash % UInt32(avatarColorCount))
    }
}
