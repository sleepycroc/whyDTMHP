import AppKit
import Combine

final class ToolBar: NSView {
    private let context: ToolContext
    private let buttons: [ToolButton]
    private var optionsView: NSView?
    private var optionsTool: (any Tool)?
    private var optionsDividerY: CGFloat?
    private var selectionObservation: AnyCancellable?

    init(context: ToolContext) {
        self.context = context
        buttons = context.state.registry.tools.map(ToolButton.init)
        super.init(frame: .zero)
        clipsToBounds = true
        for button in buttons {
            button.target = self
            button.action = #selector(selectTool(_:))
            addSubview(button)
        }
        selectionObservation = context.state.$currentTool.sink { [weak self] tool in
            self?.updateSelection(tool)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ToolBar requires a tool context")
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    override func layout() {
        super.layout()
        let inset = Chrome.toolButtonInset
        let side = Chrome.toolButtonSize
        var y = inset
        for button in buttons {
            button.frame = NSRect(x: inset, y: y, width: side, height: side)
            y += side + inset
        }
        if optionsTool !== context.state.currentTool {
            optionsTool = context.state.currentTool
            optionsView?.removeFromSuperview()
            optionsView = optionsTool?.optionsView(context)
            if let optionsView { addSubview(optionsView) }
        }
        let dividerY = optionsView.map { _ in y }
        if let optionsView {
            let height = max(optionsView.frame.height, optionsView.fittingSize.height)
            optionsView.frame = NSRect(x: inset, y: y + Chrome.optionsDividerGap, width: side, height: height)
        }
        if optionsDividerY != dividerY {
            optionsDividerY = dividerY
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        Chrome.surface.setFill()
        dirtyRect.fill()
        let pixel = Chrome.pixel(in: self).width
        Chrome.divider.setFill()
        NSRect(x: bounds.maxX - pixel, y: bounds.minY, width: pixel, height: bounds.height).fill()
        if let optionsDividerY {
            // Sets the options block apart so a selected option does not read as another selected tool.
            let height = Chrome.pixel(in: self).height
            NSRect(x: Chrome.toolButtonInset, y: optionsDividerY, width: Chrome.toolButtonSize, height: height).fill()
        }
    }

    @objc private func selectTool(_ sender: ToolButton) {
        context.state.select(key: sender.tool.key)
    }

    private func updateSelection(_ tool: (any Tool)?) {
        for button in buttons {
            button.isInverted = button.tool === tool
        }
        needsLayout = true
    }
}

final class ToolButton: SymbolButton {
    let tool: any Tool

    init(tool: any Tool) {
        self.tool = tool
        super.init(symbolName: tool.symbolName, label: tool.name)
        toolTip = "\(tool.name) (\(tool.key.uppercased()))"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ToolButton requires a tool")
    }
}

class SymbolButton: NSButton {
    private let symbol: NSImage?
    var isInverted = false {
        didSet {
            state = isInverted ? .on : .off
            needsDisplay = true
        }
    }

    init(symbolName: String, label: String) {
        symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .regular))
        super.init(frame: .zero)
        clipsToBounds = true
        isBordered = false
        focusRingType = .none
        setAccessibilityLabel(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SymbolButton requires a symbol")
    }

    override func draw(_ dirtyRect: NSRect) {
        let background = isInverted ? Chrome.ink : Chrome.surface
        let foreground = isInverted ? Chrome.surface : Chrome.ink
        background.setFill()
        dirtyRect.fill()
        if let image = symbol?.withSymbolConfiguration(.init(paletteColors: [foreground])) {
            // NSButton is flipped; respectFlipped keeps the symbol upright.
            let origin = NSPoint(x: (bounds.width - image.size.width) / 2,
                                 y: (bounds.height - image.size.height) / 2)
            image.draw(in: NSRect(origin: origin, size: image.size), from: .zero, operation: .sourceOver,
                       fraction: 1, respectFlipped: true, hints: nil)
        }
    }
}
