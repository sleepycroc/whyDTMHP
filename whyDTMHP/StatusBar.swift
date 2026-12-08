import AppKit
import Combine

final class StatusBar: NSView {
    let paletteSlot = NSView()
    private let state: ToolState
    private var stateObservation: AnyCancellable?

    init(state: ToolState) {
        self.state = state
        super.init(frame: .zero)
        clipsToBounds = true
        addSubview(paletteSlot)
        stateObservation = state.objectWillChange.sink { [weak self] _ in
            self?.needsDisplay = true
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("StatusBar requires tool state")
    }

    override var isOpaque: Bool { true }

    override func layout() {
        super.layout()
        paletteSlot.frame = NSRect(x: Chrome.paletteStart, y: 0,
                                   width: max(0, bounds.width - Chrome.paletteStart - Chrome.statusInset),
                                   height: bounds.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        Chrome.surface.setFill()
        dirtyRect.fill()
        let pixel = Chrome.pixel(in: self)
        Chrome.divider.setFill()
        NSRect(x: bounds.minX, y: bounds.maxY - pixel.height, width: bounds.width, height: pixel.height).fill()

        let side = Chrome.swatchSize
        let inset = Chrome.statusInset
        let y = (bounds.height - side) / 2
        drawSwatch(state.primaryColor, at: NSPoint(x: inset, y: y))
        drawSwatch(state.secondaryColor, at: NSPoint(x: 2 * inset + side, y: y))

        let text = "Size: \(state.size) px" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: Chrome.ink,
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
        ]
        let textHeight = text.size(withAttributes: attributes).height
        text.draw(at: NSPoint(x: 3 * inset + 2 * side, y: ((bounds.height - textHeight) / 2).rounded()),
                  withAttributes: attributes)
    }

    private func drawSwatch(_ color: NSColor, at origin: NSPoint) {
        let rect = NSRect(origin: origin, size: NSSize(width: Chrome.swatchSize, height: Chrome.swatchSize))
        let pixel = Chrome.pixel(in: self)
        Chrome.ink.setFill()
        rect.fill()
        color.setFill()
        rect.insetBy(dx: pixel.width, dy: pixel.height).fill()
    }
}
