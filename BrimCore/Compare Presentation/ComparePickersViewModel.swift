/// Compare's two run pickers, the runs they offer, the swap between them, and the note shown instead of a comparison.
public struct ComparePickersViewModel: Equatable, Sendable {
    /// One picker: its badge, and its run or the ask for one.
    public struct Picker: Equatable, Sendable {
        public let badge: String
        public let title: String
        public let detail: String?
        /// The detail's tokens' exactness.
        public let detailToolTip: String?
        /// The chosen run, which its menu ticks.
        public let chosen: Session.Key?
        public let accessibilityLabel: String
        public let accessibilityValue: String

        public var isChosen: Bool { chosen != nil }
    }

    /// A run in the pickers' menu.
    public struct Entry: Equatable, Sendable {
        public let key: Session.Key
        public let title: String
        public let detail: String

        public init(key: Session.Key, title: String, detail: String) {
            self.key = key
            self.title = title
            self.detail = detail
        }
    }

    public let a: Picker
    public let b: Picker
    public let entries: [Entry]
    public let swapToolTip: String
    public let swapAccessibilityLabel: String
    /// Shown instead of the comparison; `nil` when two different runs are chosen.
    public let note: String?
}
