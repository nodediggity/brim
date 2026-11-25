import BrimCore
import Cocoa

/// The banner over the content while tracking is paused; hidden while tracking.
final class PausedBannerBar: RoundedBackgroundView, PausedBannerView {
    var onResume: () -> Void = {}

    let text = NSTextField(wrappingLabelWithString: "")
    let resume = NSButton(title: "", target: nil, action: nil)

    init() {
        super.init(frame: .zero)
        fillColor = NSColor.quaternarySystemFill.withAlphaComponent(NSColor.quaternarySystemFill.alphaComponent * 0.6)
        cornerRadius = 10
        let icon = NSImageView(image: .symbol("pause.circle", pointSize: 13, weight: .regular) ?? NSImage())
        icon.contentTintColor = .secondaryLabelColor
        icon.setAccessibilityElement(false)
        text.font = .preferredFont(forTextStyle: .callout)
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        resume.controlSize = .small
        resume.bezelColor = .controlAccentColor
        resume.keyEquivalent = ""
        resume.target = self
        resume.action = #selector(resumeTracking)
        let row = NSStackView(views: [icon, text, resume])
        row.orientation = .horizontal
        row.spacing = 8
        row.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor), row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor), row.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: PausedBannerViewModel?) {
        isHidden = viewModel == nil
        text.stringValue = viewModel?.text ?? ""
        resume.title = viewModel?.resumeTitle ?? ""
    }

    @objc private func resumeTracking() {
        onResume()
    }
}
