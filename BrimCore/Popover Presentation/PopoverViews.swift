/// Displays the popover's header; the presenter calls it only when the header changes.
@MainActor
public protocol PopoverHeaderView: AnyObject {
    func display(_ viewModel: PopoverHeaderViewModel)
}

/// Displays the paused banner; `nil` hides it while tracking.
@MainActor
public protocol PausedBannerView: AnyObject {
    func display(_ viewModel: PausedBannerViewModel?)
}

/// Displays the popover's content.
@MainActor
public protocol PopoverContentView: AnyObject {
    func display(_ viewModel: PopoverContentViewModel)
}

/// Displays the pane the popover has grown to show; `nil` returns it to its own size and content.
@MainActor
public protocol PopoverPaneView: AnyObject {
    func display(_ viewModel: PopoverPaneViewModel?)
}

/// Displays the popover's menu rows.
@MainActor
public protocol PopoverMenuView: AnyObject {
    func display(_ viewModel: PopoverMenuViewModel)
}
