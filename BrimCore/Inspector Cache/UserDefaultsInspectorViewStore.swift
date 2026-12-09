import Foundation

/// Keeps the inspector's view in the user's defaults.
@MainActor
public final class UserDefaultsInspectorViewStore: InspectorViewStore {
    private let defaults: UserDefaults
    private static let key = "inspectorView"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> InspectorView {
        defaults.string(forKey: Self.key).flatMap(InspectorView.init(rawValue:)) ?? .tokens
    }

    public func save(_ view: InspectorView) {
        defaults.set(view.rawValue, forKey: Self.key)
    }
}
