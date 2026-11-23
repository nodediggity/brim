import BrimCore

/// The trip planner: five exact requests in a 4096-token context, totals 1277, 1526, 1798, 2086 and 2618.
let tripPlanner = [exact(1121, 156), exact(1355, 171), exact(1610, 188), exact(1872, 214), exact(2476, 142)]

/// A count of tokens with its exactness.
func tokens(_ count: Int, _ exactness: Event.Exactness = .exact) -> SessionInsights.Tokens {
    SessionInsights.Tokens(count: count, exactness: exactness)
}

/// A part of the context with its count and exactness.
func segment(_ part: SessionInsights.Part, _ count: Int, _ exactness: Event.Exactness = .exact) -> SessionInsights.Segment {
    SessionInsights.Segment(part: part, tokens: tokens(count, exactness))
}

/// The trip planner's overflow at `timestamp`: 4308 tokens needed in its 4096-token context.
func overflow(at timestamp: Double) -> Session.Overflow {
    Session.Overflow(tokenCount: 4308, contextSize: 4096, timestamp: timestamp)
}
