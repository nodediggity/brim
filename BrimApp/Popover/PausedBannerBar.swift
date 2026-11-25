import BrimCore
import Cocoa

/// The banner over the content while tracking is paused; hidden while tracking.
final class PausedBannerBar: RoundedBackgroundView, PausedBannerView {
    var onResume: () -> Void {
        get { resume.onPress }
        set { resume.onPress = newValue }
    }

    let text = NSTextField(wrappingLabelWithString: "")
    let resume = ActionButton(title: "")

    init() {
        super.init(frame: .zero)
        fillColor = .quaternaryFill(0.6)
        cornerRadius = 10
        let icon = NSImageView(image: .symbol("pause.circle", pointSize: 13, weight: .regular) ?? NSImage())
        icon.contentTintColor = .secondaryLabelColor
        icon.setAccessibilityElement(false)
        text.font = .preferredFont(forTextStyle: .callout)
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        resume.controlSize = .small
        resume.bezelColor = .controlAccentColor
        let row = NSStackView(views: [icon, text, resume])
        row.spacing = 8
        row.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        addPinned(row)
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: PausedBannerViewModel?) {
        isHidden = viewModel == nil
        text.stringValue = viewModel?.text ?? ""
        resume.title = viewModel?.resumeTitle ?? ""
    }
}
