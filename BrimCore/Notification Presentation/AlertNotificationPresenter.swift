import Foundation

/// Words an alert as a notification.
public enum AlertNotificationPresenter {
    public static func notification(
        for alert: ThresholdAlerts.Alert, of session: Session, number: Int?, name: String?, locale: Locale, calendar: Calendar
    ) -> AlertNotification {
        let appName = AppNameWording.appName(session.appName, pid: session.key.processID.pid, locale: locale)
        let title = SessionWording.title(of: session, number: number, name: name, locale: locale, calendar: calendar)
        return switch alert.kind {
        case .critical:
            AlertNotification(
                identifier: identifier(alert),
                title: localized("\(appName) is at \(percent(alert.fill, locale: locale)) of its context", locale: locale),
                body: localized(
                    "\(title) · \(tokens(alert.contextMeasurement, locale: locale)) / \(TokenWording.count(alert.contextSize, locale: locale)) tokens. It's past the critical level.",
                    locale: locale),
                session: alert.session)
        case .exceeded:
            AlertNotification(
                identifier: identifier(alert), title: localized("\(appName) ran out of context", locale: locale),
                body: exceededBody(
                    title: title, needed: alert.needed.map { TokenWording.count($0, locale: locale) },
                    size: (session.overflowWindowSize ?? alert.contextSize).map { TokenWording.count($0, locale: locale) }, locale: locale),
                session: alert.session)
        }
    }

    private static func exceededBody(title: String, needed: String?, size: String?, locale: Locale) -> String {
        switch (needed, size) {
        case (let needed?, let size?): localized("\(title) · a request needed \(needed) tokens; the window holds \(size).", locale: locale)
        case (nil, let size?): localized("\(title) · a request exceeded the \(size)-token window.", locale: locale)
        case (_, nil): localized("\(title) · a request exceeded the context window.", locale: locale)
        }
    }

    /// The key's description is also what the user's names are kept under, so it's stable across launches.
    private static func identifier(_ alert: ThresholdAlerts.Alert) -> String {
        switch alert.kind {
        case .critical: "\(alert.session)-critical"
        case .exceeded: "\(alert.session)-exceeded"
        }
    }

    private static func tokens(_ measurement: Session.ContextMeasurement?, locale: Locale) -> String {
        let count = TokenWording.count(measurement?.tokens, locale: locale)
        return measurement?.exactness == .estimated ? localized("about \(count)", locale: locale) : count
    }

    private static func percent(_ fill: Double?, locale: Locale) -> String {
        fill.map { TokenWording.percent($0, locale: locale) } ?? TokenWording.missing
    }

    private static func localized(_ value: String.LocalizationValue, locale: Locale) -> String {
        BrimCore.localized(value, table: "Notifications", locale: locale)
    }
}
