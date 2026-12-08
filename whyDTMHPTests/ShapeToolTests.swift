import AppKit
import XCTest
@testable import whyDTMHP

final class ShapeToolTests: XCTestCase {
    @MainActor
    func testShiftSnapsLinesToHorizontalDiagonalAndVertical() throws {
        let start = CGPoint(x: 20, y: 20)
        let cases: [(CGPoint, CGPoint)] = [
            (CGPoint(x: 32, y: 23), CGPoint(x: 32, y: 20)),
            (CGPoint(x: 30, y: 27), CGPoint(x: 28.5, y: 28.5)),
            (CGPoint(x: 17, y: 8), CGPoint(x: 20, y: 8)),
            (CGPoint(x: 10, y: 27), CGPoint(x: 11.5, y: 28.5)),
        ]
        for (end, expected) in cases {
            let snapped = try XCTUnwrap(ShapeTool.Kind.line.path(from: start, event: event(end, shift: true)))
            XCTAssertEqual(snapped.currentPoint.x, expected.x, accuracy: 0.001)
            XCTAssertEqual(snapped.currentPoint.y, expected.y, accuracy: 0.001)
            let free = try XCTUnwrap(ShapeTool.Kind.line.path(from: start, event: event(end)))
            XCTAssertEqual(free.currentPoint, end)
        }
    }

    @MainActor
    func testShiftRectangleIsSquareAndShiftEllipseIsCircular() throws {
        let start = CGPoint(x: 32, y: 48)
        let end = CGPoint(x: 17, y: 42)
        let square = CGRect(x: 17, y: 33, width: 15, height: 15)
        for kind: ShapeTool.Kind in [.rectangle, .ellipse] {
            let constrained = try XCTUnwrap(kind.path(from: start, event: event(end, shift: true)))
            XCTAssertEqual(constrained.boundingBoxOfPath, square)
            let free = try XCTUnwrap(kind.path(from: start, event: event(end)))
            XCTAssertEqual(free.boundingBoxOfPath, CGRect(x: 17, y: 42, width: 15, height: 6))
        }
        let corner = CGPoint(x: 18, y: 34)
        let ellipse = try XCTUnwrap(ShapeTool.Kind.ellipse.path(from: start, event: event(end, shift: true)))
        XCTAssertFalse(ellipse.contains(corner), "A circular path omits its bounding box corners")
        let rectangle = try XCTUnwrap(ShapeTool.Kind.rectangle.path(from: start, event: event(end, shift: true)))
        XCTAssertTrue(rectangle.contains(corner), "A square path keeps its corners")
    }

    @MainActor
    func testShiftHeldAtMouseUpConstrainsTheCommittedShape() throws {
        let start = CGPoint(x: 12, y: 12)
        // Line: the release point is 22 degrees off horizontal, so Shift commits a horizontal line.
        // Rectangle and ellipse: a 28x12 drag becomes a 28x28 square or circle under Shift.
        let fixtures: [(Character, CGPoint, constrainedInk: CGPoint, freeInk: CGPoint)] = [
            ("l", CGPoint(x: 56, y: 30), CGPoint(x: 40, y: 12), CGPoint(x: 40, y: 23)),
            ("r", CGPoint(x: 40, y: 24), CGPoint(x: 26, y: 40), CGPoint(x: 26, y: 24)),
            ("o", CGPoint(x: 40, y: 24), CGPoint(x: 26, y: 40), CGPoint(x: 26, y: 24)),
        ]
        for (key, release, constrainedInk, freeInk) in fixtures {
            let canvas = Canvas()
            let state = ToolState()
            let view = CanvasView(canvas: canvas, toolState: state)
            XCTAssertTrue(state.select(key: key))
            state.size = 4
            try send(.leftMouseDown, start, to: view)
            try send(.leftMouseUp, release, to: view, shift: true)

            XCTAssertEqual(try rgb(view, at: constrainedInk), [0, 0, 0], "Shift at mouse-up constrains the committed \(key)")
            XCTAssertEqual(try rgb(view, at: freeInk), [255, 255, 255], "The unconstrained \(key) must not be committed")
        }
    }

    @MainActor
    func testCommittedOpaqueDiagonalHasIntermediateAlphaOnTransparentCanvas() throws {
        let canvas = Canvas()
        try canvas.resize(to: CGSize(width: 64, height: 64), anchor: .topLeft, fill: CGColor(gray: 0, alpha: 0))
        canvas.edit(dirtyRect: canvas.bounds) { $0.clear(canvas.bounds) }
        let state = ToolState()
        XCTAssertTrue(state.select(key: "l"))
        let view = CanvasView(canvas: canvas, toolState: state)
        try send(.leftMouseDown, CGPoint(x: 8, y: 8), to: view)
        try send(.leftMouseUp, CGPoint(x: 41, y: 33), to: view)

        let image = canvas.image
        let pixels = try bytes(image)
        let hasIntermediateAlpha = (0..<image.height).contains { y in
            (0..<image.width).contains { x in
                (1...254).contains(pixels[y * image.bytesPerRow + x * 4 + 3])
            }
        }
        XCTAssertTrue(hasIntermediateAlpha)
    }

    @MainActor
    func testDragRendersPreviewWithoutEditingAndMouseUpUsesReleasePoint() throws {
        let start = CGPoint(x: 12, y: 12)
        let drag = CGPoint(x: 56, y: 30)
        let release = CGPoint(x: 56, y: 56)
        let fixtures: [(Character, CGPoint, CGPoint, CGPoint)] = [
            ("l", CGPoint(x: 34, y: 12), CGPoint(x: 34, y: 34), CGPoint(x: 34, y: 21)),
            ("r", CGPoint(x: 32, y: 55), CGPoint(x: 32, y: 42), CGPoint(x: 32, y: 29)),
            ("o", CGPoint(x: 34, y: 55), CGPoint(x: 34, y: 42), CGPoint(x: 34, y: 29)),
        ]
        for (key, preview, committed, freePreview) in fixtures {
            let canvas = Canvas()
            let state = ToolState()
            let view = CanvasView(canvas: canvas, toolState: state)
            XCTAssertTrue(state.select(key: key))
            state.size = 4
            let blank = try bytes(canvas.image)
            try send(.leftMouseDown, start, to: view)
            try send(.leftMouseDragged, drag, to: view, shift: true)

            XCTAssertEqual(try bytes(canvas.image), blank, "\(key) must not edit during the drag")
            XCTAssertEqual(try rgb(view, at: preview), [0, 0, 0], "Shift-constrained \(key) preview")
            try send(.leftMouseDragged, drag, to: view)
            XCTAssertEqual(try rgb(view, at: freePreview), [0, 0, 0], "The preview tracks released Shift")
            try send(.leftMouseUp, key == "l" ? release : CGPoint(x: 56, y: 43), to: view)
            XCTAssertEqual(try rgb(view, at: committed), [0, 0, 0], "The release point owns the commit")
            XCTAssertEqual(try rgb(view, at: preview), [255, 255, 255], "The constrained preview must be gone")
            XCTAssertEqual(try rgb(view, at: freePreview), [255, 255, 255], "The last preview must be gone")
        }
    }

    @MainActor
    func testSpaceHandoffErasesRectanglePreviewWithoutCommitting() throws {
        let canvas = Canvas()
        let state = ToolState()
        let view = CanvasView(canvas: canvas, toolState: state)
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        XCTAssertTrue(state.select(key: "r"))
        state.size = 4
        let blank = try bytes(canvas.image)
        let drag = CGPoint(x: 56, y: 30)
        let end = CGPoint(x: 66, y: 40)
        let preview = CGPoint(x: 32, y: 12)

        try send(.leftMouseDown, CGPoint(x: 12, y: 12), to: view)
        try send(.leftMouseDragged, drag, to: view)
        XCTAssertEqual(try rgb(view, at: preview), [0, 0, 0])

        view.needsDisplay = false
        view.keyDown(with: try spaceEvent(.keyDown))
        XCTAssertTrue(view.needsDisplay, "Cancellation must schedule a redraw before the pointer moves")
        try send(.leftMouseDragged, end, to: view)
        try send(.leftMouseUp, end, to: view)
        view.keyUp(with: try spaceEvent(.keyUp))

        XCTAssertEqual(view.canvasPoint(for: end), drag)
        XCTAssertEqual(try rgb(view, at: CGPoint(x: 42, y: 22)), [255, 255, 255],
                       "The preview must not follow the bitmap after cancellation")
        XCTAssertEqual(try bytes(canvas.image), blank)
    }

    @MainActor
    func testFillToggleInToolbarRendersMonochromeAndSwitchesShapeInteriors() throws {
        let canvas = Canvas()
        let state = ToolState()
        let view = CanvasView(canvas: canvas, toolState: state)
        let toolbar = ToolBar(context: view.toolContext)
        toolbar.frame.size = CGSize(width: 36, height: 150)
        state.size = 4
        let start = CGPoint(x: 12, y: 12)
        let end = CGPoint(x: 52, y: 44)
        let center = CGPoint(x: 32, y: 28)
        for key: Character in ["r", "o"] {
            XCTAssertTrue(state.select(key: key))
            toolbar.layoutSubtreeIfNeeded()
            let control = try XCTUnwrap(toolbar.subviews.compactMap { $0 as? ShapeFillButton }.first)
            let glyphCenter = CGPoint(x: control.bounds.midX, y: control.bounds.midY)
            XCTAssertEqual(try rgb(control, at: glyphCenter), [255, 255, 255])
            try send(.leftMouseDown, start, to: view)
            try send(.leftMouseUp, end, to: view)
            XCTAssertEqual(try rgb(view, at: CGPoint(x: 32, y: 12)), [0, 0, 0])
            XCTAssertEqual(try rgb(view, at: center), [255, 255, 255])

            control.performClick(nil)
            XCTAssertEqual(try rgb(control, at: glyphCenter), [0, 0, 0])
            try send(.leftMouseDown, start, to: view)
            try send(.leftMouseUp, end, to: view)
            XCTAssertEqual(try rgb(view, at: center), [0, 0, 0])
            control.performClick(nil)
            XCTAssertEqual(try rgb(control, at: glyphCenter), [255, 255, 255])
            canvas.edit(dirtyRect: canvas.bounds) {
                $0.setFillColor(gray: 1, alpha: 1)
                $0.fill(canvas.bounds)
            }
        }
    }

    @MainActor
    func testUndoReversesOneDragForEveryShape() throws {
        let document = DrawingDocument()
        let manager = try XCTUnwrap(document.undoManager)
        let view = CanvasView(canvas: document.canvas, toolState: document.toolState)
        let original = try bytes(document.canvas.image)
        for key: Character in ["l", "r", "o"] {
            XCTAssertTrue(document.toolState.select(key: key))
            try send(.leftMouseDown, CGPoint(x: 12, y: 12), to: view)
            try send(.leftMouseDragged, CGPoint(x: 42, y: 31), to: view)
            try send(.leftMouseUp, CGPoint(x: 50, y: 46), to: view)
            XCTAssertNotEqual(try bytes(document.canvas.image), original)

            manager.undo()

            XCTAssertEqual(try bytes(document.canvas.image), original)
            XCTAssertFalse(manager.canUndo)
        }
    }

    private func event(_ point: CGPoint, shift: Bool = false) -> ToolEvent {
        ToolEvent(point: point, modifierFlags: shift ? [.shift] : [], clickCount: 1)
    }

    private func spaceEvent(_ type: NSEvent.EventType) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49
        ))
    }

    @MainActor
    private func send(_ type: NSEvent.EventType, _ point: CGPoint, to view: CanvasView, shift: Bool = false) throws {
        let input = try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: view.convert(point, to: nil), modifierFlags: shift ? [.shift] : [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        switch type {
        case .leftMouseDown: view.mouseDown(with: input)
        case .leftMouseDragged: view.mouseDragged(with: input)
        case .leftMouseUp: view.mouseUp(with: input)
        default: XCTFail("Unexpected event: \(type)")
        }
    }

    @MainActor
    private func rgb(_ view: NSView, at point: CGPoint) throws -> [Int] {
        let rect = NSRect(origin: point, size: CGSize(width: 1, height: 1))
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: rect))
        view.cacheDisplay(in: rect, to: bitmap)
        let pixel = try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB))
        return [pixel.redComponent, pixel.greenComponent, pixel.blueComponent].map { Int(($0 * 255).rounded()) }
    }

    private func bytes(_ image: CGImage) throws -> Data {
        try XCTUnwrap(image.dataProvider?.data) as Data
    }
}
