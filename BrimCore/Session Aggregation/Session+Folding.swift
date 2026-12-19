extension Session {
    /// Folds in another source's report of the same session: what this session holds wins, and what it lacks is filled.
    mutating func foldIn(_ copy: Session) {
        sources.formUnion(copy.sources)
        startedAt = min(startedAt, copy.startedAt)
        lastActivity = max(lastActivity, copy.lastActivity)
        bundleID = bundleID ?? copy.bundleID
        process = process ?? copy.process
        model = model ?? copy.model
        contextSize = contextSize ?? copy.contextSize
        toolCount = toolCount ?? copy.toolCount
        instructionsTokens = instructionsTokens ?? copy.instructionsTokens
        toolDefinitionsTokens = toolDefinitionsTokens ?? copy.toolDefinitionsTokens
        outputFormatTokens = outputFormatTokens ?? copy.outputFormatTokens
        setupMeasured = setupMeasured || copy.setupMeasured
        endedAt = endedAt ?? copy.endedAt
        overflow = Overflow.folding(overflow, copy.overflow)
        // The close matches first, so a request that merely overlaps can't take another's place.
        let held = requests
        let isClose = { (request: Request) in held.contains { $0.isSameRequest(as: request) } }
        let (close, others) = (copy.requests.filter(isClose), copy.requests.filter { !isClose($0) })
        for request in close + others {
            resolve(request, reportedUnderOwnKey: false)
        }
        for (alias, id) in copy.requestAliases {
            requestAliases[alias] = storedID(for: id)
        }
        if let copyMeasurement = copy.contextMeasurement {
            offerFolded(copyMeasurement)
        }
    }

    /// A measurement from one of the copy's requests is offered through the request it merged into.
    private mutating func offerFolded(_ measurement: ContextMeasurement) {
        guard case .request(let id) = measurement.basis, let request = request(id) else { return offer(measurement) }
        offerMeasurement(of: request)
    }
}
