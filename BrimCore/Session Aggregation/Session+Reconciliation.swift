extension Session {
    /// Folds in another source's report of the same session: what this session holds wins, and what it lacks is filled.
    mutating func absorb(_ merged: Session) {
        sources.formUnion(merged.sources)
        startedAt = min(startedAt, merged.startedAt)
        lastActivity = max(lastActivity, merged.lastActivity)
        bundleID = bundleID ?? merged.bundleID
        process = process ?? merged.process
        model = model ?? merged.model
        contextSize = contextSize ?? merged.contextSize
        toolCount = toolCount ?? merged.toolCount
        instructionsTokens = instructionsTokens ?? merged.instructionsTokens
        toolDefinitionsTokens = toolDefinitionsTokens ?? merged.toolDefinitionsTokens
        outputFormatTokens = outputFormatTokens ?? merged.outputFormatTokens
        setupMeasured = setupMeasured || merged.setupMeasured
        endedAt = endedAt ?? merged.endedAt
        overflow = Overflow.folding(overflow, merged.overflow)
        if let mergedContext = merged.context {
            offer(mergedContext)
        }
        for request in merged.requests {
            resolve(request, reportedUnderOwnKey: false)
        }
        for (alias, id) in merged.requestAliases {
            requestAliases[alias] = storedID(for: id)
        }
    }
}
