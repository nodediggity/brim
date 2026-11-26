/// The popover's parts. The popover presenter calls each only when what it shows changes.
@MainActor
public protocol PopoverHeaderView: AnyObject {
    func display(_ viewModel: PopoverHeaderViewModel)
}

/// No banner while tracking.
@MainActor
public protocol PausedBannerView: AnyObject {
    func display(_ viewModel: PausedBannerViewModel?)
}

@MainActor
public protocol PopoverContentView: AnyObject {
    func display(_ viewModel: PopoverContentViewModel)
}

@MainActor
public protocol PopoverMenuView: AnyObject {
    func display(_ viewModel: PopoverMenuViewModel)
}
