import BrimCore
import Cocoa

/// Compare's content, 24 in from its edges: the pickers, then the comparison, or the note saying what's missing.
final class CompareContentView: NSView {
    let pickers = ComparePickersView()
    let note = NSTextField.label("", .callout, color: .secondaryLabelColor)
    let banner = CompareBannerView()
    let cards = CompareCardsView()
    let table = CompareTableView()
    private let noteArea = NSView()

    init() {
        super.init(frame: .zero)
        note.alignment = .center
        note.translatesAutoresizingMaskIntoConstraints = false
        noteArea.addSubview(note)
        NSLayoutConstraint.activate([
            noteArea.heightAnchor.constraint(greaterThanOrEqualToConstant: 200),
            note.centerXAnchor.constraint(equalTo: noteArea.centerXAnchor), note.centerYAnchor.constraint(equalTo: noteArea.centerYAnchor),
            note.widthAnchor.constraint(lessThanOrEqualTo: noteArea.widthAnchor),
        ])
        let stack = PopoverLayout.column([pickers, noteArea, banner, cards, table], spacing: 18)
        addPinned(stack, insets: NSEdgeInsets(uniform: 24))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: CompareContentViewModel) {
        pickers.display(viewModel.pickers)
        note.stringValue = viewModel.pickers.note ?? ""
        noteArea.isHidden = viewModel.comparison != nil
        for view in [banner, cards, table] as [NSView] { view.isHidden = viewModel.comparison == nil }
        guard let comparison = viewModel.comparison else { return }
        banner.display(comparison.banner)
        cards.display(comparison)
        table.display(comparison.table)
    }
}
