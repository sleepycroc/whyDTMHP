import AppKit

@objc(DrawingDocument)
final class DrawingDocument: NSDocument {
    override class var autosavesInPlace: Bool { false }

    override func makeWindowControllers() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 440),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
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
