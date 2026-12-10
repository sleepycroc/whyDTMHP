import AppKit
import XCTest
@testable import whyDTMHP

final class FreehandToolTests: XCTestCase {
    @MainActor
    func testPencilInterpolatesOnePixelTallRunRegardlessOfSize() throws {
        let context = try transparentContext(size: 12)
        let pencil = FreehandTool(.pencil)

        pencil.mouseDown(event(4.7, 8.3), context)
        pencil.mouseDragged(event(15.2, 8.8), context)
        pencil.mouseUp(event(23.9, 8.6), context)

        let bitmap = NSBitmapImageRep(cgImage: context.canvas.image)
        for y in 0..<32 {
            for x in 0..<32 {
                let expected: CGFloat = y == 8 && (4...23).contains(x) ? 1 : 0
                XCTAssertEqual(bitmap.colorAt(x: x, y: y)?.alphaComponent, expected, "(\(x), \(y))")
            }
        }
    }

    @MainActor
    func testSizeTenBrushDabIsRoundWithPartiallyTransparentEdges() throws {
        let context = try transparentContext(size: 10)
        let brush = FreehandTool(.brush)
        let dab = event(16, 16)

        brush.mouseDown(dab, context)
        brush.mouseUp(dab, context)

        let bitmap = NSBitmapImageRep(cgImage: context.canvas.image)
        let centerRow = try (0..<32).map { try alpha(bitmap, x: $0, y: 16) }
        XCTAssertEqual(centerRow.indices.filter { centerRow[$0] > 0 }, Array(11..<21))
        XCTAssertEqual(centerRow[16], 1)
        XCTAssertEqual(try alpha(bitmap, x: 11, y: 11), 0, "The bounding-box corner is outside the circle")
        let edge = try alpha(bitmap, x: 12, y: 12)
        XCTAssertTrue(0 < edge && edge < 1, "The circle edge has partial coverage: \(edge)")
    }

    @MainActor
    func testSparseDiagonalBrushSamplesPaintTheMiddleWithAntialiasing() throws {
        let context = try transparentContext(size: 4)
        let brush = FreehandTool(.brush)

        brush.mouseDown(event(5, 5), context)
        brush.mouseDragged(event(26, 26), context)
        brush.mouseUp(event(26, 26), context)

        let bitmap = NSBitmapImageRep(cgImage: context.canvas.image)
        XCTAssertEqual(try alpha(bitmap, x: 16, y: 16), 1)
        let edge = try alpha(bitmap, x: 16, y: 18)
        XCTAssertTrue(0 < edge && edge < 1, "The diagonal edge has partial coverage: \(edge)")
        XCTAssertEqual(try alpha(bitmap, x: 16, y: 20), 0)
    }

    @MainActor
    func testEraserReplacesDrawnPixelsWithSecondaryColorAtCurrentSize() throws {
        let context = try transparentContext(size: 6)
        context.state.primaryColor = .red
        context.state.secondaryColor = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 0.5)
        let rect = context.canvas.bounds
        context.canvas.edit(dirtyRect: rect) {
            $0.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            $0.fill(rect)
        }
        let eraser = FreehandTool(.eraser)

        eraser.mouseDown(event(5, 16), context)
        eraser.mouseUp(event(26, 16), context)

        let image = context.canvas.image
        let pixels = try XCTUnwrap(image.dataProvider?.data) as Data
        for y in [14, 16, 18] {
            let offset = y * image.bytesPerRow + 15 * 4
            XCTAssertEqual(Array(pixels[offset..<(offset + 4)]), [0, 0, 128, 128])
        }
        let outside = 12 * image.bytesPerRow + 15 * 4
        XCTAssertEqual(Array(pixels[outside..<(outside + 4)]), [255, 0, 0, 255])
    }

    @MainActor
    func testOneUndoClearsEntireRenderedStroke() throws {
        let document = DrawingDocument()
        let rect = NSRect(x: 0, y: 0, width: 32, height: 20)
        try document.prepareNewCanvas(size: rect.size)
        let view = CanvasView(canvas: document.canvas, toolState: document.toolState)
        let manager = try XCTUnwrap(document.undoManager)
        XCTAssertTrue(document.toolState.select(key: "p"))
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view

        view.mouseDown(with: try mouse(.leftMouseDown, x: 5, in: view))
        view.mouseDragged(with: try mouse(.leftMouseDragged, x: 15, in: view))
        view.mouseUp(with: try mouse(.leftMouseUp, x: 25, in: view))
        let after = try render(view, rect: rect)
        let scale = after.pixelsWide / Int(rect.width)
        for x in [5, 10, 20, 25] {
            XCTAssertLessThan(try gray(after, x: x * scale, y: 8 * scale), 0.01)
        }
        manager.undo()

        let restored = try render(view, rect: rect)
        for x in [5, 10, 20, 25] {
            XCTAssertGreaterThan(try gray(restored, x: x * scale, y: 8 * scale), 0.99)
        }
        XCTAssertFalse(manager.canUndo)
    }

    @MainActor
    func testRegisteredShortcutsRenderDistinctMonochromeIconsWithSelectedInversion() throws {
        let state = ToolState()
        let view = CanvasView(canvas: Canvas(), toolState: state)
        let toolbar = ToolBar(context: view.toolContext)
        toolbar.frame.size = NSSize(width: 36, height: 106)
        toolbar.layoutSubtreeIfNeeded()
        var selectedMasks: Set<[Bool]> = []

        for (key, expectedName) in [("b", "Brush"), ("e", "Eraser"), ("p", "Pencil")] {
            let keyboard = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, characters: key, charactersIgnoringModifiers: key,
                isARepeat: false, keyCode: 0
            ))
            view.keyDown(with: keyboard)
            let buttons = toolbar.subviews.compactMap { $0 as? ToolButton }
            let selected = try XCTUnwrap(buttons.first(where: { $0.tool.name == expectedName }))
            for button in buttons where "pbe".contains(button.tool.key) {
                let bitmap = try render(button, rect: button.bounds)
                let inverted = button === selected
                XCTAssertEqual(try gray(bitmap, x: 1, y: 1), inverted ? 0 : 1, accuracy: 0.01)
                if inverted {
                    var mask: [Bool] = []
                    for y in 0..<bitmap.pixelsHigh {
                        for x in 0..<bitmap.pixelsWide {
                            mask.append(try gray(bitmap, x: x, y: y) > 0.5)
                        }
                    }
                    XCTAssertTrue(mask.contains(true), "No visible symbol for \(key)")
                    XCTAssertTrue(selectedMasks.insert(mask).inserted, "Repeated symbol for \(key)")
                }
            }
        }
    }

    @MainActor
    private func transparentContext(size: Int) throws -> ToolContext {
        let canvas = Canvas()
        try canvas.resize(to: CGSize(width: 32, height: 32), anchor: .topLeft, fill: CGColor(gray: 0, alpha: 0))
        canvas.edit(dirtyRect: canvas.bounds) { $0.clear(canvas.bounds) }
        let state = ToolState()
        state.size = size
        return ToolContext(canvas: canvas, state: state, invalidateOverlay: {}, invalidateOverlayRect: { _ in })
    }

    private func event(_ x: CGFloat, _ y: CGFloat) -> ToolEvent {
        ToolEvent(point: CGPoint(x: x, y: y), modifierFlags: [], clickCount: 1)
    }

    @MainActor
    private func mouse(_ type: NSEvent.EventType, x: CGFloat, in view: CanvasView) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: view.convert(NSPoint(x: x + 0.5, y: 8.5), to: nil),
            modifierFlags: [], timestamp: 0, windowNumber: view.window?.windowNumber ?? 0,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }

    @MainActor
    private func render(_ view: NSView, rect: NSRect) throws -> NSBitmapImageRep {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: rect))
        view.cacheDisplay(in: rect, to: bitmap)
        return bitmap
    }

    private func alpha(_ bitmap: NSBitmapImageRep, x: Int, y: Int) throws -> CGFloat {
        try XCTUnwrap(bitmap.colorAt(x: x, y: y)).alphaComponent
    }

    private func gray(_ bitmap: NSBitmapImageRep, x: Int, y: Int) throws -> CGFloat {
        let color = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        XCTAssertEqual(color.redComponent, color.greenComponent, accuracy: 0.01)
        XCTAssertEqual(color.greenComponent, color.blueComponent, accuracy: 0.01)
        return color.redComponent
    }
}
