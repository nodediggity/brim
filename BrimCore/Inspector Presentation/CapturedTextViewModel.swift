/// The inspector's Captured text panel: how to turn capture on, or each request's captured prompt and response.
public enum CapturedTextViewModel: Equatable, Sendable {
    /// A dashed panel saying capture is off, with a link to the Privacy & data settings.
    public struct Off: Equatable, Sendable {
        public let title: String
        public let message: String
        public let openSettingsTitle: String

        public init(title: String, message: String, openSettingsTitle: String) {
            self.title = title
            self.message = message
            self.openSettingsTitle = openSettingsTitle
        }
    }

    /// A card listing the requests with text, or saying how to capture some.
    public struct On: Equatable, Sendable {
        public let title: String
        /// Only while no request has text.
        public let emptyText: String?
        public let rows: [Row]

        public init(title: String, emptyText: String?, rows: [Row]) {
            self.title = title
            self.emptyText = emptyText
            self.rows = rows
        }
    }

    /// A request with text, collapsed to its number and a one-line preview.
    public struct Row: Equatable, Sendable {
        public let number: String
        public let preview: String
        public let passages: [Passage]
        /// Only when the probe cut a field.
        public let truncation: String?

        public init(number: String, preview: String, passages: [Passage], truncation: String?) {
            self.number = number
            self.preview = preview
            self.passages = passages
            self.truncation = truncation
        }
    }

    /// A titled, selectable block of captured text.
    public struct Passage: Equatable, Sendable {
        public let title: String
        public let text: String

        public init(title: String, text: String) {
            self.title = title
            self.text = text
        }
    }

    case off(Off)
    case on(On)
}
