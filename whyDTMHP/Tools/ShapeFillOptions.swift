import AppKit
import Combine

final class ShapeFillOptions: NSView {
    private let toolState: ToolState
    private let buttons: [ShapeFillButton]
    private var observation: AnyCancellable?

    init(state: ToolState, symbolName: String) {
        toolState = state
        buttons = [
            ShapeFillButton(fill: .outline, symbolName: symbolName, label: "Outline"),
            ShapeFillButton(fill: .filled, symbolName: "\(symbolName).fill", label: "Fill"),
        ]
        let side = Chrome.toolButtonSize
        super.init(frame: NSRect(x: 0, y: 0, width: side, height: side * CGFloat(buttons.count)))
        for (index, button) in buttons.enumerated() {
            button.frame = NSRect(x: 0, y: side * CGFloat(index), width: side, height: side)
            button.target = self
            button.action = #selector(choose(_:))
            addSubview(button)
        }
        // @Published emits before the property changes, so use the emitted value.
        observation = state.$shapeFill.sink { [weak self] fill in
            self?.buttons.forEach { $0.isInverted = $0.fill == fill }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ShapeFillOptions requires tool state")
    }

    override var isFlipped: Bool { true }

    @objc private func choose(_ sender: ShapeFillButton) {
        toolState.shapeFill = sender.fill
    }
}

final class ShapeFillButton: SymbolButton {
    let fill: ToolState.ShapeFill

    init(fill: ToolState.ShapeFill, symbolName: String, label: String) {
        self.fill = fill
        super.init(symbolName: symbolName, label: label)
        toolTip = label
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ShapeFillButton requires a fill")
    }
}
