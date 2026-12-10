import AppKit
import XCTest
@testable import whyDTMHP

final class TextToolTests: XCTestCase {
    @MainActor
    func testReturnCommitsOneLineAtClickAndAllowsANewLine() throws {
        let fixture = try Fixture()
        let original = try pixels(fixture.canvas.image)
        let undo = try XCTUnwrap(fixture.document.undoManager)
        try fixture.click(at: CGPoint(x: 20, y: 18))
        try fixture.type("Paint")

        try fixture.pressReturn()

        let ink = try inkBounds(in: NSBitmapImageRep(cgImage: fixture.canvas.image))
        XCTAssertTrue(CGRect(x: 20, y: 18, width: 60, height: 25).contains(ink), "Ink: \(ink)")
        XCTAssertGreaterThan(ink.width, 24)
        XCTAssertEqual(undo.undoActionName, "Text")
        let firstLine = try pixels(fixture.canvas.image)
        try fixture.type("#")
        try fixture.pressReturn()
        XCTAssertEqual(try pixels(fixture.canvas.image), firstLine)

        try fixture.click(at: CGPoint(x: 20, y: 55))
        try fixture.type("Next")
        try fixture.pressReturn()
        XCTAssertNotEqual(try pixels(fixture.canvas.image), firstLine)
        undo.undo()
        XCTAssertEqual(try pixels(fixture.canvas.image), firstLine)
        undo.undo()
        XCTAssertEqual(try pixels(fixture.canvas.image), original)
        XCTAssertFalse(undo.canUndo)
    }

    @MainActor
    func testSwitchingToolsCommitsTheOpenDraftAsOneUndoStep() throws {
        let fixture = try Fixture()
        let original = try pixels(fixture.canvas.image)
        let undo = try XCTUnwrap(fixture.document.undoManager)
        // Without a draft, switching tools must not touch the canvas.
        XCTAssertTrue(fixture.state.select(key: "b"))
        XCTAssertTrue(fixture.state.select(key: "t"))
        XCTAssertFalse(undo.canUndo)
        try fixture.click(at: CGPoint(x: 20, y: 18))
        try fixture.type("Draft")

        // The tool bar and the Tools menu both switch through ToolState.select(key:).
        XCTAssertTrue(fixture.state.select(key: "b"))

        let ink = try inkBounds(in: NSBitmapImageRep(cgImage: fixture.canvas.image))
        XCTAssertTrue(CGRect(x: 20, y: 18, width: 60, height: 25).contains(ink), "Ink: \(ink)")
        XCTAssertGreaterThan(ink.width, 24)
        XCTAssertEqual(undo.undoActionName, "Text")
        XCTAssertTrue(fixture.state.select(key: "t"))
        XCTAssertFalse(try XCTUnwrap(fixture.state.currentTool).capturesKeyboard, "The draft was closed")
        undo.undo()
        XCTAssertEqual(try pixels(fixture.canvas.image), original)
        XCTAssertFalse(undo.canUndo)
    }

    @MainActor
    func testClickElsewhereCommitsWithinTheNewClickGroup() throws {
        let fixture = try Fixture()
        let original = try pixels(fixture.canvas.image)
        let undo = try XCTUnwrap(fixture.document.undoManager)
        try fixture.click(at: CGPoint(x: 20, y: 18))
        try fixture.type("First")

        try fixture.click(at: CGPoint(x: 20, y: 55))

        let ink = try inkBounds(in: NSBitmapImageRep(cgImage: fixture.canvas.image))
        XCTAssertTrue(CGRect(x: 20, y: 18, width: 60, height: 25).contains(ink), "Ink: \(ink)")
        XCTAssertEqual(undo.undoActionName, "Text")
        undo.undo()
        XCTAssertEqual(try pixels(fixture.canvas.image), original)
        XCTAssertFalse(undo.canUndo)
    }

    @MainActor
    func testEscapeClearsRenderedDraftWithoutEditingTheCanvas() throws {
        let fixture = try Fixture()
        let original = try pixels(fixture.canvas.image)
        let emptyFrame = try fixture.render().tiffRepresentation
        try fixture.click(at: CGPoint(x: 20, y: 18))
        try fixture.type("Cancel")
        XCTAssertNotEqual(try fixture.render().tiffRepresentation, emptyFrame)

        try fixture.type("\u{1B}")

        XCTAssertEqual(try fixture.render().tiffRepresentation, emptyFrame)
        XCTAssertEqual(try pixels(fixture.canvas.image), original)
        XCTAssertEqual(fixture.document.undoManager?.canUndo, false)
    }

    @MainActor
    func testPreviewRendersTypedGlyphsInPrimaryColorAtToolSize() throws {
        let fixture = try Fixture()
        let original = try pixels(fixture.canvas.image)
        fixture.state.primaryColor = NSColor(srgbRed: 0.75, green: 0, blue: 0, alpha: 1)
        try fixture.click(at: CGPoint(x: 20, y: 18))
        try fixture.type("H")
        let small = try inkBounds(in: fixture.render(), redOnly: true)

        fixture.state.textSize = 32
        try fixture.type("H")

        let large = try inkBounds(in: fixture.render(), redOnly: true)
        XCTAssertTrue(CGRect(x: 20, y: 18, width: 65, height: 42).contains(large), "Ink: \(large)")
        XCTAssertGreaterThan(large.width, 20, "Preview must render glyphs, not just the caret")
        XCTAssertGreaterThan(large.height, small.height * 1.5)
        XCTAssertEqual(try pixels(fixture.canvas.image), original)
    }

    @MainActor
    func testOpenDraftTypesHangulInsteadOfSwitchingTools() throws {
        let fixture = try Fixture()
        try fixture.click(at: CGPoint(x: 20, y: 18))
        let emptyDraft = try fixture.render().tiffRepresentation

        // Korean 2-Set types "ㅠ" on the B key; the draft keeps it instead of selecting the brush.
        try fixture.type("ㅠ", keyCode: 11)

        XCTAssertTrue(fixture.state.currentTool is TextTool)
        XCTAssertNotEqual(try fixture.render().tiffRepresentation, emptyDraft)
    }

    @MainActor
    func testSpaceSeparatesBothWordsInTheCommittedLine() throws {
        let fixture = try Fixture()
        let point = CGPoint(x: 20, y: 18)
        let undo = try XCTUnwrap(fixture.document.undoManager)
        try fixture.click(at: point)
        try fixture.type("twowords")
        try fixture.pressReturn()
        let joined = try committedLine(in: fixture)
        undo.undo()
        try fixture.click(at: point)

        try fixture.type("two words")
        try fixture.pressReturn()

        let spaced = try committedLine(in: fixture)
        XCTAssertEqual(spaced.minY, joined.minY)
        XCTAssertEqual(spaced.minX, joined.minX)
        XCTAssertTrue((2...8).contains(spaced.width - joined.width), "Joined: \(joined); spaced: \(spaced)")
        XCTAssertEqual(fixture.view.canvasPoint(for: point), point)
    }

    @MainActor
    func testSpacePansWithTextSelectedAfterDraftIsCommitted() throws {
        let fixture = try Fixture()
        let start = CGPoint(x: 20, y: 18)
        let end = CGPoint(x: 36, y: 30)
        try fixture.click(at: start)
        try fixture.type("Done")
        try fixture.pressReturn()
        let committed = try pixels(fixture.canvas.image)

        try fixture.type(" ")
        fixture.view.mouseDown(with: try fixture.mouse(.leftMouseDown, at: start))
        fixture.view.mouseDragged(with: try fixture.mouse(.leftMouseDragged, at: end))
        fixture.view.mouseUp(with: try fixture.mouse(.leftMouseUp, at: end))

        XCTAssertEqual(fixture.view.canvasPoint(for: end), start)
        XCTAssertEqual(try pixels(fixture.canvas.image), committed)
    }

    @MainActor
    func testInterruptedTextClickLeavesDraftCommitUndoable() throws {
        let fixture = try Fixture()
        let original = try pixels(fixture.canvas.image)
        let undo = try XCTUnwrap(fixture.document.undoManager)
        fixture.view.mouseDown(with: try fixture.mouse(.leftMouseDown, at: CGPoint(x: 20, y: 18)))
        XCTAssertTrue(fixture.view.resignFirstResponder())
        try fixture.type("Draft")

        try fixture.pressReturn()

        XCTAssertNotEqual(try pixels(fixture.canvas.image), original)
        XCTAssertEqual(undo.undoActionName, "Text")
        undo.undo()
        XCTAssertEqual(try pixels(fixture.canvas.image), original)
    }

    @MainActor
    func testTextDraftsDoNotKeepTheDocumentToolStateAndCanvasAlive() throws {
        weak var released: ToolState?
        weak var releasedCanvas: Canvas?
        // AppKit autoreleases objects that reference the views; drain them before checking.
        try autoreleasepool {
            try MainActor.assumeIsolated {
                let document = try useTextDraftsInADocument()
                (released, releasedCanvas) = (document.state, document.canvas)
            }
        }

        XCTAssertNil(released, "Committed, cancelled and open drafts release the document's tool state")
        XCTAssertNil(releasedCanvas, "and its canvas bitmap")
    }

    /// Builds the views a document builds, then commits one draft, cancels one and leaves one open.
    @MainActor
    private func useTextDraftsInADocument() throws -> (state: ToolState, canvas: Canvas) {
        let canvas = Canvas()
        let state = ToolState()
        let view = DocumentView(canvas: canvas, toolState: state).canvasView
        func press(_ text: String, keyCode: UInt16 = 0) throws {
            view.keyDown(with: try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false,
                keyCode: keyCode
            )))
        }
        func mouse(_ type: NSEvent.EventType, _ y: CGFloat) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: view.convert(CGPoint(x: 20, y: y), to: nil), modifierFlags: [],
                timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        func click(_ y: CGFloat) throws {
            view.mouseDown(with: try mouse(.leftMouseDown, y))
            view.mouseUp(with: try mouse(.leftMouseUp, y))
        }
        try press("t")
        try click(18)
        try press("A")
        try press("\r", keyCode: 36)
        try click(55)
        try press("B")
        try press("\u{1B}", keyCode: 53)
        try click(90)
        try press("C")
        XCTAssertEqual(state.currentTool?.capturesKeyboard, true, "The last draft is still open")
        return (state, canvas)
    }

    @MainActor
    private func committedLine(in fixture: Fixture) throws -> CGRect {
        let image = try XCTUnwrap(fixture.canvas.image.cropping(to: fixture.view.bounds))
        return try inkBounds(in: NSBitmapImageRep(cgImage: image))
    }

    private func pixels(_ image: CGImage) throws -> Data {
        try XCTUnwrap(image.dataProvider?.data) as Data
    }

    private func inkBounds(in image: NSBitmapImageRep, redOnly: Bool = false) throws -> CGRect {
        let scale = CGFloat(image.pixelsWide) / image.size.width
        var bounds = CGRect.null
        for y in 0..<image.pixelsHigh {
            for x in 0..<image.pixelsWide {
                let color = try XCTUnwrap(image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                let ink = redOnly ? color.redComponent - color.greenComponent > 0.35 : color.greenComponent < 0.6
                if ink {
                    bounds = bounds.union(CGRect(x: CGFloat(x) / scale, y: CGFloat(y) / scale,
                                                 width: 1 / scale, height: 1 / scale))
                }
            }
        }
        XCTAssertFalse(bounds.isNull, "Expected drawn ink")
        return bounds
    }
}

@MainActor
private struct Fixture {
    let document = DrawingDocument()
    let state: ToolState
    let view: CanvasView
    var canvas: Canvas { document.canvas }

    init() throws {
        // Include another tool so this exercises the real T shortcut, not the default selection.
        state = ToolState(registry: ToolRegistry(tools: [StrokeProbe(key: "p")] + ToolRegistry.all))
        try document.prepareNewCanvas(size: CGSize(width: 128, height: 96))
        view = CanvasView(canvas: document.canvas, toolState: state)
        try type("T")
    }

    func click(at point: CGPoint) throws {
        view.mouseDown(with: try mouse(.leftMouseDown, at: point))
        view.mouseUp(with: try mouse(.leftMouseUp, at: point))
    }

    func mouse(_ type: NSEvent.EventType, at point: CGPoint) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }

    func pressReturn() throws { try type("\r", keyCode: 36) }

    func type(_ characters: String, keyCode: UInt16 = 0) throws {
        for character in characters {
            let text = String(character)
            view.keyDown(with: try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, characters: text, charactersIgnoringModifiers: text,
                isARepeat: false, keyCode: character == " " ? 49 : keyCode
            )))
        }
    }

    func render() throws -> NSBitmapImageRep {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }
}
