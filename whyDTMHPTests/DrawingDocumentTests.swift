import AppKit
import XCTest
@testable import whyDTMHP

final class DrawingDocumentTests: XCTestCase {
    @MainActor
    func testCanvasViewRendersOpaqueWhiteThenEditedPixel() throws {
        let document = DrawingDocument()
        document.makeWindowControllers()
        defer { document.close() }
        let content = try XCTUnwrap(document.windowControllers.first?.window?.contentView as? DocumentView)
        content.layoutSubtreeIfNeeded()
        let view = content.canvasView
        let pixelRect = CGRect(x: 90, y: 120, width: 1, height: 1)

        func renderedRGBA() throws -> [Int] {
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: pixelRect))
            view.cacheDisplay(in: pixelRect, to: bitmap)
            let color = try XCTUnwrap(
                bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB)
            )
            return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
                .map { Int(($0 * 255).rounded()) }
        }

        XCTAssertEqual(try renderedRGBA(), [255, 255, 255, 255], "A fresh document renders opaque white")

        document.canvas.edit(dirtyRect: pixelRect) { context in
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(pixelRect)
        }

        XCTAssertEqual(try renderedRGBA(), [0, 0, 0, 255], "The same view pixel renders the edit")
    }

    @MainActor
    func testOffsetCanvasViewRendersUndoAndRedoThroughTheDocument() throws {
        let document = DrawingDocument()
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowControllers.first?.window)
        // Exercise an offset even before the toolbar supplies a wrapper.
        if let canvas = window.contentView as? CanvasView {
            let wrapper = NSView(frame: canvas.frame)
            window.contentView = wrapper
            canvas.setFrameOrigin(CGPoint(x: 32, y: 24))
            wrapper.addSubview(canvas)
        }
        let root = try XCTUnwrap(window.contentView)
        let view = try XCTUnwrap(canvasView(in: root))
        let manager = try XCTUnwrap(window.undoManager)
        XCTAssertTrue(manager === document.undoManager)
        let pixel = CGRect(x: 90, y: 120, width: 1, height: 1)

        func renderedRed() throws -> Int {
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: pixel))
            view.cacheDisplay(in: pixel, to: bitmap)
            let color = try XCTUnwrap(
                bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB)
            )
            return Int((color.redComponent * 255).rounded())
        }

        document.canvas.edit(dirtyRect: pixel) {
            $0.setFillColor(gray: 0, alpha: 1)
            $0.fill(pixel)
        }
        manager.undo()
        XCTAssertEqual(try renderedRed(), 255)
        manager.redo()
        XCTAssertEqual(try renderedRed(), 0)
    }

    @MainActor
    private func canvasView(in view: NSView) -> CanvasView? {
        if let canvas = view as? CanvasView { return canvas }
        return view.subviews.lazy.compactMap { self.canvasView(in: $0) }.first
    }

    @MainActor
    func testFreshWindowDisablesEditMenuUndoAndRedo() throws {
        let document = DrawingDocument()
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowControllers.first?.window)
        let edit = try XCTUnwrap(NSApplication.shared.mainMenu?.items.compactMap(\.submenu).first { $0.title == "Edit" })
        let undo = try XCTUnwrap(edit.item(withTitle: "Undo"))
        let redo = try XCTUnwrap(edit.item(withTitle: "Redo"))
        XCTAssertEqual(undo.keyEquivalent, "z")
        XCTAssertEqual(undo.keyEquivalentModifierMask, [.command])
        XCTAssertEqual(redo.keyEquivalent, "z")
        XCTAssertEqual(redo.keyEquivalentModifierMask, [.command, .shift])
        for item in [undo, redo] {
            let action = try XCTUnwrap(item.action)
            XCTAssertTrue(window.responds(to: action))
            XCTAssertFalse(window.validateMenuItem(item))
        }
    }

    @MainActor
    func testUntitledDocumentReportsUnsupportedWrite() {
        let document = DrawingDocument()

        XCTAssertThrowsError(try document.data(ofType: "io.github.sleepycroc.whydtmhp.document")) { error in
            XCTAssertEqual((error as? CocoaError)?.code, .fileWriteUnsupportedScheme)
        }
    }
}
