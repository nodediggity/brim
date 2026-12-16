import BrimCore
import Cocoa

final class PausedBannerBar: RoundedBackgroundView, PausedBannerView {
    var onResume: () -> Void {
        get { resume.onPress }
        set { resume.onPress = newValue }
    }

    let text = NSTextField(wrappingLabelWithString: "")
    let resume = ActionButton(title: "")
    var motion = MotionPlayer()
    private var isShowing = false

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

    /// Settles down as it's shown. It's hidden at once when there's none, so what's below is measured without it, and a
    /// picture of it leaves moving up.
    func display(_ viewModel: PausedBannerViewModel?) {
        if let viewModel {
            text.stringValue = viewModel.text
            resume.title = viewModel.resumeTitle
        }
        guard (viewModel != nil) != isShowing else { return }
        isShowing = viewModel != nil
        let above = MotionPlayer.Offset(x: 0, y: 6)
        if isShowing {
            isHidden = false
            motion.play(.appear(from: above), on: self, as: .layout)
        } else {
            let picture = motion.animates(self, as: .layout) ? MotionPlayer.picture(of: self) : nil
            isHidden = true
            guard let picture, let superview else { return }
            picture.frame = frame
            motion.playExit(of: picture, over: superview, to: above, as: .layout)
        }
    }
}
