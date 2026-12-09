import BrimCore
import Cocoa

/// The Sources tab: the log's switch and the predicate's editor.
final class SourcesSettingsView: NSView, NSTextViewDelegate {
    var onLogSourceEnabled: (Bool) -> Void = { _ in }
    var onApplyPredicate: (String) -> Void = { _ in }
    var onUseDefault: () -> Void = {}

    let logTitle = NSTextField.label("", .body)
    let logDescription = NSTextField(wrappingLabelWithString: "")
    let logSwitch = NSSwitch()
    let editor = NSTextView()
    /// The problem's row, hidden while there is none.
    var problem: NSView { predicate.rows[1] }
    private let problemLine = NSStackView()
    let problemText = NSTextField(wrappingLabelWithString: "")
    let useDefault = ActionButton(title: "")
    let spinner = NSProgressIndicator()
    let apply = ActionButton(title: "")
    private let sources: SettingsFormSection
    private let predicate: SettingsFormSection
    private var shown: SettingsViewModel.Predicate?

    init() {
        let scroll = NSScrollView()
        scroll.documentView = editor
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 70).isActive = true
        sources = SettingsFormSection(rows: [NSStackView.settingsTitle(logTitle, description: logDescription, control: logSwitch)], header: true)
        let icon = NSImageView(image: .symbol("xmark.octagon.fill", pointSize: 10, weight: .regular) ?? NSImage())
        icon.contentTintColor = .systemRed
        problemLine.addArrangedSubview(icon)
        problemLine.addArrangedSubview(problemText)
        predicate = SettingsFormSection(
            rows: [scroll, problemLine, NSStackView.settingsRow([useDefault, spinner, apply])], header: true, footer: true)
        super.init(frame: .zero)
        editor.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        editor.isRichText = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.delegate = self
        editor.backgroundColor = .settingsPage
        scroll.drawsBackground = false
        logSwitch.controlSize = .mini
        logSwitch.target = self
        logSwitch.action = #selector(switched)
        problemLine.spacing = 4
        problem.isHidden = true
        problemText.font = .preferredFont(forTextStyle: .caption1)
        problemText.textColor = .systemRed
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.isHidden = true
        apply.keyEquivalent = "\r"
        apply.onPress = { [weak self] in self?.onApplyPredicate(self?.editor.string ?? "") }
        useDefault.onPress = { [weak self] in self?.putBuiltIn() }
        addPinned(SettingsFormPage(sections: [sources, predicate]))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The editor is refilled only when the predicate in use changes, so a draft survives a check.
    func display(_ viewModel: SettingsViewModel.Sources) {
        sources.header.stringValue = viewModel.title
        logTitle.stringValue = viewModel.logTitle
        logDescription.stringValue = viewModel.logDescription
        logSwitch.state = viewModel.logEnabled ? .on : .off
        let predicate = viewModel.predicate
        self.predicate.header.stringValue = predicate.title
        self.predicate.footer.stringValue = predicate.footer
        useDefault.title = predicate.useDefaultTitle
        apply.title = predicate.applyTitle
        if predicate.inUse != shown?.inUse { editor.string = predicate.inUse }
        problem.isHidden = predicate.problem == nil
        problemText.stringValue = predicate.problem ?? ""
        spinner.isHidden = !predicate.isChecking
        if predicate.isChecking { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        shown = predicate
        updateApply()
    }

    func textDidChange(_ notification: Notification) {
        updateApply()
    }

    private func updateApply() {
        apply.isEnabled = shown?.canApply(editor.string) ?? false
    }

    private func putBuiltIn() {
        editor.string = shown?.builtIn ?? ""
        updateApply()
        onUseDefault()
    }

    @objc private func switched() {
        onLogSourceEnabled(logSwitch.state == .on)
    }
}
