/// The Settings window's three tabs, worded.
public struct SettingsViewModel: Equatable, Sendable {
    /// A slider's row.
    public struct Threshold: Equatable, Sendable {
        public let title: String
        public let percent: Int
        public let range: ClosedRange<Int>
        public let value: String

        public init(title: String, percent: Int, range: ClosedRange<Int>, value: String) {
            self.title = title
            self.percent = percent
            self.range = range
            self.value = value
        }
    }

    /// The notifications section's switch.
    public struct Notifications: Equatable, Sendable {
        public let title: String
        public let switchTitle: String
        public let description: String
        public let enabled: Bool
        /// Shown while the switch is on and the user denied Brim notifications in System Settings.
        public let deniedCaption: String?
    }

    /// The Context budget tab.
    public struct Budget: Equatable, Sendable {
        public let warning: Threshold
        public let critical: Threshold
        public let restoreDefaultsTitle: String
        public let footer: String
        public let notifications: Notifications
    }

    /// The editor for the log predicate.
    public struct Predicate: Equatable, Sendable {
        public let title: String
        public let inUse: String
        /// What Use default puts in the editor.
        public let builtIn: String
        public let useDefaultTitle: String
        public let applyTitle: String
        public let isChecking: Bool
        public let problem: String?
        public let footer: String

        /// Only a predicate other than the one in use, and not while one is being checked.
        public func canApply(_ draft: String) -> Bool {
            !isChecking && draft != inUse
        }
    }

    /// The Sources tab.
    public struct Sources: Equatable, Sendable {
        public let title: String
        public let logTitle: String
        public let logDescription: String
        public let logEnabled: Bool
        public let probeTitle: String
        public let probeDescription: String
        public let probeEnabled: Bool
        public let predicate: Predicate
    }

    /// The stepper's row.
    public struct RetentionStepper: Equatable, Sendable {
        public let title: String
        public let days: Int
        public let range: ClosedRange<Int>
        public let value: String

        public init(title: String, days: Int, range: ClosedRange<Int>, value: String) {
            self.title = title
            self.days = days
            self.range = range
            self.value = value
        }
    }

    /// A row with a title and its value.
    public struct Row: Equatable, Sendable {
        public let title: String
        public let value: String

        public init(title: String, value: String) {
            self.title = title
            self.value = value
        }
    }

    /// The confirmation before deleting all data.
    public struct Confirmation: Equatable, Sendable {
        public let title: String
        public let message: String
        public let deleteTitle: String
        public let cancelTitle: String

        public init(title: String, message: String, deleteTitle: String, cancelTitle: String) {
            self.title = title
            self.message = message
            self.deleteTitle = deleteTitle
            self.cancelTitle = cancelTitle
        }
    }

    /// The Privacy & data tab: the capture switch, closed by the footer, then the history.
    public struct Data: Equatable, Sendable {
        public let privacyTitle: String
        public let captureTitle: String
        public let captureDescription: String
        public let captureEnabled: Bool
        public let title: String
        public let retention: RetentionStepper
        public let storedAtTitle: String
        public let storedAt: String
        public let storedAtHelp: String
        /// Only when a launch restored events or found unreadable lines.
        public let restored: Row?
        public let deleteTitle: String
        public let confirmation: Confirmation
        public let footer: String
    }

    public let tabTitles: [String]
    public let budget: Budget
    public let sources: Sources
    public let data: Data
}

extension SettingsViewModel.Predicate {
    /// The problem, when it's new since `old` or a check has just ended with it again, for VoiceOver to announce;
    /// nothing when there was nothing before.
    public func announcements(since old: SettingsViewModel.Predicate?) -> [String] {
        guard let old, let problem, !isChecking, problem != old.problem || old.isChecking else { return [] }
        return [problem]
    }
}
