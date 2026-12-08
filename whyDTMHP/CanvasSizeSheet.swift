import AppKit

@MainActor
final class CanvasSizeSheet: NSObject, NSTextFieldDelegate {
    private static let limits = 1...4096
    private let alert = NSAlert()
    private let width = NSTextField()
    private let height = NSTextField()
    private let confirm: NSButton

    init(title: String, confirmTitle: String, size: CGSize) {
        alert.messageText = title
        alert.informativeText = "Enter dimensions in pixels (\(Self.limits.lowerBound)–\(Self.limits.upperBound))."
        confirm = alert.addButton(withTitle: confirmTitle)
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

    private var sizeFromFields: CGSize? {
        guard let w = Int(width.stringValue.trimmingCharacters(in: .whitespaces)),
              let h = Int(height.stringValue.trimmingCharacters(in: .whitespaces)),
              Self.limits.contains(w), Self.limits.contains(h) else { return nil }
        return CGSize(width: w, height: h)
    }
}
