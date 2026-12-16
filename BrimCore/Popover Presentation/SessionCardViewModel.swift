/// The focus layout's first card: who the session is, how full its context is, and what fills it.
public struct SessionCardViewModel: Equatable, Sendable {
    public let header: SessionHeaderViewModel
    public let fill: FillViewModel
    public let bar: SegmentedContextBarViewModel
    /// None while the parts are unknown, and once the session has overflowed.
    public let legend: PartsLegendViewModel?

    public init(header: SessionHeaderViewModel, fill: FillViewModel, bar: SegmentedContextBarViewModel, legend: PartsLegendViewModel?) {
        self.header = header
        self.fill = fill
        self.bar = bar
        self.legend = legend
    }
}

/// Responding, shown as a pill on the card and with a dot in the list, or the status as text.
public enum SessionStatus: Equatable, Sendable {
    case responding(String)
    case text(String)
}

/// The card's header: the app, the avatar, the title and its rename field.
public struct SessionHeaderViewModel: Equatable, Sendable {
    public let key: Session.Key
    public let appName: String
    public let avatar: AvatarViewModel
    public let title: String
    public let titleToolTip: String
    /// What the rename field starts with: the session's name, empty without one.
    public let name: String
    public let namePlaceholder: String
    /// The title is replaced by the rename field.
    public let isRenaming: Bool
    public let deviceLine: String
    public let status: SessionStatus
    public let actionsAccessibilityLabel: String
    public let actions: [SessionMenuItem]
    /// Why relaunching the app from the actions menu failed, for VoiceOver to announce; the lists show it.
    public let relaunchFailure: String?

    public init(
        key: Session.Key, appName: String, avatar: AvatarViewModel, title: String, titleToolTip: String, name: String, namePlaceholder: String,
        isRenaming: Bool, deviceLine: String, status: SessionStatus, actionsAccessibilityLabel: String, actions: [SessionMenuItem],
        relaunchFailure: String? = nil
    ) {
        self.key = key
        self.appName = appName
        self.avatar = avatar
        self.title = title
        self.titleToolTip = titleToolTip
        self.name = name
        self.namePlaceholder = namePlaceholder
        self.isRenaming = isRenaming
        self.deviceLine = deviceLine
        self.status = status
        self.actionsAccessibilityLabel = actionsAccessibilityLabel
        self.actions = actions
        self.relaunchFailure = relaunchFailure
    }
}

/// An item of a session's actions menu or context menu.
public struct SessionMenuItem: Equatable, Sendable {
    /// What choosing the item does.
    public enum Action: Equatable, Sendable {
        case rename
        case clearName
        case relaunch(AppRelaunchTarget)
    }

    public let action: Action
    public let title: String
    public let isEnabled: Bool

    public init(action: Action, title: String, isEnabled: Bool = true) {
        self.action = action
        self.title = title
        self.isEnabled = isEnabled
    }
}

/// An app's initials on one of the avatar colours.
public struct AvatarViewModel: Equatable, Sendable {
    public let initials: String
    /// Below `SessionWording.avatarColorCount`.
    public let colorIndex: Int

    public init(initials: String, colorIndex: Int) {
        self.initials = initials
        self.colorIndex = colorIndex
    }
}

/// The big number and the counts beside it, one accessibility element.
public struct FillViewModel: Equatable, Sendable {
    /// The big number.
    public enum Amount: Equatable, Sendable {
        /// The whole percentage with its sign, as the locale writes it.
        case percent(String)
        /// Shown with a warning triangle.
        case full(String)
        case unknown(String)
    }

    public let amount: Amount
    /// The whole percentage, which rolls as it changes; none when full or unknown.
    public let percent: Int?
    /// Colours the amount.
    public let level: ContextBudget.Level
    public let counts: String
    /// The token count within `counts`, shown in semibold.
    public let countsEmphasis: String
    /// The token count's value, which rolls as it changes; none when unknown.
    public let tokens: Int?
    public let badge: ExactnessBadgeViewModel
    public let tokensLeft: NumberViewModel?
    public let accessibilityLabel: String

    public init(
        amount: Amount, percent: Int?, level: ContextBudget.Level, counts: String, countsEmphasis: String, tokens: Int?,
        badge: ExactnessBadgeViewModel, tokensLeft: NumberViewModel?, accessibilityLabel: String
    ) {
        self.amount = amount
        self.percent = percent
        self.tokens = tokens
        self.level = level
        self.counts = counts
        self.countsEmphasis = countsEmphasis
        self.badge = badge
        self.tokensLeft = tokensLeft
        self.accessibilityLabel = accessibilityLabel
    }
}

/// How a token number was obtained, as a small capsule.
public struct ExactnessBadgeViewModel: Equatable, Sendable {
    /// None when there is no number; drawn like `estimated`.
    public let exactness: Event.Exactness?
    /// Upper-cased for the locale.
    public let text: String
    public let toolTip: String
    public let accessibilityLabel: String

    public init(exactness: Event.Exactness?, text: String, toolTip: String, accessibilityLabel: String) {
        self.exactness = exactness
        self.text = text
        self.toolTip = toolTip
        self.accessibilityLabel = accessibilityLabel
    }
}

/// A token number shown without a badge, whose exactness is in its tooltip and accessibility label.
public struct NumberViewModel: Equatable, Sendable {
    public let text: String
    /// The number's value, which rolls as it changes.
    public let value: Int
    public let toolTip: String
    public let accessibilityLabel: String

    public init(text: String, value: Int, toolTip: String, accessibilityLabel: String) {
        self.text = text
        self.value = value
        self.toolTip = toolTip
        self.accessibilityLabel = accessibilityLabel
    }
}

/// The focus card's context bar: the parts, one fill or stripes, with the thresholds marked.
public struct SegmentedContextBarViewModel: Equatable, Sendable {
    /// What the bar is filled with.
    public enum Fill: Equatable, Sendable {
        /// The parts other than the free space, each its share of the whole context.
        case parts([Part])
        /// Without parts: the fill, 0 when unknown, in the level's colour; drawn clamped to the bar.
        case single(Double)
        /// A window that ran out of context.
        case stripes
    }

    /// A part and its share of the whole context.
    public struct Part: Equatable, Sendable {
        public let part: SessionInsights.Part
        public let fraction: Double

        public init(part: SessionInsights.Part, fraction: Double) {
            self.part = part
            self.fraction = fraction
        }
    }

    /// A threshold's mark on the bar.
    public struct Marker: Equatable, Sendable {
        /// Coloured amber for `warning`, red for `critical`.
        public let level: ContextBudget.Level
        public let position: Double
        public let label: String

        public init(level: ContextBudget.Level, position: Double, label: String) {
            self.level = level
            self.position = position
            self.label = label
        }
    }

    public let fill: Fill
    public let level: ContextBudget.Level
    public let markers: [Marker]
    public let accessibilityLabel: String

    public init(fill: Fill, level: ContextBudget.Level, markers: [Marker], accessibilityLabel: String) {
        self.fill = fill
        self.level = level
        self.markers = markers
        self.accessibilityLabel = accessibilityLabel
    }
}

/// The context's parts with their counts, in two columns, and how the setup parts were counted.
public struct PartsLegendViewModel: Equatable, Sendable {
    /// A part with its count.
    public struct Entry: Equatable, Sendable {
        public let part: SessionInsights.Part
        public let label: String
        public let tokens: NumberViewModel

        public init(part: SessionInsights.Part, label: String, tokens: NumberViewModel) {
            self.part = part
            self.label = label
            self.tokens = tokens
        }
    }

    public let entries: [Entry]
    /// Shown when a setup part is listed.
    public let note: String?

    public init(entries: [Entry], note: String?) {
        self.entries = entries
        self.note = note
    }
}
