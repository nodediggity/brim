import BrimCore

final class InspectorViewStoreSpy: InspectorViewStore {
    private let view: InspectorView
    private(set) var saved: [InspectorView] = []

    init(view: InspectorView = .tokens) {
        self.view = view
    }

    func load() -> InspectorView { view }

    func save(_ view: InspectorView) {
        saved.append(view)
    }
}
