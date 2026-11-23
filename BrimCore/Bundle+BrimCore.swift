import Foundation

extension Bundle {
    /// The framework's own bundle, which holds its string catalogs and the demo file.
    static var brimCore: Bundle { Bundle(for: BundleToken.self) }
}

private final class BundleToken {}
