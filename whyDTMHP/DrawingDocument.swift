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
    }

    override func makeWindowControllers() {
        let view = DocumentView(canvas: canvas, toolState: toolState)
        let window = NSWindow(
            contentRect: view.frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentMinSize = NSSize(width: 280, height: 160)
        window.contentView = view
        window.initialFirstResponder = view.canvasView
        window.center()
        addWindowController(NSWindowController(window: window))
    }

    override func read(from data: Data, ofType typeName: String) throws {
        let image = try ImageFile.decode(data, type: typeName)
        // AppKit reads on the main thread unless the document opts into concurrent reads.
        try MainActor.assumeIsolated {
            let manager = undoManager
            manager?.disableUndoRegistration()
            defer { manager?.enableUndoRegistration() }
            try canvas.replace(with: image)
        }
    }

    override func data(ofType typeName: String) throws -> Data {
        try ImageFile.encode(canvas.image, type: typeName)
    }
}
