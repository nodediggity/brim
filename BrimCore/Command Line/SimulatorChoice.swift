/// Picks the booted simulator a command uses.
enum SimulatorChoice {
    /// `wanted` is a name or a UDID; without it, the only one booted.
    static func choose(_ wanted: String?, from devices: [SimulatorDevice]) throws(CommandFailure) -> SimulatorDevice {
        let booted = devices.filter(\.isBooted)
        guard let first = booted.first else { throw .noSimulatorBooted }
        guard let wanted else {
            guard booted.count == 1 else { throw .severalSimulatorsBooted(booted.map(\.name).sorted()) }
            return first
        }
        let matches = booted.filter { $0.udid.caseInsensitiveCompare(wanted) || $0.name.caseInsensitiveCompare(wanted) }
        guard let match = matches.first else { throw .simulatorNotBooted(wanted) }
        guard matches.count == 1 else { throw .ambiguousSimulator(wanted) }
        return match
    }
}

extension String {
    fileprivate func caseInsensitiveCompare(_ other: String) -> Bool {
        lowercased() == other.lowercased()
    }
}
