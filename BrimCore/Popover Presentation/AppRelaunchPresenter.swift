import Foundation

/// Words an app's Relaunch with Probe button, its failure line and its menu item.
enum AppRelaunchPresenter {
    static func map(_ target: AppRelaunchTarget, inputs: PopoverInputs) -> AppRelaunchViewModel {
        let locale = inputs.locale
        let relaunch = popoverLocalized("Relaunch with Probe", locale: locale)
        let failure: String? =
            if case .failed(let error) = inputs.relaunches.states[target.process] {
                RelaunchWording.failure(error, locale: locale)
            } else {
                nil
            }
        let (state, label, toolTip): (AppRelaunchViewModel.State, String, String?) =
            if isRunning(target, inputs: inputs) {
                (.running, popoverLocalized("Relaunching with Probe", locale: locale), nil)
            } else if let reason = unavailability(of: target, inputs: inputs) {
                (.unavailable, relaunch, RelaunchWording.unavailable(reason, locale: locale))
            } else {
                (
                    .available, relaunch,
                    popoverLocalized(
                        "Relaunch with Probe: terminates the app and launches it again with Brim's probe for per-request detail",
                        locale: locale)
                )
            }
        return AppRelaunchViewModel(
            target: target, state: state, accessibilityLabel: label, toolTip: toolTip, failure: failure,
            dismissTitle: popoverLocalized("Dismiss", locale: locale))
    }

    /// Enabled only when the app can be relaunched and isn't relaunching.
    static func menuItem(_ target: AppRelaunchTarget, appName: String, inputs: PopoverInputs) -> SessionMenuItem {
        SessionMenuItem(
            action: .relaunch(target), title: popoverLocalized("Relaunch \(appName) with Probe", locale: inputs.locale),
            isEnabled: !isRunning(target, inputs: inputs) && unavailability(of: target, inputs: inputs) == nil)
    }

    private static func isRunning(_ target: AppRelaunchTarget, inputs: PopoverInputs) -> Bool {
        if case .running = inputs.relaunches.states[target.process] { true } else { false }
    }

    private static func unavailability(of target: AppRelaunchTarget, inputs: PopoverInputs) -> RelaunchUnavailable? {
        inputs.relaunches.unavailability(of: target.process, bundleID: target.bundleID, simulators: inputs.simulators)
    }
}
