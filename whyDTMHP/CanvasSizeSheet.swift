import AppKit

@MainActor
final class CanvasSizeSheet: NSObject, NSTextFieldDelegate {
    private static let limits = 1...4096
    private let alert = NSAlert()
    private let width = DimensionField()
    private let height = DimensionField()
    private let confirm: NSButton

    init(title: String, confirmTitle: String, size: CGSize) {
        alert.messageText = title
        alert.informativeText = "Enter dimensions in pixels (\(Self.limits.lowerBound)–\(Self.limits.upperBound))."
        confirm = alert.addMonochromeDefaultButton(withTitle: confirmTitle)
        alert.addButton(withTitle: "Cancel")
        super.init()

        let widthLabel = NSTextField(labelWithString: "Width:")
        let heightLabel = NSTextField(labelWithString: "Height:")
        width.stringValue = String(Int(size.width))
        height.stringValue = String(Int(size.height))
        width.setAccessibilityLabel("Width")
        height.setAccessibilityLabel("Height")
        width.nextKeyView = height
        for field in [width, height] {
            field.widthAnchor.constraint(equalToConstant: 96).isActive = true
            field.focusRingType = .none
            field.cell?.focusRingType = .none
            field.delegate = self
        }
        let grid = NSGridView(views: [[widthLabel, width], [heightLabel, height]])
        grid.rowSpacing = 8
        grid.rowAlignment = .firstBaseline
        grid.column(at: 0).xPlacement = .trailing
        grid.setFrameSize(grid.fittingSize)
        alert.accessoryView = grid
        confirm.isEnabled = sizeFromFields != nil
    }

    func present(on window: NSWindow, completion: @escaping (CGSize?) -> Void) {
        alert.window.initialFirstResponder = width
        alert.beginSheetModal(for: window) { response in
            completion(response == .alertFirstButtonReturn ? self.sizeFromFields : nil)
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        confirm.isEnabled = sizeFromFields != nil
    }

    func controlTextDidBeginEditing(_ notification: Notification) {
        (notification.object as? NSTextField)?.needsDisplay = true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        (notification.object as? NSTextField)?.needsDisplay = true
    }

    private var sizeFromFields: CGSize? {
        guard let w = Int(width.stringValue.trimmingCharacters(in: .whitespaces)),
              let h = Int(height.stringValue.trimmingCharacters(in: .whitespaces)),
              Self.limits.contains(w), Self.limits.contains(h) else { return nil }
        return CGSize(width: w, height: h)
    }
}

extension NSAlert {
    @discardableResult
    func addMonochromeDefaultButton(withTitle title: String) -> NSButton {
        let button = addButton(withTitle: title)
        button.bezelColor = .darkGray
        return button
    }

    func beginAcknowledgmentSheet(for parent: NSWindow) {
        let sheet = window
        // Leave Return on AppKit's default button. Only the active sheet consumes Escape.
        let escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak parent, weak sheet] event in
            guard let parent, let sheet, parent.attachedSheet === sheet,
                  event.window === sheet, event.charactersIgnoringModifiers == "\u{1b}" else { return event }
            parent.endSheet(sheet, returnCode: .alertFirstButtonReturn)
            return nil
        }
        beginSheetModal(for: parent) { _ in
            if let escape { NSEvent.removeMonitor(escape) }
        }
    }
}

private final class DimensionField: NSTextField {
    override class var cellClass: AnyClass? {
        get { DimensionCell.self }
        set {}
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard currentEditor() != nil else { return }
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5)
        outline.lineWidth = 2
        NSColor.labelColor.setStroke()
        outline.stroke()
    }
}

private final class DimensionCell: NSTextFieldCell {
    override func setUpFieldEditorAttributes(_ text: NSText) -> NSText {
        let editor = super.setUpFieldEditorAttributes(text)
        if let view = editor as? NSTextView {
            view.selectedTextAttributes = [.backgroundColor: NSColor.lightGray, .foregroundColor: NSColor.black]
        }
        return editor
    }
}
