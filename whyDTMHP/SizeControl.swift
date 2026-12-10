import AppKit
import Combine

final class SizeControl: NSView, NSTextFieldDelegate {
    let slider = NSSlider()
    let field = SizeField()
    let unitLabel = NSTextField(labelWithString: "")
    private let state: ToolState
    private var observation: AnyCancellable?

    init(state: ToolState) {
        self.state = state
        super.init(frame: .zero)
        slider.cell = SizeSliderCell()
        slider.isContinuous = true
        slider.refusesFirstResponder = true
        slider.target = self
        slider.action = #selector(sliderMoved)
        slider.setAccessibilityLabel("Size")
        slider.toolTip = "Size ([ and ])"
        field.delegate = self
        field.setAccessibilityLabel("Size value")
        unitLabel.font = SizeField.font
        unitLabel.textColor = Chrome.ink
        for view in [slider, field, unitLabel] { addSubview(view) }
        // @Published emits before the property changes, so read the emitted values, not the state.
        observation = Publishers.CombineLatest3(state.$currentTool, state.$size, state.$textSize)
            .sink { [weak self] tool, size, textSize in
                switch tool?.sizeUnit {
                case .pixels: self?.show(.pixels, value: size)
                case .points: self?.show(.points, value: textSize)
                case nil: self?.show(nil, value: 0)
                }
            }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SizeControl requires tool state")
    }

    override func layout() {
        super.layout()
        let fieldHeight: CGFloat = 16
        let y = ((bounds.height - fieldHeight) / 2).rounded(.down)
        let unitWidth: CGFloat = 14
        let fieldWidth: CGFloat = 28
        unitLabel.frame = NSRect(x: bounds.maxX - unitWidth, y: y, width: unitWidth, height: fieldHeight)
        field.frame = NSRect(x: unitLabel.frame.minX - 2 - fieldWidth, y: y, width: fieldWidth, height: fieldHeight)
        slider.frame = NSRect(x: 0, y: 0, width: max(0, field.frame.minX - 4), height: bounds.height)
    }

    private func show(_ unit: ToolSizeUnit?, value: Int) {
        slider.isEnabled = unit != nil
        field.isEnabled = unit != nil
        unitLabel.stringValue = unit?.label ?? ""
        guard let unit else {
            field.stringValue = ""
            return
        }
        slider.minValue = Double(unit.range.lowerBound)
        slider.maxValue = Double(unit.range.upperBound)
        slider.integerValue = value
        field.integerValue = value
    }

    @objc private func sliderMoved() {
        state.setCurrentToolSize(Int(slider.doubleValue.rounded()))
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        if let value = Int(field.stringValue.trimmingCharacters(in: .whitespaces)) {
            state.setCurrentToolSize(value)
        }
        // Rejected or clamped input publishes nothing, so show the stored value again.
        field.stringValue = state.currentToolSize.map(String.init) ?? ""
        let movement = notification.userInfo?["NSTextMovement"] as? Int
        if movement != NSTextMovement.other.rawValue, let window {
            window.makeFirstResponder(window.initialFirstResponder)
        }
    }
}

final class SizeField: NSTextField {
    static let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)

    init() {
        super.init(frame: .zero)
        cell = SizeFieldCell(textCell: "")
        isEditable = true
        isSelectable = true
        isBordered = false
        drawsBackground = true
        backgroundColor = Chrome.surface
        textColor = Chrome.ink
        font = Self.font
        alignment = .right
        focusRingType = .none
        cell?.isScrollable = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SizeField is built in code")
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let pixel = Chrome.pixel(in: self)
        (isEnabled ? Chrome.ink : Chrome.divider).setStroke()
        let border = NSBezierPath(rect: bounds.insetBy(dx: pixel.width / 2, dy: pixel.height / 2))
        border.lineWidth = pixel.width
        border.stroke()
    }
}

private final class SizeFieldCell: NSTextFieldCell {
    // Keeps the text and the field editor inside SizeField's 1px border.
    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        super.drawingRect(forBounds: rect.insetBy(dx: 2, dy: 1))
    }

    override func select(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText,
                         delegate: Any?, start selStart: Int, length selLength: Int) {
        super.select(withFrame: drawingRect(forBounds: rect), in: controlView, editor: textObj,
                     delegate: delegate, start: selStart, length: selLength)
    }

    override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText,
                       delegate: Any?, event: NSEvent?) {
        super.edit(withFrame: drawingRect(forBounds: rect), in: controlView, editor: textObj,
                   delegate: delegate, event: event)
    }

    // The shared field editor otherwise selects and blinks in the system accent color.
    override func setUpFieldEditorAttributes(_ textObj: NSText) -> NSText {
        let editor = super.setUpFieldEditorAttributes(textObj)
        if let textView = editor as? NSTextView {
            textView.insertionPointColor = Chrome.ink
            textView.selectedTextAttributes = [.backgroundColor: Chrome.divider, .foregroundColor: Chrome.ink]
        }
        return editor
    }
}

private final class SizeSliderCell: NSSliderCell {
    private static let knobSide: CGFloat = 10

    override func drawBar(inside rect: NSRect, flipped: Bool) {
        let pixel = controlView.map(Chrome.pixel(in:))?.height ?? 1
        let track = NSRect(x: rect.minX, y: (rect.midY - pixel / 2).rounded(.down),
                           width: rect.width, height: pixel)
        Chrome.divider.setFill()
        track.fill()
        guard isEnabled else { return }
        Chrome.ink.setFill()
        NSRect(x: track.minX, y: track.minY,
               width: max(0, knobRect(flipped: flipped).midX - track.minX), height: pixel).fill()
    }

    override func drawKnob(_ knobRect: NSRect) {
        guard isEnabled else { return }
        let pixel = controlView.map(Chrome.pixel(in:))?.width ?? 1
        let side = Self.knobSide
        let knob = NSRect(x: (knobRect.midX - side / 2).rounded(), y: (knobRect.midY - side / 2).rounded(),
                          width: side, height: side)
        Chrome.ink.setFill()
        NSBezierPath(ovalIn: knob).fill()
        Chrome.surface.setFill()
        NSBezierPath(ovalIn: knob.insetBy(dx: pixel, dy: pixel)).fill()
    }
}
