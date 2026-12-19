/// The most context a run's sessions may use: a number of tokens, or a share of each session's window.
public enum ContextLimit: Sendable, Hashable {
    case tokens(Int)
    case percent(Int)

    /// Reads `3000` or `75%`; a percentage is from 1 to 100.
    public init?(_ text: String) {
        let isPercent = text.hasSuffix("%")
        guard let number = Int(isPercent ? text.dropLast() : text[...]), number > 0 else { return nil }
        guard isPercent else {
            self = .tokens(number)
            return
        }
        guard number <= 100 else { return nil }
        self = .percent(number)
    }

    /// `nil` when the window's size is needed and unknown.
    func allows(tokens: Int, of contextSize: Int?) -> Bool? {
        switch self {
        case .tokens(let limit): tokens <= limit
        case .percent(let limit): ContextBudget.fill(tokens: tokens, contextSize: contextSize).map { $0 * 100 <= Double(limit) }
        }
    }
}

extension ContextLimit: CustomStringConvertible {
    public var description: String {
        switch self {
        case .tokens(let count): "\(count)"
        case .percent(let share): "\(share)%"
        }
    }
}
