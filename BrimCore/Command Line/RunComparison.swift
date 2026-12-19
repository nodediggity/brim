import Foundation

/// Words how two saved runs' sessions differ, the first of one against the first of the other and so on.
enum RunComparisonPresenter {
    static func text(before: [Session], after: [Session], locale: Locale) -> String {
        let pairs = Array(zip(before, after))
        var blocks: [[String]] = pairs.enumerated().map { index, pair in
            let title = pairs.count > 1 ? [commandLocalized("Session \(index + 1)", locale: locale)] : []
            return title + lines(for: SessionComparison(a: pair.0, b: pair.1, budget: .default), locale: locale)
        }
        if before.count != after.count {
            blocks.append([
                commandLocalized("The runs have \(before.count) and \(after.count) sessions; only those in both were compared.", locale: locale)
            ])
        }
        return blocks.map { $0.joined(separator: "\n") }.joined(separator: "\n\n")
    }

    private static func lines(for comparison: SessionComparison, locale: Locale) -> [String] {
        let shown = ComparisonPresenter.map(comparison, budget: .default, locale: locale)
        let headings = ["#", commandLocalized("Before", locale: locale), commandLocalized("After", locale: locale), "Δ"]
        let rows = shown.table.rows.map { [$0.number, $0.a, $0.b, $0.delta] }
        let runs = [
            [commandLocalized("Before", locale: locale), shown.a.context, shown.a.fill, shown.a.caption ?? ""],
            [commandLocalized("After", locale: locale), shown.b.context, shown.b.fill, shown.b.caption ?? ""],
        ]
        let difference = [shown.difference.value, shown.difference.percent].compactMap(\.self).joined(separator: ", ")
        var lines = runs.map { run in "  " + run.filter { !$0.isEmpty }.joined(separator: " · ") }
        lines.append("  " + commandLocalized("Difference: \(difference)", locale: locale))
        lines += shown.difference.lines.map { "  " + $0 }
        lines += ["", commandLocalized("Input tokens per request", locale: locale)]
        return [commandLocalized("Context used", locale: locale)] + lines + TextTable.lines([headings] + rows)
    }
}

/// The JSON a comparison is printed as.
enum RunComparisonFile {
    private struct Document: Encodable {
        struct Side: Encodable {
            var contextUsed: Int?
            var contextSize: Int?
            var exactness: Event.Exactness?
            var requests: Int
            var overflowed: Bool
            var failedRequest: Int?
        }

        struct Request: Encodable {
            var number: Int
            var before: Int?
            var after: Int?
            var difference: Int?
        }

        struct Comparison: Encodable {
            /// Both sides are as they were after this many measured requests.
            var comparedRequests: Int
            var before: Side
            var after: Side
            var difference: Int?
            var inputPerRequest: [Request]
        }

        var format = "brim-comparison"
        var version = 1
        var sessionsBefore: Int
        var sessionsAfter: Int
        var sessions: [Comparison]
    }

    static func encoded(before: [Session], after: [Session]) throws -> Data {
        let comparisons = zip(before, after).map { SessionComparison(a: $0, b: $1, budget: .default) }
        return try SessionSummary.encoded(
            Document(
                sessionsBefore: before.count, sessionsAfter: after.count,
                sessions: comparisons.map { comparison in
                    Document.Comparison(
                        comparedRequests: comparison.comparedRequests, before: side(comparison.a), after: side(comparison.b),
                        difference: comparison.difference?.count,
                        inputPerRequest: comparison.rows.map {
                            Document.Request(number: $0.number, before: $0.inputA?.count, after: $0.inputB?.count, difference: $0.delta?.count)
                        })
                }))
    }

    private static func side(_ side: SessionComparison.Side) -> Document.Side {
        Document.Side(
            contextUsed: side.context?.count, contextSize: side.contextSize, exactness: side.context?.exactness, requests: side.requests,
            overflowed: side.overflowed, failedRequest: side.failedRequest)
    }
}
