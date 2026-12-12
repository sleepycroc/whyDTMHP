import AppKit
import XCTest
@testable import whyDTMHP

final class CanvasSizingTests: XCTestCase {
    @MainActor
    func testNewMenuCreatesCleanWhiteCanvasAndRemembersAcceptedSize() throws {
        let controller = try XCTUnwrap(NSDocumentController.shared as? DrawingDocumentController)
        let suite = "whyDTMHPTests.CanvasSizing"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        controller.defaults = defaults
        defer {
            controller.defaults = .standard
            defaults.removePersistentDomain(forName: suite)
        }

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
        let originalContentSize = try XCTUnwrap(window.contentView).frame.size
        let sheet = try XCTUnwrap(window.attachedSheet)
        XCTAssertEqual(sheet.defaultButtonCell?.title, "Create")
        let content = try XCTUnwrap(sheet.contentView)
        let cancel = try XCTUnwrap(descendant(in: content) { (button: NSButton) in button.title == "Cancel" })
        XCTAssertEqual(cancel.keyEquivalent, "\u{1b}")
        let fields = try dimensionFields(in: sheet)
        XCTAssertEqual(fields.map(\.stringValue), ["800", "600"])
        fields[0].stringValue = "123"
        fields[1].stringValue = "91"
        window.endSheet(sheet, returnCode: .alertFirstButtonReturn)

        XCTAssertEqual(document.canvas.bounds.size, CGSize(width: 123, height: 91))
        XCTAssertEqual(window.contentView?.frame.size, originalContentSize)
        XCTAssertFalse(document.isDocumentEdited)
        XCTAssertFalse(try XCTUnwrap(document.undoManager).canUndo)
        let view = try canvasView(in: window)
        XCTAssertEqual(try renderedRGBA(in: view, at: CGPoint(x: 122, y: 90)), [255, 255, 255, 255])

        let next = try open()
        let nextWindow = try XCTUnwrap(next.windowForSheet)
        let nextSheet = try XCTUnwrap(nextWindow.attachedSheet)
        XCTAssertEqual(try dimensionFields(in: nextSheet).map(\.stringValue), ["123", "91"])
        nextWindow.endSheet(nextSheet, returnCode: .alertSecondButtonReturn)
        XCTAssertFalse(controller.documents.contains { $0 === next })
    }

    @MainActor
    func testOversizedShrinkRefusesWithoutChangingBitmapOrHistory() throws {
        let document = DrawingDocument()
        let originalSize = CGSize(width: 3000, height: 3000)
        try document.prepareNewCanvas(size: originalSize)
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowForSheet)
        let manager = try XCTUnwrap(window.undoManager)
        paintBlack(document.canvas, at: CGPoint(x: 2999, y: 2999))
        let original = try XCTUnwrap(document.canvas.image.dataProvider?.data) as Data

        try resize(document, to: CGSize(width: 1000, height: 1000))

        XCTAssertEqual(document.canvas.bounds.size, originalSize)
        XCTAssertTrue(try XCTUnwrap(document.canvas.image.dataProvider?.data) as Data == original)
        XCTAssertEqual(manager.undoActionName, "Edit Canvas")
        XCTAssertTrue(manager.canUndo)
        let refusal = try XCTUnwrap(window.attachedSheet)
        XCTAssertEqual(refusal.defaultButtonCell?.title, "OK")
        let escape = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: refusal.windowNumber, context: nil, characters: "\u{1b}",
            charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53
        ))
        NSApp.sendEvent(escape)
        XCTAssertNil(window.attachedSheet)
        manager.undo()
        XCTAssertTrue(manager.canRedo)
        manager.redo()
        XCTAssertTrue(try XCTUnwrap(document.canvas.image.dataProvider?.data) as Data == original)
    }

    @MainActor
    func testResizeExtendsWhiteToRightAndBottomWithoutMovingPixels() throws {
        let document = DrawingDocument()
        try document.prepareNewCanvas(size: CGSize(width: 20, height: 15))
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowForSheet)
        window.setContentSize(CGSize(width: 200, height: 120))
        let view = try canvasView(in: window)
        let mark = CGPoint(x: 6, y: 10)
        paintBlack(document.canvas, at: mark)

        try resize(document, to: CGSize(width: 30, height: 25))

        XCTAssertEqual(document.canvas.bounds.size, CGSize(width: 30, height: 25))
        XCTAssertEqual(try renderedRGBA(in: view, at: mark), [0, 0, 0, 255])
        XCTAssertEqual(try renderedRGBA(in: view, at: CGPoint(x: 29, y: 10)), [255, 255, 255, 255])
        XCTAssertEqual(try renderedRGBA(in: view, at: CGPoint(x: 6, y: 24)), [255, 255, 255, 255])
    }

    @MainActor
    func testCanvasSizeMenuShrinkThenUndoRestoresExactBitmapAndRenderedPixel() throws {
        let document = DrawingDocument()
        try document.prepareNewCanvas(size: CGSize(width: 40, height: 32))
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowForSheet)
        let view = try canvasView(in: window)
        let manager = try XCTUnwrap(window.undoManager)
        let retained = CGPoint(x: 3, y: 5)
        let cropped = CGPoint(x: 24, y: 22)
        paintBlack(document.canvas, at: retained)
        paintBlack(document.canvas, at: cropped)
        let original = try XCTUnwrap(document.canvas.image.dataProvider?.data) as Data

        try resize(document, to: CGSize(width: 20, height: 16))

        XCTAssertEqual(document.canvas.bounds.size, CGSize(width: 20, height: 16))
        XCTAssertEqual(try renderedRGBA(in: view, at: retained), [0, 0, 0, 255])
        XCTAssertNotEqual(try renderedRGBA(in: view, at: cropped), [0, 0, 0, 255])
        XCTAssertEqual(manager.undoActionName, "Canvas Size")
        manager.undo()
        XCTAssertEqual(document.canvas.bounds.size, CGSize(width: 40, height: 32))
        XCTAssertEqual(try XCTUnwrap(document.canvas.image.dataProvider?.data) as Data, original)
        XCTAssertEqual(try renderedRGBA(in: view, at: cropped), [0, 0, 0, 255])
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
        let content = try XCTUnwrap(window.contentView)
        return try ["Width", "Height"].map { label in
            try XCTUnwrap(descendant(in: content) { (view: NSTextField) in view.accessibilityLabel() == label })
        }
    }

    @MainActor
    private func canvasView(in window: NSWindow) throws -> CanvasView {
        let content = try XCTUnwrap(window.contentView)
        content.layoutSubtreeIfNeeded()
        return try XCTUnwrap(descendant(in: content) { (_: CanvasView) in true })
    }

    @MainActor
    private func descendant<View: NSView>(in root: NSView, matching predicate: (View) -> Bool) -> View? {
        if let match = root as? View, predicate(match) { return match }
        for child in root.subviews {
            if let match = descendant(in: child, matching: predicate) { return match }
        }
        return nil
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
    private func renderedRGBA(in view: CanvasView, at point: CGPoint) throws -> [Int] {
        let pixel = CGRect(origin: view.viewPoint(forCanvasPoint: point), size: CGSize(width: 1, height: 1))
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: pixel))
        view.cacheDisplay(in: pixel, to: bitmap)
        let color = try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB))
        return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
            .map { Int(($0 * 255).rounded()) }
    }
}
