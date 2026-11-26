import Foundation

public enum AppNameWording {
    public static func appName(_ name: String?, pid: Int, locale: Locale) -> String {
        name ?? localized("pid \(String(pid))", table: "Shared", locale: locale)
    }
}
