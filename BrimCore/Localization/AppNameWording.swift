import Foundation

/// An app's name, else `pid N`, wherever a session's app is named.
public enum AppNameWording {
    public static func appName(_ name: String?, pid: Int, locale: Locale) -> String {
        name ?? localized("pid \(String(pid))", table: "Shared", locale: locale)
    }
}
