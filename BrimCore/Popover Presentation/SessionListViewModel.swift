/// Several live sessions: the summary tiles over the grouped list.
public struct OverviewViewModel: Equatable, Sendable {
    public let tiles: [SummaryTileViewModel]
    public let groups: [SimulatorGroupViewModel]

    public init(tiles: [SummaryTileViewModel], groups: [SimulatorGroupViewModel]) {
        self.tiles = tiles
        self.groups = groups
    }
}

/// A count of sessions over its caption, one accessibility element; a button that filters the list when enabled.
public struct SummaryTileViewModel: Equatable, Sendable {
    public let number: String
    /// The number's value, which rolls as it changes.
    public let count: Int
    public let caption: String
    /// In red, on red.
    public let isAlert: Bool
    public let accessibilityLabel: String
    /// The filter a click chooses; `nil` lists every session.
    public let selects: SessionFilter?
    /// Outlined, as the filter in use.
    public let isChosen: Bool
    public let isEnabled: Bool
    /// What a click does, when enabled.
    public let accessibilityHint: String?

    public init(
        number: String, count: Int, caption: String, isAlert: Bool, accessibilityLabel: String, selects: SessionFilter?, isChosen: Bool,
        isEnabled: Bool, accessibilityHint: String?
    ) {
        self.number = number
        self.count = count
        self.caption = caption
        self.isAlert = isAlert
        self.accessibilityLabel = accessibilityLabel
        self.selects = selects
        self.isChosen = isChosen
        self.isEnabled = isEnabled
        self.accessibilityHint = accessibilityHint
    }
}

/// One simulator's apps, or the Mac's, under a header.
public struct SimulatorGroupViewModel: Equatable, Sendable {
    public let id: String
    /// Drawn as a Mac rather than a phone.
    public let isHost: Bool
    /// Upper-cased.
    public let title: String
    /// Shown, tertiary, when the simulator is known and not booted.
    public let state: String?
    public let toolTip: String
    /// One warning line each.
    public let notes: [String]
    public let apps: [AppCardViewModel]

    public init(id: String, isHost: Bool, title: String, state: String?, toolTip: String, notes: [String], apps: [AppCardViewModel]) {
        self.id = id
        self.isHost = isHost
        self.title = title
        self.state = state
        self.toolTip = toolTip
        self.notes = notes
        self.apps = apps
    }
}

/// One app process and its sessions.
public struct AppCardViewModel: Equatable, Sendable {
    public let id: String
    public let appName: String
    public let avatar: AvatarViewModel
    public let relaunch: AppRelaunchViewModel
    public let sessions: [SessionListRowViewModel]

    public init(id: String, appName: String, avatar: AvatarViewModel, relaunch: AppRelaunchViewModel, sessions: [SessionListRowViewModel]) {
        self.id = id
        self.appName = appName
        self.avatar = avatar
        self.relaunch = relaunch
        self.sessions = sessions
    }
}

/// The app a Relaunch with Probe button or menu item relaunches.
public struct AppRelaunchTarget: Equatable, Sendable {
    public let process: ProcessID
    public let bundleID: String?

    public init(process: ProcessID, bundleID: String?) {
        self.process = process
        self.bundleID = bundleID
    }
}

/// An app card's Relaunch with Probe button, and the line under the app's head while its last relaunch has failed.
public struct AppRelaunchViewModel: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case available
        /// The button is disabled, its tooltip the reason.
        case unavailable
        /// A spinner in the button's place.
        case running
    }

    public let target: AppRelaunchTarget
    public let state: State
    public let accessibilityLabel: String
    public let toolTip: String?
    /// `Relaunch failed: <message>`, until dismissed.
    public let failure: String?
    public let dismissTitle: String

    public init(
        target: AppRelaunchTarget, state: State, accessibilityLabel: String, toolTip: String?, failure: String?, dismissTitle: String
    ) {
        self.target = target
        self.state = state
        self.accessibilityLabel = accessibilityLabel
        self.toolTip = toolTip
        self.failure = failure
        self.dismissTitle = dismissTitle
    }
}

/// A session in the overview or the Ended list; clicking it shows the session.
public struct SessionListRowViewModel: Equatable, Sendable {
    /// The row's small bar.
    public enum Bar: Equatable, Sendable {
        /// The fill, 0 when unknown, in the level's colour; drawn clamped to the bar.
        case fill(Double)
        case stripes
    }

    public let key: Session.Key
    public let title: String
    /// The menu bar's drawing for this session alone.
    public let glyph: MenuBarGlyph
    public let bar: Bar
    public let level: ContextBudget.Level
    /// The counts and requests, or what an overflow needed.
    public let caption: String
    /// The token count the caption leads with, which rolls as it changes; none when unknown.
    public let captionCount: Int?
    /// The exactness of the caption's token numbers; none without one.
    public let captionToolTip: String?
    public let status: SessionStatus
    /// The most recently active session on the live screen.
    public let isHighlighted: Bool
    public let menu: [SessionMenuItem]
    public let accessibilityLabel: String
    public let accessibilityHint: String

    public init(
        key: Session.Key, title: String, glyph: MenuBarGlyph, bar: Bar, level: ContextBudget.Level, caption: String, captionCount: Int?,
        captionToolTip: String?, status: SessionStatus, isHighlighted: Bool, menu: [SessionMenuItem], accessibilityLabel: String,
        accessibilityHint: String
    ) {
        self.key = key
        self.title = title
        self.glyph = glyph
        self.bar = bar
        self.level = level
        self.caption = caption
        self.captionCount = captionCount
        self.captionToolTip = captionToolTip
        self.status = status
        self.isHighlighted = isHighlighted
        self.menu = menu
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityHint = accessibilityHint
    }
}
