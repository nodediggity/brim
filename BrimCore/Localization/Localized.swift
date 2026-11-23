import Foundation

/// `value` from one of BrimCore's string catalogs, with its arguments formatted for `locale`.
func localized(_ value: String.LocalizationValue, table: String, locale: Locale) -> String {
    String(localized: value, table: table, bundle: Bundle(for: BundleToken.self), locale: locale)
}

private final class BundleToken {}
