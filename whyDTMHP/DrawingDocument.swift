import AppKit

@objc(DrawingDocument)
final class DrawingDocument: NSDocument {
    override class var autosavesInPlace: Bool { false }

    let canvas = Canvas()
    let toolState = ToolState()
    private var canvasHistory: CanvasHistory?

    override init() {
        super.init()
        undoManager = CanvasUndoManager()
        canvasHistory = CanvasHistory(canvas: canvas, document: self)
        canvas.onUndoBudgetExceeded = { [weak self] in
            // Let the tool switch or mouse handler finish before the sheet takes focus.
            Task { @MainActor [weak self] in
                guard let self, let window = windowForSheet else { return }
                showUndoLimitRefusal(title: "Image Not Placed", operation: "image placement", in: window)
            }
        }
    }

    override func makeWindowControllers() {
        let view = DocumentView(canvas: canvas, toolState: toolState)
        let window = NSWindow(
            contentRect: view.frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentMinSize = Chrome.minimumContentSize
        window.contentView = view
        window.initialFirstResponder = view.canvasView
        window.center()
        addWindowController(NSWindowController(window: window))
    }

    func prepareNewCanvas(size: CGSize) throws {
        guard size != canvas.bounds.size else { return }
        try withoutUndoRegistration {
            try canvas.resize(to: size, anchor: .topLeft, fill: Canvas.white)
        }
    }

    @IBAction func resizeCanvas(_ sender: Any?) {
        guard let window = windowForSheet, window.attachedSheet == nil else { return }
        CanvasSizeSheet(title: "Canvas Size", confirmTitle: "Resize", size: canvas.bounds.size)
            .present(on: window) { [weak self, weak window] size in
                guard let self, let window, let size, size != canvas.bounds.size else { return }
                do {
                    guard try canvasHistory?.canRecordResize(to: size) == true else {
                        showUndoLimitRefusal(title: "Canvas Size Not Changed", operation: "resize", in: window)
                        return
                    }
                    canvas.beginGroup(name: "Canvas Size")
                    defer { canvas.endGroup() }
                    try canvas.resize(to: size, anchor: .topLeft, fill: Canvas.white)
                } catch {
                    presentError(error)
                }
            }
    }

    private func showUndoLimitRefusal(title: String, operation: String, in window: NSWindow) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = "This \(operation) is too large to undo within the undo memory limit. "
            + "Your canvas and undo history are unchanged."
        alert.addMonochromeDefaultButton(withTitle: "OK")
        alert.beginAcknowledgmentSheet(for: window)
    }

    override func read(from data: Data, ofType typeName: String) throws {
        let image = try ImageFile.decode(data, type: typeName)
        // AppKit reads on the main thread unless the document opts into concurrent reads.
        try MainActor.assumeIsolated {
            try withoutUndoRegistration {
                try canvas.replace(with: image)
            }
        }
    }

    override func data(ofType typeName: String) throws -> Data {
        try ImageFile.encode(canvas.image, type: typeName)
    }

    private func withoutUndoRegistration(_ update: () throws -> Void) rethrows {
        let manager = undoManager
        manager?.disableUndoRegistration()
        defer { manager?.enableUndoRegistration() }
        try update()
    }
}
