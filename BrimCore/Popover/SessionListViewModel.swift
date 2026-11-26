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
        number: String, caption: String, isAlert: Bool, accessibilityLabel: String, selects: SessionFilter?, isChosen: Bool, isEnabled: Bool,
        accessibilityHint: String?
    ) {
        self.number = number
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
    public let sessions: [SessionListRowViewModel]

    public init(id: String, appName: String, avatar: AvatarViewModel, sessions: [SessionListRowViewModel]) {
        self.id = id
        self.appName = appName
        self.avatar = avatar
        self.sessions = sessions
    }
}

/// A session in the overview or the Ended list; clicking it shows the session.
public struct SessionListRowViewModel: Equatable, Sendable {
    public enum Bar: Equatable, Sendable {
        /// The fill, 0 when unknown, in the level's colour; drawn clamped to the bar.
        case fill(Double)
        case stripes
    }

    public enum Status: Equatable, Sendable {
        /// Shown with a dot.
        case responding(String)
        case text(String)
    }

    public let key: Session.Key
    public let title: String
    /// The menu bar's drawing for this session alone.
    public let glyph: MenuBarGlyph
    public let bar: Bar
    public let level: ContextBudget.Level
    /// The counts and requests, or what an overflow needed.
    public let caption: String
    /// The exactness of the caption's token numbers; none without one.
    public let captionToolTip: String?
    public let status: Status
    /// The most recently active session on the live screen.
    public let isHighlighted: Bool
    public let menu: [SessionMenuItem]
    public let accessibilityLabel: String
    public let accessibilityHint: String

    public init(
        key: Session.Key, title: String, glyph: MenuBarGlyph, bar: Bar, level: ContextBudget.Level, caption: String, captionToolTip: String?,
        status: Status, isHighlighted: Bool, menu: [SessionMenuItem], accessibilityLabel: String, accessibilityHint: String
    ) {
        self.key = key
        self.title = title
        self.glyph = glyph
        self.bar = bar
        self.level = level
        self.caption = caption
        self.captionToolTip = captionToolTip
        self.status = status
        self.isHighlighted = isHighlighted
        self.menu = menu
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityHint = accessibilityHint
    }
}
