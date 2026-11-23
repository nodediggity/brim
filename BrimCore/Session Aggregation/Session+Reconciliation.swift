extension Session {
    /// Whether this session, rather than `other`, is kept when the two are folded into one: the one the probe reported,
    /// else the one a `session.started` announced, else the one that started first, else the one whose key sorts first.
    func isKept(over other: Session) -> Bool {
        let probe = sources.contains(.probe), otherProbe = other.sources.contains(.probe)
        if probe != otherProbe { return probe }
        if isImplicit != other.isImplicit { return !isImplicit }
        if startedAt != other.startedAt { return startedAt < other.startedAt }
        return key.description < other.key.description
    }
}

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
        if overflow?.tokenCount == nil, let mergedOverflow = merged.overflow {
            overflow = mergedOverflow
        }
        if let mergedContext = merged.context {
            offer(mergedContext)
        }
        for request in merged.requests {
            resolve(request, isOwn: false)
        }
        for (alias, id) in merged.requestAliases {
            requestAliases[alias] = requestAliases[id] ?? id
        }
    }
}
