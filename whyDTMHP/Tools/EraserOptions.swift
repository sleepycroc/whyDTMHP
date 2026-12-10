import AppKit
import Combine

final class EraserOptions: NSView {
    private var color: NSColor {
        didSet { needsDisplay = true }
    }
    private var observation: AnyCancellable?

    init(state: ToolState) {
        color = state.secondaryColor
        let side = Chrome.toolButtonSize
        super.init(frame: NSRect(x: 0, y: 0, width: side, height: side))
        toolTip = "Eraser paints with the secondary color"
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Eraser color")
        // @Published emits before the property changes, so use the emitted value.
        observation = state.$secondaryColor.sink { [weak self] in self?.color = $0 }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("EraserOptions requires tool state")
    }

    override func draw(_ dirtyRect: NSRect) {
        Chrome.surface.setFill()
        bounds.fill()
        let side = Chrome.swatchSize
        let swatch = NSRect(x: ((bounds.width - side) / 2).rounded(.down),
                            y: ((bounds.height - side) / 2).rounded(.down), width: side, height: side)
        drawColorSwatch(color, in: swatch, of: self, outlined: false)
    }
}
