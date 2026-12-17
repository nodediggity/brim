/// One session on its own: the session card, then the overflow or the turns left, then the recent requests.
public struct FocusViewModel: Equatable, Sendable {
    /// The overflow, or the turns left.
    public enum Outlook: Equatable, Sendable {
        case overflow(OverflowCardViewModel)
        case turnsLeft(TurnsLeftCardViewModel)
    }

    public let session: SessionCardViewModel
    /// None while no estimate exists, unless the session overflowed.
    public let outlook: Outlook?
    /// None until the session has a request.
    public let requests: RecentRequestsViewModel?

    public init(session: SessionCardViewModel, outlook: Outlook?, requests: RecentRequestsViewModel?) {
        self.session = session
        self.outlook = outlook
        self.requests = requests
    }
}

/// Text with parts set in bold or italic, each found in it by its text.
public struct StyledText: Equatable, Sendable {
    public let text: String
    public let bold: [String]
    public let italic: [String]

    public init(text: String, bold: [String] = [], italic: [String] = []) {
        self.text = text
        self.bold = bold
        self.italic = italic
    }
}

/// How many more requests fit at the session's pace, an estimate.
public struct TurnsLeftCardViewModel: Equatable, Sendable {
    public let text: StyledText
    /// The turns in the text, which roll as they change.
    public let turns: Int
    public let badge: ExactnessBadgeViewModel
    public let toolTip: String
    public let accessibilityLabel: String

    public init(text: StyledText, turns: Int, badge: ExactnessBadgeViewModel, toolTip: String, accessibilityLabel: String) {
        self.text = text
        self.turns = turns
        self.badge = badge
        self.toolTip = toolTip
        self.accessibilityLabel = accessibilityLabel
    }
}

/// What ran out of context, by how much, and what to try.
public struct OverflowCardViewModel: Equatable, Sendable {
    /// The needed count against the window, its exactness in its tooltip and accessibility label.
    public struct Needed: Equatable, Sendable {
        public let text: StyledText
        public let toolTip: String
        public let accessibilityLabel: String
        /// Shown in red when the needed count is over the window.
        public let over: String?

        public init(text: StyledText, toolTip: String, accessibilityLabel: String, over: String?) {
            self.text = text
            self.toolTip = toolTip
            self.accessibilityLabel = accessibilityLabel
            self.over = over
        }
    }

    /// What to try after an overflow.
    public struct Advice: Equatable, Sendable {
        public let text: String
        public let tips: [String]

        public init(text: String, tips: [String]) {
            self.text = text
            self.tips = tips
        }
    }

    public let title: String
    public let needed: Needed?
    /// Shown, secondary, when the framework gave no needed count.
    public let unknownNeeded: String?
    public let advice: Advice?
    public let openInspectorTitle: String

    public init(title: String, needed: Needed?, unknownNeeded: String?, advice: Advice?, openInspectorTitle: String) {
        self.title = title
        self.needed = needed
        self.unknownNeeded = unknownNeeded
        self.advice = advice
        self.openInspectorTitle = openInspectorTitle
    }
}

/// The newest requests, newest first, with how each grew the context.
public struct RecentRequestsViewModel: Equatable, Sendable {
    /// One request.
    public struct Row: Equatable, Sendable {
        /// How long it took, or that it's still waiting.
        public enum Time: Equatable, Sendable {
            case duration(String)
            /// Shown as a spinner.
            case responding
        }

        /// How the request grew the context.
        public enum Growth: Equatable, Sendable {
            /// The first measured request's total, captioned.
            case setup(String, caption: String)
            /// The turn that grew the context most, highlighted.
            case largest(String)
            case plain(String)
            case unknown(String)
            /// The request ended with an error, so it grew nothing.
            case failed(String)
        }

        public let number: String
        public let input: String
        public let cached: String
        public let output: String
        public let time: Time
        public let growth: Growth
        /// The exactness of the row's counts; none without counts.
        public let toolTip: String?
        public let accessibilityLabel: String

        public init(
            number: String, input: String, cached: String, output: String, time: Time, growth: Growth, toolTip: String?, accessibilityLabel: String
        ) {
            self.number = number
            self.input = input
            self.cached = cached
            self.output = output
            self.time = time
            self.growth = growth
            self.toolTip = toolTip
            self.accessibilityLabel = accessibilityLabel
        }
    }

    /// The table's exactness badge and note.
    public struct Footer: Equatable, Sendable {
        /// Labels the table's token numbers: the exactness of the newest request with counts.
        public let badge: ExactnessBadgeViewModel
        public let note: String?

        public init(badge: ExactnessBadgeViewModel, note: String?) {
            self.badge = badge
            self.note = note
        }
    }

    public let title: String
    public let order: String
    public let columns: [String]
    public let rows: [Row]
    /// None until a request has counts.
    public let footer: Footer?

    public init(title: String, order: String, columns: [String], rows: [Row], footer: Footer?) {
        self.title = title
        self.order = order
        self.columns = columns
        self.rows = rows
        self.footer = footer
    }
}
