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

    /// The session's simulator, or the Mac.
    public static func deviceLine(of session: Session, simulators: [SimulatorDevice], locale: Locale) -> String {
        guard let udid = session.key.processID.udid else { return popoverLocalized("This Mac", locale: locale) }
        return simulatorTitle(udid: udid, device: simulators.first { $0.udid == udid }, locale: locale)
    }

    /// The simulator with its runtime, else the start of its UDID when the simulator isn't listed.
    static func simulatorTitle(udid: String, device: SimulatorDevice?, locale: Locale) -> String {
        device.map { deviceName($0, locale: locale) } ?? popoverLocalized("Simulator \(String(udid.prefix(8)))", locale: locale)
    }

    static func deviceName(_ device: SimulatorDevice, locale: Locale) -> String {
        popoverLocalized("\(device.name) · \(device.runtime.description)", locale: locale)
    }

    /// Responding while a live session waits for a response, else the ended wording once it ended, else the time since
    /// its activity.
    static func status(of session: Session, now: Double, locale: Locale, ended: (_ ago: String) -> String) -> SessionStatus {
        if session.isResponding(now: now) { return .responding(popoverLocalized("Responding", locale: locale)) }
        let ago = timeSince(session.lastActivity, now: now, locale: locale)
        return .text(session.hasEnded ? ended(ago) : ago)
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

    public static func appName(_ name: String?, pid: Int, locale: Locale) -> String {
        name ?? popoverLocalized("pid \(String(pid))", locale: locale)
    }

    public static func initials(of name: String) -> String {
        let capitals = name.filter(\.isUppercase)
        if capitals.count >= 2 { return String(capitals.prefix(2)) }
        let words = name.split { !$0.isLetter && !$0.isNumber }
        if words.count >= 2 { return String(words.prefix(2).compactMap(\.first)).uppercased() }
        return name.prefix(2).uppercased()
    }

    static func avatar(bundleID: String?, appName: String) -> AvatarViewModel {
        AvatarViewModel(initials: initials(of: appName), colorIndex: avatarColorIndex(bundleID: bundleID, appName: appName))
    }
}
