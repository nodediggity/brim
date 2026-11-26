import Foundation

extension Bundle {
    /// The framework's own bundle, which holds its string catalogs and the event store's model.
    static let brimCore = Bundle(for: BundleToken.self)
}

private final class BundleToken {}
