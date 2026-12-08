import AppKit

@objc(DrawingDocument)
final class DrawingDocument: NSDocument {
    override class var autosavesInPlace: Bool { false }

    let canvas = Canvas()
    private var canvasHistory: CanvasHistory?

    override init() {
        super.init()
        undoManager = CanvasUndoManager()
        canvasHistory = CanvasHistory(canvas: canvas, document: self)
    }

    override func makeWindowControllers() {
        let window = NSWindow(
            contentRect: canvas.bounds,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentView = CanvasView(canvas: canvas)
        window.center()
        addWindowController(NSWindowController(window: window))
    }

    override func read(from data: Data, ofType typeName: String) throws {
        throw CocoaError(.fileReadUnsupportedScheme)
    }

    override func data(ofType typeName: String) throws -> Data {
        throw CocoaError(.fileWriteUnsupportedScheme)
    }
}
