import BrimCore

/// Answers loads with stubbed names, and records every save.
@MainActor
final class SessionNamesStoreSpy: SessionNamesStore {
    var stubbedNames = SessionNames()
    private(set) var loadCount = 0
    private(set) var savedNames: [SessionNames] = []

    func load() -> SessionNames {
        loadCount += 1
        return stubbedNames
    }

    func save(_ names: SessionNames) {
        savedNames.append(names)
    }
}
