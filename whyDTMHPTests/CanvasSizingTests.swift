import AppKit
import XCTest
@testable import whyDTMHP

final class CanvasSizingTests: XCTestCase {
    @MainActor
    func testNewMenuCreatesCleanWhiteCanvasAndRemembersAcceptedSize() throws {
        let defaults = UserDefaults.standard
        let key = "NewCanvasSize"
        let saved = defaults.object(forKey: key)
        defaults.removeObject(forKey: key)
        defer { defaults.set(saved, forKey: key) }

        let controller = NSDocumentController.shared
        let new = try menuItem("New", in: "File")
        XCTAssertEqual(new.keyEquivalent, "n")
        XCTAssertEqual(new.keyEquivalentModifierMask, [.command])
        let action = try XCTUnwrap(new.action)
        func open() throws -> DrawingDocument {
            let existing = controller.documents
            XCTAssertTrue(NSApp.sendAction(action, to: controller, from: new))
            return try XCTUnwrap(controller.documents.compactMap { $0 as? DrawingDocument }
                .first { document in !existing.contains { $0 === document } })
        }

        let document = try open()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowForSheet)
        let sheet = try XCTUnwrap(window.attachedSheet)
        let fields = try dimensionFields(in: sheet)
        XCTAssertEqual(fields.map(\.stringValue), ["800", "600"])
        fields[0].stringValue = "123"
        fields[1].stringValue = "91"
        window.endSheet(sheet, returnCode: .alertFirstButtonReturn)

        XCTAssertEqual(document.canvas.bounds.size, CGSize(width: 123, height: 91))
        XCTAssertFalse(document.isDocumentEdited)
        XCTAssertFalse(try XCTUnwrap(document.undoManager).canUndo)
        let view = try XCTUnwrap(window.contentView)
        XCTAssertEqual(try renderedGray(in: view, at: CGPoint(x: 122, y: 90)), 255)

        let next = try open()
        let nextWindow = try XCTUnwrap(next.windowForSheet)
        let nextSheet = try XCTUnwrap(nextWindow.attachedSheet)
        XCTAssertEqual(try dimensionFields(in: nextSheet).map(\.stringValue), ["123", "91"])
        nextWindow.endSheet(nextSheet, returnCode: .alertSecondButtonReturn)
        XCTAssertFalse(controller.documents.contains { $0 === next })
    }

    @MainActor
    func testResizeExtendsWhiteToRightAndBottomWithoutMovingPixels() throws {
        let document = DrawingDocument()
        try document.prepareNewCanvas(size: CGSize(width: 20, height: 15))
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowForSheet)
        window.setContentSize(CGSize(width: 200, height: 120))
        let view = try XCTUnwrap(window.contentView)
        let mark = CGPoint(x: 6, y: 10)
        paintBlack(document.canvas, at: mark)

        try resize(document, to: CGSize(width: 30, height: 25))

        XCTAssertEqual(document.canvas.bounds.size, CGSize(width: 30, height: 25))
        XCTAssertEqual(try renderedGray(in: view, at: mark), 0)
        XCTAssertEqual(try renderedGray(in: view, at: CGPoint(x: 29, y: 10)), 255)
        XCTAssertEqual(try renderedGray(in: view, at: CGPoint(x: 6, y: 24)), 255)
    }

    @MainActor
    func testCanvasSizeMenuShrinkThenUndoRestoresExactBitmapAndRenderedPixel() throws {
        let document = DrawingDocument()
        try document.prepareNewCanvas(size: CGSize(width: 40, height: 32))
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowForSheet)
        let view = try XCTUnwrap(window.contentView)
        let manager = try XCTUnwrap(window.undoManager)
        let retained = CGPoint(x: 3, y: 5)
        let cropped = CGPoint(x: 24, y: 22)
        paintBlack(document.canvas, at: retained)
        paintBlack(document.canvas, at: cropped)
        let original = try XCTUnwrap(document.canvas.image.dataProvider?.data) as Data

        try resize(document, to: CGSize(width: 20, height: 16))

        XCTAssertEqual(document.canvas.bounds.size, CGSize(width: 20, height: 16))
        XCTAssertEqual(try renderedGray(in: view, at: retained), 0)
        XCTAssertNotEqual(try renderedGray(in: view, at: cropped), 0)
        XCTAssertEqual(manager.undoActionName, "Canvas Size")
        manager.undo()
        XCTAssertEqual(document.canvas.bounds.size, CGSize(width: 40, height: 32))
        XCTAssertEqual(try XCTUnwrap(document.canvas.image.dataProvider?.data) as Data, original)
        XCTAssertEqual(try renderedGray(in: view, at: cropped), 0)
    }

    @MainActor
    private func resize(_ document: DrawingDocument, to size: CGSize) throws {
        let window = try XCTUnwrap(document.windowForSheet)
        let item = try menuItem("Canvas Size…", in: "Image")
        let action = try XCTUnwrap(item.action)
        XCTAssertTrue(NSApp.sendAction(action, to: document, from: item))
        let sheet = try XCTUnwrap(window.attachedSheet)
        let fields = try dimensionFields(in: sheet)
        XCTAssertEqual(fields.map(\.stringValue), [
            String(Int(document.canvas.bounds.width)), String(Int(document.canvas.bounds.height))
        ])
        fields[0].stringValue = String(Int(size.width))
        fields[1].stringValue = String(Int(size.height))
        window.endSheet(sheet, returnCode: .alertFirstButtonReturn)
    }

    @MainActor
    private func menuItem(_ title: String, in menu: String) throws -> NSMenuItem {
        try XCTUnwrap(NSApp.mainMenu?.items.compactMap(\.submenu)
            .first { $0.title == menu }?.item(withTitle: title))
    }

    @MainActor
    private func dimensionFields(in window: NSWindow) throws -> [NSTextField] {
        func grid(in view: NSView) -> NSGridView? {
            (view as? NSGridView) ?? view.subviews.lazy.compactMap { grid(in: $0) }.first
        }
        let content = try XCTUnwrap(window.contentView)
        let accessory = try XCTUnwrap(grid(in: content))
        return try (0..<2).map {
            try XCTUnwrap(accessory.cell(atColumnIndex: 1, rowIndex: $0).contentView as? NSTextField)
        }
    }

    @MainActor
    private func paintBlack(_ canvas: Canvas, at point: CGPoint) {
        let pixel = CGRect(origin: point, size: CGSize(width: 1, height: 1))
        canvas.edit(dirtyRect: pixel) {
            $0.setFillColor(gray: 0, alpha: 1)
            $0.fill(pixel)
        }
    }

    @MainActor
    private func renderedGray(in view: NSView, at point: CGPoint) throws -> Int {
        let pixel = CGRect(origin: point, size: CGSize(width: 1, height: 1))
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: pixel))
        view.cacheDisplay(in: pixel, to: bitmap)
        let color = try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB))
        return Int((color.redComponent * 255).rounded())
    }
}
