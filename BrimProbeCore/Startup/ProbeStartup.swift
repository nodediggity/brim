import Foundation

/// How the probe starts in its process: the runtime it's on, whether its guards let it run, and what it rebinds.
public enum ProbeStartup {
    /// The Simulator's runtime, which the app can't override.
    public static let runtimeKey = "SIMULATOR_RUNTIME_VERSION"

    /// Rebinds the selected runtime's hooked initialisers unless a guard refuses, and returns the status to report.
    public static func start(
        environment: [String: String], systemVersion: String, symbolTable: String, bundlePath: String, hooks: some ProbeHooks
    ) -> ProbeEvent.Status {
        let version = environment[runtimeKey].flatMap { $0.isEmpty ? nil : $0 } ?? systemVersion
        let runtime = "iOS \(version)"
        let table = try? ProbeSymbolTable(json: Data(symbolTable.utf8))
        let decision = ProbeGuard.decide(environment: environment, runtime: version, tableRuntimes: table?.runtimes.map(\.runtime) ?? [])
        if case .disable(let reason) = decision {
            return .init(state: .disabled, detail: reason, runtime: runtime)
        }
        if let selection = table?.select(runtime: version) {
            hooks.rebind(selection.runtime.hooked, inImagesUnder: bundlePath)
        }
        return .init(state: .hooked, runtime: runtime)
    }
}
