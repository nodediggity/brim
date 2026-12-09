/// Keeps the inspector's view between launches.
@MainActor
public protocol InspectorViewStore: AnyObject {
    /// Tokens when nothing was saved or what was saved can't be read.
    func load() -> InspectorView

    func save(_ view: InspectorView)
}
