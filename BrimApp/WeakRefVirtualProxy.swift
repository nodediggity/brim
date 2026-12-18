import BrimCore

/// Lets a presenter reach its window without keeping it, since the window keeps the presenter through its actions.
@MainActor
final class WeakRefVirtualProxy<T: AnyObject> {
    private weak var object: T?

    init(_ object: T) {
        self.object = object
    }
}

extension WeakRefVirtualProxy: InspectorWindowView where T: InspectorWindowView {
    func display(_ viewModel: InspectorWindowViewModel) { object?.display(viewModel) }
}

extension WeakRefVirtualProxy: CompareWindowView where T: CompareWindowView {
    func display(_ viewModel: CompareWindowViewModel) { object?.display(viewModel) }
}

extension WeakRefVirtualProxy: SettingsView where T: SettingsView {
    func display(_ viewModel: SettingsViewModel) { object?.display(viewModel) }
}
