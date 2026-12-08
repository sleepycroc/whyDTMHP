import AppKit

final class DrawingDocumentController: NSDocumentController {
    private static let newCanvasSizeKey = "NewCanvasSize"

    override func openUntitledDocumentAndDisplay(_ displayDocument: Bool) throws -> NSDocument {
        let document = try super.openUntitledDocumentAndDisplay(displayDocument)
        if displayDocument,
           let drawing = document as? DrawingDocument,
           let window = drawing.windowControllers.first?.window {
            let defaults = UserDefaults.standard
            let size: CGSize
            if let saved = defaults.array(forKey: Self.newCanvasSizeKey) as? [Int], saved.count == 2 {
                size = CGSize(width: saved[0], height: saved[1])
            } else {
                size = Canvas.defaultSize
            }
            CanvasSizeSheet(title: "New Canvas", confirmTitle: "Create", size: size)
                .present(on: window) { [weak drawing, weak window] size in
                    guard let drawing else { return }
                    guard let size else {
                        drawing.close()
                        return
                    }
                    do {
                        try drawing.prepareNewCanvas(size: size)
                        defaults.set([Int(size.width), Int(size.height)], forKey: Self.newCanvasSizeKey)
                        if let window, let visibleFrame = window.screen?.visibleFrame {
                            let titleBarHeight = window.frame.height - window.contentRect(forFrameRect: window.frame).height
                            window.setContentSize(CGSize(
                                width: min(size.width, visibleFrame.width),
                                height: min(size.height, visibleFrame.height - titleBarHeight)
                            ))
                            window.center()
                        }
                    } catch {
                        drawing.close()
                        self.presentError(error)
                    }
                }
        }
        return document
    }
}
