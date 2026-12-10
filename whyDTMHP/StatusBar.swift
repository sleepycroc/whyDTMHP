import AppKit
import Combine

final class StatusBar: NSView {
    let paletteSlot = NSView()
    private let state: ToolState
    private let primaryWell = StatusColorWell(label: "Primary color")
    private let secondaryWell = StatusColorWell(label: "Secondary color")
    private let paletteButtons = ColorPalette.entries.map { PaletteButton(name: $0.name, color: $0.color) }
    private var observations: [AnyCancellable] = []
    /// Modifier keys of the click that triggered a palette action; replaceable so tests can drive Option-click.
    var currentModifierFlags: () -> NSEvent.ModifierFlags = { NSApp.currentEvent?.modifierFlags ?? [] }

    init(state: ToolState) {
        self.state = state
        super.init(frame: .zero)
        clipsToBounds = true
        for well in [primaryWell, secondaryWell] {
            addSubview(well)
            well.target = self
            well.action = #selector(changeColor(_:))
        }
        addSubview(paletteSlot)
        for button in paletteButtons {
            paletteSlot.addSubview(button)
            button.target = self
            button.action = #selector(selectPaletteColor(_:))
        }
        observations = [
            state.$primaryColor.sink { [weak self] in self?.primaryWell.color = $0 },
            state.$secondaryColor.sink { [weak self] in self?.secondaryWell.color = $0 },
            state.$size.sink { [weak self] _ in self?.needsDisplay = true },
        ]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("StatusBar requires tool state")
    }

    override var isOpaque: Bool { true }

    override func layout() {
        super.layout()
        let side = Chrome.swatchSize
        let inset = Chrome.statusInset
        let y = ((bounds.height - side) / 2).rounded(.down)
        primaryWell.frame = NSRect(x: inset, y: y, width: side, height: side)
        secondaryWell.frame = NSRect(x: 2 * inset + side, y: y, width: side, height: side)

        paletteSlot.frame = NSRect(x: Chrome.paletteStart, y: 0,
                                   width: max(0, bounds.width - Chrome.paletteStart - inset),
                                   height: bounds.height)
        let gap: CGFloat = 2
        let advance = side + gap
        let rows = paletteSlot.bounds.width >= CGFloat(paletteButtons.count) * advance - gap ? 1 : 2
        let columns = (paletteButtons.count + rows - 1) / rows
        let height = rows == 1 ? side : (side + inset - gap) / 2
        let bottom = ((bounds.height - CGFloat(rows) * (height + gap) + gap) / 2).rounded(.down)
        for (index, button) in paletteButtons.enumerated() {
            button.frame = NSRect(x: CGFloat(index % columns) * advance,
                                  y: bottom + CGFloat(rows - 1 - index / columns) * (height + gap),
                                  width: side, height: height)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        Chrome.surface.setFill()
        dirtyRect.fill()
        let pixel = Chrome.pixel(in: self)
        Chrome.divider.setFill()
        NSRect(x: bounds.minX, y: bounds.maxY - pixel.height, width: bounds.width, height: pixel.height).fill()

        let side = Chrome.swatchSize
        let inset = Chrome.statusInset
        let text = "Size: \(state.size) px" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: Chrome.ink,
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
        ]
        let textHeight = text.size(withAttributes: attributes).height
        text.draw(at: NSPoint(x: 3 * inset + 2 * side, y: ((bounds.height - textHeight) / 2).rounded()),
                  withAttributes: attributes)
    }

    func showPrimaryColorPanel() {
        _ = primaryWell.accessibilityPerformPress()
    }

    @objc private func selectPaletteColor(_ sender: PaletteButton) {
        if currentModifierFlags().contains(.option) {
            state.secondaryColor = sender.color
        } else {
            state.primaryColor = sender.color
        }
    }

    @objc private func changeColor(_ sender: StatusColorWell) {
        if sender === primaryWell {
            state.primaryColor = sender.color
        } else {
            state.secondaryColor = sender.color
        }
    }
}
