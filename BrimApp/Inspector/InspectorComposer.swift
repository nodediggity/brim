import BrimCore
import Cocoa

/// Builds the inspector window. It's presented as it's shown and on each refresh while it shows, its view switch going to
/// the inspector, Compare… to the Compare window on the inspected session, and Export to a save panel on the window.
@MainActor
enum InspectorComposer {
    static func window(
        tracking: Tracking, dependencies: AppDependencies, showCompareWindow: @escaping () -> Void, showPrivacySettings: @escaping () -> Void = {}
    ) -> InspectorWindowController {
        let window = InspectorWindowController()
        window.orderFront = dependencies.orderFront
        let presenter = InspectorPresenter(window: WeakRefVirtualProxy(window), host: dependencies.hostModel)
        window.present = { [weak tracking] in
            if let tracking { presenter.present(tracking.inspectorState) }
        }
        window.viewSwitch.onView = { [weak tracking] in tracking?.inspector.setView($0) }
        window.content.onOpenPrivacySettings = showPrivacySettings
        window.compare.onPress = { [weak tracking] in
            tracking?.compareInspectedInWindow()
            showCompareWindow()
        }
        window.export.onPress = { [weak tracking, weak window] in
            guard let tracking else { return }
            ExportComposer.export(
                { await tracking.export(inspected: true, view: $0, locale: $1) }, dependencies: dependencies, window: window?.window)
        }
        return window
    }
}
