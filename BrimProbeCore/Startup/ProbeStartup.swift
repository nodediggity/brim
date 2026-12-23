import Foundation

/// How the probe starts in its process: the runtime it's on, whether its guards let it run, and what it rebinds.
public enum ProbeStartup {
    /// The Simulator's runtime, which the app can't override.
    static let runtimeKey = "SIMULATOR_RUNTIME_VERSION"
    /// Set to `0`, the error hook stays out and overflows aren't reported.
    static let throwHookKey = "BRIM_PROBE_THROW_HOOK"

    /// Rebinds the selected runtime's hooked initialisers and installs the error hook unless a guard refuses,
    /// and returns the status to report.
    public static func start(
        environment: [String: String], platform: ProbePlatform, systemVersion: String, symbolTable: String, bundlePath: String,
        hooks: some ProbeHooks,
        log: some ProbeLog
    ) -> ProbeEvent.Status {
        let version = environment[runtimeKey].flatMap { $0.isEmpty ? nil : $0 } ?? systemVersion
        let runtime = "\(platform.rawValue) \(version)"
        let table = Result { try ProbeSymbolTable(json: Data(symbolTable.utf8)) }
        let tableRuntimes = (try? table.get())?.runtimes.map(\.runtime) ?? []
        if case .disable(let reason) = ProbeGuard.decide(environment: environment, platform: platform, runtime: version, tableRuntimes: tableRuntimes)
        {
            log.notice("Brim probe disabled: \(reason)")
            return .init(state: .disabled, detail: reason, runtime: runtime)
        }
        var (state, detail) = rebind(table, runtime: version, bundlePath: bundlePath, hooks: hooks, log: log)
        if environment[throwHookKey] == "0" {
            log.notice("throw hook off (\(throwHookKey)=0): overflows aren't reported")
        } else if tableRuntimes.isEmpty {
            // The guards had no runtimes to check this one against, so it may be a major the hook isn't proven on.
        } else if !hooks.installThrowHook() {
            state = .degraded
            detail += "; overflow reporting off: the Swift runtime has no usable _swift_willThrow"
        }
        return .init(state: state, detail: detail, runtime: runtime)
    }

    private static func rebind(
        _ table: Result<ProbeSymbolTable, any Error>, runtime version: String, bundlePath: String, hooks: some ProbeHooks, log: some ProbeLog
    ) -> (ProbeEvent.Status.State, String) {
        let selection: ProbeSymbolTable.Selection
        do {
            guard let selected = try table.get().select(runtime: version) else {
                return (.degraded, "the symbol table has no runtimes")
            }
            selection = selected
        } catch {
            return (.degraded, "unreadable symbol table: \(error)")
        }
        let entry = "table \(selection.runtime.runtime)" + (selection.isExact ? "" : " used for \(version)")
        let symbols = Array(selection.runtime.hooked.prefix(hooks.slotCount))
        let rebindings = zip(symbols, hooks.rebind(symbols, inImagesUnder: bundlePath))
        for (symbol, rebinding) in rebindings {
            log.notice("rebind \(symbol.name): \(rebinding.pointers) pointer(s)")
        }
        let missing = rebindings.filter { $0.1 == .notFound }.map(\.0.name)
        let refused = rebindings.filter { $0.1 == .refused }.map(\.0.name)
        let patched = rebindings.filter { $0.1.pointers > 0 }.map(\.0.name)
        if !missing.isEmpty {
            return (.degraded, "symbol not found: \(missing.joined(separator: ", ")) (\(entry))")
        }
        if !refused.isEmpty {
            return (.degraded, "not hooked: \(refused.joined(separator: ", ")) (\(entry))")
        }
        if patched.isEmpty {
            return (.degraded, "no LanguageModelSession initialiser imports found in the app (\(entry))")
        }
        return (.hooked, "\(patched.joined(separator: ", ")) (\(entry))")
    }
}
