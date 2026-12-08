import AppKit

final class ShapeFillButton: NSButton {
    private let toolState: ToolState

    init(state: ToolState) {
        toolState = state
        let side = Chrome.toolButtonSize
        super.init(frame: NSRect(x: 0, y: 0, width: side, height: side))
        title = "Fill Shapes"
        toolTip = "Toggle outline and fill"
        setAccessibilityLabel(title)
        setButtonType(.pushOnPushOff)
        isBordered = false
        focusRingType = .none
        self.state = state.shapeFill == .filled ? .on : .off
        target = self
        action = #selector(changeFill)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ShapeFillButton requires tool state")
    }

    override func draw(_ dirtyRect: NSRect) {
        Chrome.surface.setFill()
        // Views no longer clip by default, so dirtyRect can cover the whole tool bar.
        bounds.fill()
        let glyph = NSRect(x: bounds.midX - 6, y: bounds.midY - 6, width: 12, height: 12)
        Chrome.ink.setFill()
        glyph.fill()
        if state == .off {
            Chrome.surface.setFill()
            glyph.insetBy(dx: 1, dy: 1).fill()
        }
    }

    @objc private func changeFill() {
        toolState.shapeFill = state == .on ? .filled : .outline
        needsDisplay = true
    }
}
