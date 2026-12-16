import Cocoa

/// A symbol that repeats an effect while it's on screen and Reduce Motion is off.
final class IdleSymbolView: NSImageView {
    enum Effect {
        /// The symbol's layers light in turn, as dots that count.
        case iterativeVariableColor
        case pulse
    }

    let effect: Effect
    var isAnimating: Bool { idle.isRunning }
    private lazy var idle = IdleMotion(
        start: { [weak self] in self?.startEffect() }, stop: { [weak self] in self?.removeAllSymbolEffects() })

    init(image: NSImage, effect: Effect) {
        self.effect = effect
        super.init(frame: .zero)
        self.image = image
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        idle.follow(window)
    }

    private func startEffect() {
        switch effect {
        case .iterativeVariableColor: addSymbolEffect(.variableColor.iterative, options: .repeating)
        case .pulse: addSymbolEffect(.pulse, options: .repeating)
        }
    }
}
