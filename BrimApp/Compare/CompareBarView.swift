import BrimCore
import Cocoa

/// Compare's bar in the grown popover: Back, its title, and Open in Window.
final class CompareBarView: PaneBarView {
    func display(_ bar: CompareBarViewModel) {
        show(
            [.barTitles(bar.title, bar.subtitle), PopoverLayout.flexibleSpace()], backTitle: bar.backTitle, backToolTip: bar.backToolTip,
            openTitle: bar.openInWindowTitle, openToolTip: bar.openInWindowToolTip)
    }
}
