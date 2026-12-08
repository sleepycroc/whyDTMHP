import AppKit
import XCTest
@testable import whyDTMHP

final class ToolRoutingTests: XCTestCase {
    @MainActor
    func testRegisteredKeySelectsToolThroughCanvasResponder() throws {
        let first = StrokeProbe(key: "p")
        let next = StrokeProbe(key: "b")
        let state = ToolState(registry: ToolRegistry(tools: [first, next]))
        let view = CanvasView(canvas: Canvas(), toolState: state)

        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, characters: "b", charactersIgnoringModifiers: "b",
            isARepeat: false, keyCode: 11
        ))
        view.keyDown(with: event)

        XCTAssertTrue(state.currentTool === next)
    }

    @MainActor
    func testDragPlacesEveryEditInsideExactlyOneGroup() throws {
        let canvas = Canvas()
        let tool = StrokeProbe(key: "p")
        let state = ToolState(registry: ToolRegistry(tools: [tool]))
        let view = CanvasView(canvas: canvas, toolState: state)
        var trace: [String] = []
        canvas.onBeginGroup = { _ in trace.append("begin") }
        canvas.onEdit = { rect, _, _ in trace.append("edit \(Int(rect.minX))") }
        canvas.onEndGroup = { trace.append("end") }

        func event(_ type: NSEvent.EventType, at x: CGFloat) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: NSPoint(x: x, y: 30), modifierFlags: [.shift], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        view.mouseDown(with: try event(.leftMouseDown, at: 5))
        view.mouseDragged(with: try event(.leftMouseDragged, at: 8))
        view.mouseDragged(with: try event(.leftMouseDragged, at: 13))
        view.mouseUp(with: try event(.leftMouseUp, at: 21))

        XCTAssertEqual(trace, ["begin", "edit 5", "edit 8", "edit 13", "edit 21", "end"])
    }
}

@MainActor
final class StrokeProbe: Tool {
    let key: Character
    let symbolName = "pencil"

    init(key: Character) { self.key = key }

    func mouseDown(_ event: ToolEvent, _ context: ToolContext) { edit(event, context) }
    func mouseDragged(_ event: ToolEvent, _ context: ToolContext) { edit(event, context) }
    func mouseUp(_ event: ToolEvent, _ context: ToolContext) { edit(event, context) }

    private func edit(_ event: ToolEvent, _ context: ToolContext) {
        let dot = CGRect(origin: event.point, size: CGSize(width: 1, height: 1))
        context.canvas.edit(dirtyRect: dot) { $0.clear(dot) }
    }
}
