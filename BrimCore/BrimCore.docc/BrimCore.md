# ``BrimCore``

Everything Brim knows about on-device model sessions, without AppKit.

## Overview

Brim watches apps that use Foundation Models in the iOS Simulator. It reads their activity from the simulator's log, folds it into sessions, and shows how full each session's context window is, in the menu bar, in a popover, in an inspector for one session in depth, and in Compare, which sets two runs side by side. A session can be exported as its stored events and a readable summary.

`BrimCore` holds the domain, the use cases, the infrastructure behind its ports, and the presenters that turn state into localised view models. The app, `BrimApp`, composes it and draws the views.

## Topics

### Essentials

- <doc:Architecture>
- <doc:Events>
- <doc:Sessions>
- <doc:Insights>
- <doc:Sources>
- <doc:Storage>
- <doc:Relaunch>
- <doc:Presentation>
- <doc:Movement>
- <doc:Accessibility>
- <doc:Testing>

### Tracking

- ``Tracking``
- ``SessionTracker``

### Events

- ``Event``
- ``SessionID``
- ``RequestID``
- ``ProcessID``
- ``StoragePolicy``

### The wire format

- ``EventMapper``
- ``EventStreamMapper``
- ``EventEncoder``

### Sessions

- ``Session``
- ``SessionAggregator``
- ``AppGroup``
- ``SimulatorGroup``

### Context budget

- ``ContextBudget``
- ``ThresholdAlerts``

### Insights

- ``SessionInsights``
- ``SessionTimeline``
- ``SessionComparison``

### Event sources

- ``EventSource``
- ``EventIntake``
- ``SourceHealth``
- ``LatencyStatistics``
- ``HostContextSizeReceiving``

### The log source

- ``LogStreamSource``
- ``LogStreamCommand``
- ``LogStreamBackoff``
- ``LogStreamProblem``
- ``LogPredicateChecker``
- ``LogTimestamp``
- ``FoundationModelsLogParser``
- ``HostContextSizeReader``
- ``ProcessRunner``

### The probe server

- ``ProbeServer``

### Relaunching with the probe

- ``ProbeLauncher``
- ``ProbeRelaunches``
- ``ProbeRelaunchConfiguration``
- ``AppRelaunches``
- ``AppRelaunchTarget``
- ``AppRelaunchViewModel``
- ``RelaunchUnavailable``

### Simulators

- ``SimulatorDevice``
- ``SimulatorRuntime``
- ``RuntimeNote``
- ``HostModel``
- ``SimulatorList``
- ``SimulatorMonitor``
- ``SimctlDeviceList``
- ``DeviceSetReader``
- ``DeviceSetPlist``
- ``CoreSimulator``
- ``BundleIdentifierResolver``

### Storage

- ``EventArchive``
- ``EventHistory``
- ``EventRecorder``
- ``EventStore``
- ``StoredEvents``
- ``Retention``
- ``CoreDataEventStore``

### Session names

- ``SessionNaming``
- ``SessionNames``
- ``SessionNamesStore``
- ``UserDefaultsSessionNamesStore``

### Settings

- ``Settings``
- ``SettingsModel``
- ``SettingsStore``
- ``UserDefaultsSettingsStore``
- ``LogPredicateEditor``
- ``LogPredicateReceiving``
- ``SettingsPresenter``
- ``SettingsView``
- ``SettingsViewModel``

### Notifications

- ``AlertNotifier``
- ``AlertNotification``
- ``AlertNotificationPresenter``
- ``NotificationDelivery``
- ``NotificationAuthorization``

### Menu bar

- ``MenuBarPresenter``
- ``MenuBarGlyph``
- ``MenuBarGlyphView``

### Popover state

- ``PopoverModel``
- ``PopoverNavigation``
- ``PopoverScreen``
- ``PopoverSessions``
- ``PopoverState``
- ``SessionFilter``

### Popover presentation

- ``PopoverPresenter``
- ``PopoverInputs``
- ``PopoverHeaderPresenter``
- ``PopoverContentPresenter``
- ``PopoverMenuPresenter``
- ``PausedBannerPresenter``
- ``EmptyStatePresenter``
- ``FocusPresenter``
- ``SessionListPresenter``
- ``SessionCardPresenter``
- ``SessionComparisonPresenter``

### Popover views

- ``PopoverHeaderView``
- ``PopoverContentView``
- ``PopoverMenuView``
- ``PopoverPaneView``
- ``PausedBannerView``

### Popover view models

- ``PopoverHeaderViewModel``
- ``PopoverContentViewModel``
- ``PopoverMenuViewModel``
- ``PopoverPaneViewModel``
- ``PausedBannerViewModel``
- ``EmptyStateCard``
- ``FocusViewModel``
- ``OverviewViewModel``
- ``SessionCardViewModel``
- ``SessionHeaderViewModel``
- ``SessionListRowViewModel``
- ``SessionMenuItem``
- ``SessionStatus``
- ``AppCardViewModel``
- ``AvatarViewModel``
- ``EndedTodayRowViewModel``
- ``ExactnessBadgeViewModel``
- ``FillViewModel``
- ``ListeningViewModel``
- ``ModelUnavailableViewModel``
- ``NothingToWatchViewModel``
- ``SourcesOffViewModel``
- ``NumberViewModel``
- ``OverflowCardViewModel``
- ``PartsLegendViewModel``
- ``PauseButtonViewModel``
- ``RecentRequestsViewModel``
- ``SegmentedContextBarViewModel``
- ``SimulatorGroupViewModel``
- ``SourceProblemViewModel``
- ``SourceStatusViewModel``
- ``StyledText``
- ``SummaryTileViewModel``
- ``TurnsLeftCardViewModel``
- ``VersionMismatchViewModel``

### Motion

- ``Motion``
- ``PopoverContentChange``

### Inspector

- ``InspectorModel``
- ``InspectorView``
- ``InspectorViewStore``
- ``UserDefaultsInspectorViewStore``
- ``InspectedSession``
- ``InspectorState``

### Inspector presentation

- ``InspectorPresenter``
- ``InspectorHeaderPresenter``
- ``InspectorContentPresenter``
- ``ContextChartPresenter``
- ``ConversationPresenter``
- ``TimingPresenter``
- ``CapturedTextPresenter``
- ``InspectorWindowView``

### Inspector view models

- ``InspectorWindowViewModel``
- ``InspectorPlaceholderViewModel``
- ``InspectorPaneViewModel``
- ``InspectorHeaderViewModel``
- ``InspectorContentViewModel``
- ``ContextChartViewModel``
- ``ConversationViewModel``
- ``TimingChartViewModel``
- ``TimingTableViewModel``
- ``CapturedTextViewModel``

### Compare

- ``CompareModel``
- ``ComparedRuns``
- ``CompareState``

### Compare presentation

- ``ComparePresenter``
- ``CompareContentPresenter``
- ``ComparePickersPresenter``
- ``ComparisonPresenter``
- ``CompareWindowView``

### Compare view models

- ``CompareWindowViewModel``
- ``ComparePaneViewModel``
- ``CompareBarViewModel``
- ``CompareContentViewModel``
- ``ComparePickersViewModel``
- ``ComparisonViewModel``

### Export

- ``SessionExporter``
- ``SessionExport``
- ``StoredEventReader``
- ``SessionExportError``
- ``ExportedEvents``
- ``SessionSummary``
- ``ExportFileNames``
- ``ExportFileWriter``
- ``AtomicFileWriter``
- ``PreparedExport``

### Export presentation

- ``ExportFlow``
- ``ExportView``
- ``ExportPresenter``
- ``ExportPanelViewModel``
- ``ExportDestination``
- ``ExportAlertViewModel``

### Wording

- ``SessionWording``
- ``SourceProblemWording``
- ``AppNameWording``
- ``RelaunchWording``
