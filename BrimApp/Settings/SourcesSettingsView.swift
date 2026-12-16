import BrimCore
import Cocoa

/// The Sources tab: the log's and the probe's switches and the predicate's editor.
final class SourcesSettingsView: NSView, NSTextViewDelegate {
    var onLogSourceEnabled: (Bool) -> Void = { _ in }
    var onProbeSourceEnabled: (Bool) -> Void = { _ in }
    var onApplyPredicate: (String) -> Void = { _ in }
    var postAccessibility: AccessibilityPost = NSAccessibility.post
    var onUseDefault: () -> Void = {}

    let logTitle = NSTextField.label("", .body)
    let logDescription = NSTextField(wrappingLabelWithString: "")
    let logSwitch = NSSwitch()
    let probeTitle = NSTextField.label("", .body)
    let probeDescription = NSTextField(wrappingLabelWithString: "")
    let probeSwitch = NSSwitch()
    let editor = NSTextView()
    /// The problem's row, hidden while there is none.
    var problem: NSView { predicate.row(for: problemLine) }
    let problemText = NSTextField(wrappingLabelWithString: "")
    private let problemLine: NSStackView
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
        sources = SettingsFormSection(
            rows: [
                NSStackView.settingsTitle(logTitle, description: logDescription, control: logSwitch),
                NSStackView.settingsTitle(probeTitle, description: probeDescription, control: probeSwitch),
            ],
            header: true)
        problemLine = .settingsCaption(problemText, symbol: "xmark.octagon.fill", color: .systemRed)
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
        probeSwitch.controlSize = .mini
        probeSwitch.target = self
        probeSwitch.action = #selector(probeSwitched)
        problem.isHidden = true
        spinner.style = .spinning
        spinner.controlSize = .small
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
        logSwitch.setAccessibilityLabel(viewModel.logTitle)
        probeTitle.stringValue = viewModel.probeTitle
        probeDescription.stringValue = viewModel.probeDescription
        probeSwitch.state = viewModel.probeEnabled ? .on : .off
        probeSwitch.setAccessibilityLabel(viewModel.probeTitle)
        let predicate = viewModel.predicate
        self.predicate.header.stringValue = predicate.title
        editor.setAccessibilityLabel(predicate.title)
        self.predicate.footer.stringValue = predicate.footer
        useDefault.title = predicate.useDefaultTitle
        apply.title = predicate.applyTitle
        if predicate.inUse != shown?.inUse { editor.string = predicate.inUse }
        problem.isHidden = predicate.problem == nil
        problemText.stringValue = predicate.problem ?? ""
        spinner.isHidden = !predicate.isChecking
        if predicate.isChecking { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        announce(predicate.announcements(since: shown), with: postAccessibility)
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

    @objc private func probeSwitched() {
        onProbeSourceEnabled(probeSwitch.state == .on)
    }
}
