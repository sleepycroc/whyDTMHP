import AppKit
import XCTest
@testable import whyDTMHP

final class CanvasHistoryTests: XCTestCase {
    @MainActor
    func testOneUndoReversesAnEntireGroupInReverseOrder() throws {
        let document = DrawingDocument()
        let manager = try XCTUnwrap(document.undoManager)
        let canvas = document.canvas
        let original = try bytes(canvas.image)

        canvas.beginGroup(name: "Stroke")
        paint(canvas, x: 1, gray: 0)
        paint(canvas, x: 1, gray: 0.5)
        paint(canvas, x: 2, gray: 0)
        canvas.endGroup()

        XCTAssertTrue(document.isDocumentEdited)
        XCTAssertEqual(manager.undoActionName, "Stroke")
        manager.undo()
        XCTAssertEqual(try bytes(canvas.image), original)
        XCTAssertFalse(manager.canUndo)
        XCTAssertFalse(document.isDocumentEdited)
        manager.redo()
        XCTAssertTrue(document.isDocumentEdited)
    }

    @MainActor
    func testTwoGroupsUndoSeparately() throws {
        let document = DrawingDocument()
        let manager = try XCTUnwrap(document.undoManager)
        let canvas = document.canvas
        let original = try bytes(canvas.image)
        canvas.beginGroup(name: "First")
        paint(canvas, x: 1, gray: 0)
        canvas.endGroup()
        let first = try bytes(canvas.image)
        canvas.beginGroup(name: "Second")
        paint(canvas, x: 2, gray: 0)
        canvas.endGroup()

        manager.undo()
        XCTAssertEqual(try bytes(canvas.image), first)
        manager.undo()
        XCTAssertEqual(try bytes(canvas.image), original)
    }

    @MainActor
    func testUndoAndRedoWaitForAnOpenGroupToFinish() throws {
        let document = DrawingDocument()
        let manager = try XCTUnwrap(document.undoManager)
        let canvas = document.canvas
        let original = try bytes(canvas.image)
        canvas.beginGroup(name: "First")
        paint(canvas, x: 1, gray: 0)
        canvas.endGroup()
        let black = try bytes(canvas.image)

        canvas.beginGroup(name: "Second")
        paint(canvas, x: 1, gray: 0.5)
        let gray = try bytes(canvas.image)
        XCTAssertFalse(manager.canUndo)
        manager.undo()
        XCTAssertEqual(try bytes(canvas.image), gray)
        XCTAssertTrue(document.isDocumentEdited)
        canvas.endGroup()

        manager.undo()
        XCTAssertEqual(try bytes(canvas.image), black)
        XCTAssertTrue(document.isDocumentEdited)
        manager.undo()
        XCTAssertEqual(try bytes(canvas.image), original)
        XCTAssertFalse(document.isDocumentEdited)
        XCTAssertFalse(manager.canUndo)

        XCTAssertTrue(manager.canRedo)
        canvas.beginGroup(name: "Unfinished")
        XCTAssertFalse(manager.canRedo)
        manager.redo()
        XCTAssertEqual(try bytes(canvas.image), original)
        XCTAssertFalse(document.isDocumentEdited)
        canvas.endGroup()
        manager.redo()
        XCTAssertEqual(try bytes(canvas.image), black)
        XCTAssertTrue(document.isDocumentEdited)
    }

    @MainActor
    func testReplacementWithRegistrationDisabledIsACleanUndoBaseline() throws {
        let document = NSDocument()
        let manager = try XCTUnwrap(document.undoManager)
        let canvas = Canvas()
        let cap = 1024 // A load replaces the large default bitmap, but edits to the loaded image fit.
        let history = CanvasHistory(canvas: canvas, document: document, byteCap: cap)
        let source = Canvas()
        try source.resize(to: CGSize(width: 2, height: 1), anchor: .topLeft, fill: CGColor(gray: 1, alpha: 1))
        paint(source, x: 1, gray: 0)
        let loaded = try bytes(source.image)

        manager.disableUndoRegistration()
        do {
            defer { manager.enableUndoRegistration() }
            try canvas.replace(with: source.image)
        }
        XCTAssertEqual(try bytes(canvas.image), loaded)
        XCTAssertEqual(history.storedBytes, 0)
        XCTAssertFalse(manager.canUndo)
        XCTAssertFalse(document.isDocumentEdited)

        paint(source, x: 1, gray: 0.5)
        try canvas.replace(with: source.image)
        XCTAssertGreaterThan(history.storedBytes, 0)
        XCTAssertTrue(manager.canUndo)
        XCTAssertTrue(document.isDocumentEdited)
        manager.undo()
        XCTAssertEqual(try bytes(canvas.image), loaded)
        XCTAssertFalse(manager.canUndo)
        XCTAssertFalse(document.isDocumentEdited)
    }

    @MainActor
    func testStandaloneEditAndRedoRestoreExactPixels() throws {
        let document = DrawingDocument()
        let manager = try XCTUnwrap(document.undoManager)
        let canvas = document.canvas
        let original = try bytes(canvas.image)
        let region = CGRect(x: 7, y: 9, width: 2, height: 2)
        canvas.edit(dirtyRect: region) { context in
            context.clear(region)
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 0.5)
            context.fill(CGRect(x: 8, y: 9, width: 1, height: 1))
        }
        let changed = try bytes(canvas.image)

        manager.undo()
        XCTAssertEqual(try bytes(canvas.image), original)
        manager.redo()
        XCTAssertEqual(try bytes(canvas.image), changed)
    }

    @MainActor
    func testUndoShrinkRestoresOriginalDimensionsAndCroppedPixels() throws {
        let document = DrawingDocument()
        let manager = try XCTUnwrap(document.undoManager)
        let canvas = document.canvas
        paint(canvas, x: 7, gray: 0)
        let original = try bytes(canvas.image)
        let originalBounds = canvas.bounds
        try canvas.resize(to: CGSize(width: 2, height: 2), anchor: .topLeft, fill: CGColor(gray: 1, alpha: 1))

        manager.undo()
        XCTAssertEqual(canvas.bounds, originalBounds)
        XCTAssertEqual(try bytes(canvas.image), original)
    }

    @MainActor
    func testBudgetEvictsOldestAndDropsAnOversizedGroupAtomically() throws {
        let canvas = Canvas()
        let document = NSDocument()
        let manager = try XCTUnwrap(document.undoManager)
        let dot = CGRect(x: 0, y: 0, width: 1, height: 1)
        var pairBytes = 0
        canvas.onEdit = { _, before, after in
            pairBytes = before.bytesPerRow * before.height + after.bytesPerRow * after.height
        }
        canvas.edit(dirtyRect: dot) { _ in }
        let cap = 2 * pairBytes
        let history = CanvasHistory(canvas: canvas, document: document, byteCap: cap)

        paint(canvas, x: 1, gray: 0)
        let oldest = try bytes(canvas.image)
        paint(canvas, x: 2, gray: 0)
        paint(canvas, x: 3, gray: 0)
        XCTAssertEqual(history.storedBytes, cap)
        manager.undo()
        manager.undo()
        XCTAssertEqual(try bytes(canvas.image), oldest)
        XCTAssertFalse(manager.canUndo)
        manager.redo()
        XCTAssertEqual(history.storedBytes, cap, "Redo uses the same stored pair")

        canvas.beginGroup(name: "Over Budget")
        for x in 4...7 {
            paint(canvas, x: x, gray: 0)
            XCTAssertLessThanOrEqual(history.storedBytes, cap)
        }
        canvas.endGroup()
        XCTAssertEqual(history.storedBytes, 0)
        XCTAssertFalse(manager.canUndo)
        XCTAssertFalse(manager.canRedo)
        XCTAssertTrue(document.isDocumentEdited)
    }

    @MainActor
    func testLargeSolidEditUndoesAndRedoesWithoutEvictingPriorStroke() throws {
        let document = DrawingDocument()
        let canvas = document.canvas
        let undo = try XCTUnwrap(document.undoManager)
        try document.prepareNewCanvas(size: CGSize(width: 2560, height: 1800))
        let blank = try bytes(canvas.image)
        paint(canvas, x: 1, gray: 0)
        let withStroke = try bytes(canvas.image)

        canvas.edit(dirtyRect: canvas.bounds) {
            $0.setFillColor(gray: 0.5, alpha: 1)
            $0.fill(canvas.bounds)
        }
        let filled = try bytes(canvas.image)

        undo.undo()
        XCTAssertTrue(try bytes(canvas.image) == withStroke)
        XCTAssertTrue(undo.canUndo)
        undo.redo()
        XCTAssertTrue(try bytes(canvas.image) == filled)
        undo.undo()
        undo.undo()
        XCTAssertTrue(try bytes(canvas.image) == blank)
        XCTAssertFalse(undo.canUndo)
    }

    @MainActor
    private func paint(_ canvas: Canvas, x: Int, gray: CGFloat) {
        let dot = CGRect(x: x, y: 0, width: 1, height: 1)
        canvas.edit(dirtyRect: dot) {
            $0.setFillColor(gray: gray, alpha: 1)
            $0.fill(dot)
        }
    }

    private func bytes(_ image: CGImage) throws -> Data {
        try XCTUnwrap(image.dataProvider?.data) as Data
    }
}
