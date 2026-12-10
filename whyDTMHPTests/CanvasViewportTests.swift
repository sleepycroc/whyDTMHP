import AppKit
import XCTest
@testable import whyDTMHP

final class CanvasViewportTests: XCTestCase {
    @MainActor
    func testCanvasPointInvertsZoomStepsAndScrollOffsets() throws {
        let view = CanvasView(canvas: Canvas(), toolState: ToolState())
        let sample = NSPoint(x: 440, y: 380)
        XCTAssertEqual(view.canvasPoint(for: sample), CGPoint(x: 440, y: 380))

        try shortcut("+", modifiers: [.command, .shift], on: view)
        XCTAssertEqual(view.canvasPoint(for: sample), CGPoint(x: 420, y: 340))
        let wheel = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel,
                                          wheelCount: 2, wheel1: 20, wheel2: -10, wheel3: 0))
        view.scrollWheel(with: try XCTUnwrap(NSEvent(cgEvent: wheel)))
        XCTAssertEqual(view.canvasPoint(for: sample), CGPoint(x: 425, y: 350))

        try shortcut("-", on: view)
        try shortcut("-", on: view)
        XCTAssertEqual(view.canvasPoint(for: sample), CGPoint(x: 485, y: 470))
    }

    @MainActor
    func testCommandZeroCentersWholeCanvasAtLargestFittingScale() throws {
        let view = CanvasView(canvas: Canvas(), toolState: ToolState())
        view.setFrameSize(NSSize(width: 500, height: 300))
        try shortcut("=", on: view)

        try shortcut("0", on: view)

        XCTAssertEqual(view.canvasPoint(for: NSPoint(x: 50, y: 0)), .zero)
        XCTAssertEqual(view.canvasPoint(for: NSPoint(x: 450, y: 300)), CGPoint(x: 800, y: 600))
    }

    func testPinchKeepsItsAnchorAtFractionalZoomAndBothLimits() {
        var viewport = CanvasViewport()
        let anchor = CGPoint(x: 24, y: 36)
        let sample = CGPoint(x: 30, y: 42)

        for (amount, expectedOffset) in [(CGFloat(0.5), 4.0), (100, 0.1875), (-0.999, 48)] {
            viewport.magnify(by: amount, around: anchor)
            XCTAssertEqual(viewport.canvasPoint(for: anchor).x, anchor.x, accuracy: 0.00001)
            XCTAssertEqual(viewport.canvasPoint(for: anchor).y, anchor.y, accuracy: 0.00001)
            XCTAssertEqual(viewport.canvasPoint(for: sample).x, anchor.x + expectedOffset, accuracy: 0.00001)
        }
    }

    @MainActor
    func testMagnifyEventZoomsCanvasAroundItsWindowLocation() {
        let view = CanvasView(canvas: Canvas(), toolState: ToolState())
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        let anchor = NSPoint(x: 120, y: 90)
        let sample = NSPoint(x: 180, y: 150)
        let event = MagnifyEvent(location: view.convert(anchor, to: nil), amount: 0.5)

        view.magnify(with: event)

        XCTAssertEqual(view.canvasPoint(for: anchor).x, 120, accuracy: 0.00001)
        XCTAssertEqual(view.canvasPoint(for: anchor).y, 90, accuracy: 0.00001)
        XCTAssertEqual(view.canvasPoint(for: sample).x, 160, accuracy: 0.00001)
        XCTAssertEqual(view.canvasPoint(for: sample).y, 130, accuracy: 0.00001)
    }

    @MainActor
    func testSpaceDragPansWithoutEditingEvenIfSpaceIsReleasedBeforeMouseUp() throws {
        let canvas = Canvas()
        let state = ToolState(registry: ToolRegistry(tools: [StrokeProbe(key: "p")]))
        let view = CanvasView(canvas: canvas, toolState: state)
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        let before = try XCTUnwrap(canvas.image.dataProvider?.data) as Data
        let start = NSPoint(x: 30, y: 30)
        let end = NSPoint(x: 45, y: 55)
        canvas.onBeginGroup = { _ in XCTFail("Panning must not open a tool edit group") }

        view.keyDown(with: try key(" ", ofType: .keyDown))
        view.mouseDown(with: try mouse(.leftMouseDown, at: view.convert(start, to: nil)))
        view.mouseDragged(with: try mouse(.leftMouseDragged, at: view.convert(end, to: nil)))
        view.keyUp(with: try key(" ", ofType: .keyUp))
        view.mouseUp(with: try mouse(.leftMouseUp, at: view.convert(end, to: nil)))

        XCTAssertEqual(view.canvasPoint(for: end), start)
        XCTAssertEqual(try XCTUnwrap(canvas.image.dataProvider?.data) as Data, before)
    }

    @MainActor
    func testSpaceDuringStrokeEndsToolGroupBeforePanningWithoutFurtherEdits() throws {
        let canvas = Canvas()
        let tool = StrokeProbe(key: "p")
        let view = CanvasView(canvas: canvas, toolState: ToolState(registry: ToolRegistry(tools: [tool])))
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        let start = NSPoint(x: 30, y: 30)
        let end = NSPoint(x: 45, y: 55)
        var trace: [String] = []
        canvas.onBeginGroup = { _ in trace.append("begin") }
        canvas.onEndGroup = { trace.append("end") }
        canvas.onEdit = { _, _, _ in trace.append("edit") }
        tool.onInput = { phase, _ in trace.append(phase) }

        view.mouseDown(with: try mouse(.leftMouseDown, at: view.convert(start, to: nil)))
        let afterMouseDown = try XCTUnwrap(canvas.image.dataProvider?.data) as Data
        view.keyDown(with: try key(" ", ofType: .keyDown))
        XCTAssertEqual(trace, ["begin", "down", "edit", "cancel", "end"])
        view.mouseDragged(with: try mouse(.leftMouseDragged, at: view.convert(end, to: nil)))
        view.mouseUp(with: try mouse(.leftMouseUp, at: view.convert(end, to: nil)))

        XCTAssertEqual(trace, ["begin", "down", "edit", "cancel", "end"])
        XCTAssertEqual(view.canvasPoint(for: end), start)
        XCTAssertEqual(try XCTUnwrap(canvas.image.dataProvider?.data) as Data, afterMouseDown)
    }

    @MainActor
    func testSpaceDuringWorkspaceDragPansWithoutOpeningAToolGroup() throws {
        let canvas = Canvas()
        let view = CanvasView(canvas: canvas, toolState: ToolState())
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 600),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        let start = NSPoint(x: 950, y: 50)
        let end = NSPoint(x: 970, y: 65)
        let grabbed = view.canvasPoint(for: start)
        canvas.onBeginGroup = { _ in XCTFail("A drag starting outside the bitmap must not start a tool group") }

        view.mouseDown(with: try mouse(.leftMouseDown, at: view.convert(start, to: nil)))
        view.keyDown(with: try key(" ", ofType: .keyDown))
        view.mouseDragged(with: try mouse(.leftMouseDragged, at: view.convert(end, to: nil)))
        view.mouseUp(with: try mouse(.leftMouseUp, at: view.convert(end, to: nil)))
        view.keyUp(with: try key(" ", ofType: .keyUp))

        XCTAssertEqual(view.canvasPoint(for: end), grabbed)
    }

    @MainActor
    func testActiveKeyboardCaptureReceivesSpaceWithoutStartingPan() throws {
        let tool = StrokeProbe(key: "t")
        tool.capturesKeyboard = true
        let view = CanvasView(canvas: Canvas(), toolState: ToolState(registry: ToolRegistry(tools: [tool])))
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        let start = NSPoint(x: 30, y: 30)
        let end = NSPoint(x: 45, y: 55)

        for character in "two words" {
            view.keyDown(with: try key(String(character), ofType: .keyDown))
        }
        view.mouseDown(with: try mouse(.leftMouseDown, at: view.convert(start, to: nil)))
        view.mouseDragged(with: try mouse(.leftMouseDragged, at: view.convert(end, to: nil)))
        view.mouseUp(with: try mouse(.leftMouseUp, at: view.convert(end, to: nil)))

        XCTAssertEqual(tool.enteredText, "two words")
        XCTAssertEqual(view.canvasPoint(for: end), end)
    }

    @MainActor
    func testZoomedBitmapRendersHardPixelEdgesInDirtyRegion() throws {
        let canvas = Canvas()
        try canvas.resize(to: CGSize(width: 12, height: 8), anchor: .topLeft, fill: Canvas.white)
        let dot = CGRect(x: 4, y: 3, width: 1, height: 1)
        canvas.edit(dirtyRect: dot) { context in
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(dot)
        }
        let view = CanvasView(canvas: canvas, toolState: ToolState())
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 12, height: 8),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        try shortcut("=", on: view)

        let dirty = NSRect(x: 1, y: 1, width: 4, height: 4)
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: dirty))
        view.cacheDisplay(in: dirty, to: bitmap)

        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                let ink = (1..<3).contains(x * 4 / bitmap.pixelsWide)
                    && (1..<3).contains(y * 4 / bitmap.pixelsHigh)
                XCTAssertEqual(pixel.redComponent, ink ? 0 : 1, accuracy: 0.001, "at (\(x), \(y))")
            }
        }
    }

    @MainActor
    private func shortcut(_ character: String, modifiers: NSEvent.ModifierFlags = .command,
                          on view: CanvasView) throws {
        XCTAssertTrue(view.performKeyEquivalent(with: try key(character, ofType: .keyDown, modifiers: modifiers)))
    }

    private func key(_ character: String, ofType type: NSEvent.EventType,
                     modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
            context: nil, characters: character, charactersIgnoringModifiers: character,
            isARepeat: false, keyCode: character == " " ? 49 : 0
        ))
    }

    private func mouse(_ type: NSEvent.EventType, at point: NSPoint) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }
}

private final class MagnifyEvent: NSEvent, @unchecked Sendable {
    private let location: NSPoint
    private let amount: CGFloat

    init(location: NSPoint, amount: CGFloat) {
        self.location = location
        self.amount = amount
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    override var type: NSEvent.EventType { .magnify }
    override var locationInWindow: NSPoint { location }
    override var magnification: CGFloat { amount }
}
