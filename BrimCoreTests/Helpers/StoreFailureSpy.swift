@MainActor
final class StoreFailureSpy {
    private(set) var errors: [any Error] = []

    func report(_ error: any Error) {
        errors.append(error)
    }
}
