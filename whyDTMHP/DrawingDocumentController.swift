import AppKit

final class DrawingDocumentController: NSDocumentController {
    private static let newCanvasSizeKey = "NewCanvasSize"

    /// Where the last accepted canvas size is remembered; tests swap in a private suite.
    var defaults = UserDefaults.standard

    private var rememberedCanvasSize: CGSize {
        if let saved = defaults.array(forKey: Self.newCanvasSizeKey) as? [Int], saved.count == 2 {
            return CGSize(width: saved[0], height: saved[1])
        }
        return Canvas.defaultSize
    }

    /// Launch and Dock reopen land here: a ready canvas at the last-used size, with no sheet.
    override func openUntitledDocumentAndDisplay(_ displayDocument: Bool) throws -> NSDocument {
        let document = try super.openUntitledDocumentAndDisplay(false)
        if let drawing = document as? DrawingDocument {
            try drawing.prepareNewCanvas(size: rememberedCanvasSize)
        }
        if displayDocument {
            document.makeWindowControllers()
            document.showWindows()
        }
        return document
    }

    /// File > New asks for the size; Cancel closes only that document.
    override func newDocument(_ sender: Any?) {
        let document: NSDocument
        do {
            document = try openUntitledDocumentAndDisplay(true)
        } catch {
            presentError(error)
            return
        }
        guard let drawing = document as? DrawingDocument, let window = drawing.windowForSheet else { return }
        CanvasSizeSheet(title: "New Canvas", confirmTitle: "Create", size: drawing.canvas.bounds.size)
            .present(on: window) { [weak drawing] size in
                guard let drawing else { return }
                guard let size else {
                    drawing.close()
                    return
                }
                do {
                    try drawing.prepareNewCanvas(size: size)
                    self.defaults.set([Int(size.width), Int(size.height)], forKey: Self.newCanvasSizeKey)
                } catch {
                    drawing.close()
                    self.presentError(error)
                }
            }
    }
}
