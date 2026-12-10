import AppKit
import XCTest
@testable import whyDTMHP

final class FillAndPickTests: XCTestCase {
    private let red = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)

    @MainActor
    func testFillRespectsClosedOutlineAndExactRGBA() throws {
        let canvas = try whiteCanvas(side: 7)
        let outline = [
            CGRect(x: 1, y: 1, width: 5, height: 1),
            CGRect(x: 1, y: 5, width: 5, height: 1),
            CGRect(x: 1, y: 2, width: 1, height: 3),
            CGRect(x: 5, y: 2, width: 1, height: 3),
        ]
        canvas.edit(dirtyRect: canvas.bounds) {
            $0.setFillColor(gray: 0, alpha: 1)
            for edge in outline { $0.fill(edge) }
            $0.setBlendMode(.copy)
            $0.setFillColor(red: 1, green: 1, blue: 1, alpha: 254 / 255)
            $0.fill(CGRect(x: 3, y: 3, width: 1, height: 1))
        }
        let state = ToolState()
        state.primaryColor = red
        let view = CanvasView(canvas: canvas, toolState: state)

        BucketTool().mouseDown(input(x: 3, y: 4), view.toolContext)

        let expected = try [
            ".......", ".#####.", ".#xxx#.", ".#x~x#.", ".#xxx#.", ".#####.", ".......",
        ].joined().map { symbol in
            let palette: [Character: UInt32] = [".": 0xffffffff, "#": 0x000000ff, "x": 0xff0000ff, "~": 0xfefefefe]
            return try XCTUnwrap(palette[symbol])
        }
        XCTAssertEqual(try pixels(canvas.image), expected)
    }

    @MainActor
    func testFillCoversEveryPixelOfAnEmptyCanvas() throws {
        let canvas = try whiteCanvas(side: 5)
        let state = ToolState()
        state.primaryColor = red.withAlphaComponent(0.5)
        let view = CanvasView(canvas: canvas, toolState: state)

        BucketTool().mouseDown(input(x: 0, y: 0), view.toolContext)

        XCTAssertEqual(try pixels(canvas.image), Array(repeating: 0x80000080, count: 25))
    }

    @MainActor
    func testMatchingReplacementDoesNotInvalidateOrRegisterUndo() throws {
        let document = DrawingDocument()
        let view = CanvasView(canvas: document.canvas, toolState: ToolState())
        view.toolContext.state.primaryColor = NSColor(srgbRed: 0.999, green: 1, blue: 1, alpha: 1)
        view.needsDisplay = false

        BucketTool().mouseDown(input(x: 1, y: 1), view.toolContext)

        XCTAssertFalse(view.needsDisplay)
        XCTAssertFalse(try XCTUnwrap(document.undoManager).canUndo)
    }

    @MainActor
    func testEyedropperPicksExactRedIntoPrimary() throws {
        let canvas = try whiteCanvas(side: 3)
        paintRed(on: canvas)
        let state = ToolState()
        let view = CanvasView(canvas: canvas, toolState: state)

        EyedropperTool().mouseDown(input(x: 1.75, y: 0.5), view.toolContext)

        XCTAssertEqual(state.primaryColor.usingColorSpace(.sRGB), red)
        XCTAssertEqual(state.secondaryColor, .white)
    }

    @MainActor
    func testOptionEyedropperPicksStraightAlphaIntoSecondary() throws {
        let canvas = try whiteCanvas(side: 3)
        paintRed(on: canvas, alpha: 0.5)
        let state = ToolState()
        let view = CanvasView(canvas: canvas, toolState: state)

        EyedropperTool().mouseDown(input(x: 1, y: 0, modifiers: .option), view.toolContext)

        XCTAssertEqual(state.primaryColor, .black)
        XCTAssertEqual(state.secondaryColor.usingColorSpace(.sRGB), red.withAlphaComponent(128 / 255))
    }

    @MainActor
    func testRoutedBucketClickRendersAndUndoesInOneStep() throws {
        let document = DrawingDocument()
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowControllers.first?.window)
        let view = try XCTUnwrap(window.contentView as? DocumentView)
        view.layoutSubtreeIfNeeded()
        let canvasView = view.canvasView
        canvasView.toolContext.state.primaryColor = red
        let manager = try XCTUnwrap(document.undoManager)
        let rect = NSRect(x: 6, y: 10, width: 1, height: 1)

        try select("g", in: canvasView)
        try click(rect.offsetBy(dx: 0, dy: -2), in: canvasView)

        try assertRenderedRed(canvasView, in: rect)
        XCTAssertEqual(manager.undoActionName, "Bucket Fill")
        manager.undo()
        XCTAssertEqual(try renderPixel(canvasView, in: rect), [255, 255, 255])
        XCTAssertFalse(manager.canUndo)
    }

    @MainActor
    func testRoutedEyedropperClickRendersPickedSwatch() throws {
        let canvas = try whiteCanvas(side: 3)
        paintRed(on: canvas)
        let view = DocumentView(canvas: canvas, toolState: ToolState())
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 280, height: 90),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        let status = try XCTUnwrap(view.subviews.compactMap { $0 as? StatusBar }.first)

        try select("i", in: view.canvasView)
        try click(NSRect(x: 1, y: 0, width: 1, height: 1), in: view.canvasView)

        try assertRenderedRed(status, in: NSRect(x: 17, y: 14, width: 1, height: 1))
    }

    @MainActor
    func testToolbarRendersBothToolGlyphs() throws {
        let view = CanvasView(canvas: Canvas(), toolState: ToolState())
        let toolbar = ToolBar(context: view.toolContext)
        toolbar.frame.size = NSSize(width: 36, height: 100)
        toolbar.layoutSubtreeIfNeeded()
        let buttons = toolbar.subviews.compactMap { $0 as? ToolButton }

        for key: Character in ["g", "i"] {
            let button = try XCTUnwrap(buttons.first(where: { $0.tool.key == key }))
            let bitmap = try XCTUnwrap(button.bitmapImageRepForCachingDisplay(in: button.bounds))
            button.cacheDisplay(in: button.bounds, to: bitmap)
            let luminance = try (0..<bitmap.pixelsHigh).flatMap { y in
                try (0..<bitmap.pixelsWide).map { x in
                    try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)).redComponent
                }
            }
            let contrast = try XCTUnwrap(luminance.max()) - XCTUnwrap(luminance.min())
            XCTAssertGreaterThan(contrast, 0.5, "Tool \(key) must show a glyph against its background")
        }
    }

    @MainActor
    private func assertRenderedRed(_ view: NSView, in rect: NSRect) throws {
        let rgb = try renderPixel(view, in: rect)
        // AppKit's offscreen capture can shift saturated RGB values with the display profile.
        XCTAssertGreaterThan(rgb[0] - max(rgb[1], rgb[2]), 150, "Expected red, rendered \(rgb)")
    }

    @MainActor
    private func whiteCanvas(side: Int) throws -> Canvas {
        let canvas = Canvas()
        try canvas.resize(to: CGSize(width: side, height: side), anchor: .topLeft, fill: CGColor(gray: 1, alpha: 1))
        return canvas
    }

    @MainActor
    private func paintRed(on canvas: Canvas, alpha: CGFloat = 1) {
        let dot = CGRect(x: 1, y: 0, width: 1, height: 1)
        canvas.edit(dirtyRect: dot) { context in
            context.setBlendMode(.copy)
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: alpha)
            context.fill(dot)
        }
    }

    private func pixels(_ image: CGImage) throws -> [UInt32] {
        let bytes = try XCTUnwrap(image.dataProvider?.data) as Data
        return (0..<image.height).flatMap { row in
            (0..<image.width).map { column in
                let offset = row * image.bytesPerRow + column * 4
                return bytes[offset..<(offset + 4)].reduce(0) { ($0 << 8) | UInt32($1) }
            }
        }
    }

    private func input(x: CGFloat, y: CGFloat, modifiers: NSEvent.ModifierFlags = []) -> ToolEvent {
        ToolEvent(point: CGPoint(x: x, y: y), modifierFlags: modifiers, clickCount: 1)
    }

    @MainActor
    private func select(_ key: String, in view: CanvasView) throws {
        view.keyDown(with: try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, characters: key, charactersIgnoringModifiers: key,
            isARepeat: false, keyCode: key == "g" ? 5 : 34
        )))
    }

    @MainActor
    private func click(_ rect: NSRect, in view: CanvasView) throws {
        let point = view.convert(view.viewPoint(forCanvasPoint: CGPoint(x: rect.midX, y: rect.midY)), to: nil)
        let number = try XCTUnwrap(view.window).windowNumber
        for phase: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: phase, location: point, modifierFlags: [], timestamp: 0,
                windowNumber: number, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            if phase == .leftMouseDown { view.mouseDown(with: event) }
            else { view.mouseUp(with: event) }
        }
    }

    @MainActor
    private func renderPixel(_ view: NSView, in rect: NSRect) throws -> [Int] {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: rect))
        view.cacheDisplay(in: rect, to: bitmap)
        let color = try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB))
        return [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 255).rounded()) }
    }
}
