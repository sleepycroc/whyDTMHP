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

        view.keyDown(with: try keyEvent("b"))

        XCTAssertTrue(state.currentTool === next)
    }

    @MainActor
    func testNonLatinInputSelectsToolByPhysicalKey() throws {
        let first = StrokeProbe(key: "p")
        let brush = StrokeProbe(key: "b")
        let state = ToolState(registry: ToolRegistry(tools: [first, brush]))
        let view = CanvasView(canvas: Canvas(), toolState: state)

        // Korean 2-Set types "ㅠ" on the B key (kVK_ANSI_B).
        view.keyDown(with: try keyEvent("ㅠ", keyCode: 11))

        XCTAssertTrue(state.currentTool === brush)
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

        view.mouseDown(with: try mouseEvent(.leftMouseDown, at: 5))
        view.mouseDragged(with: try mouseEvent(.leftMouseDragged, at: 8))
        view.mouseDragged(with: try mouseEvent(.leftMouseDragged, at: 13))
        view.mouseUp(with: try mouseEvent(.leftMouseUp, at: 21))

        XCTAssertEqual(trace, ["begin", "edit 5", "edit 8", "edit 13", "edit 21", "end"])
    }

    @MainActor
    func testToolSwitchWaitsForMouseUpAndOneGroupClose() throws {
        let canvas = Canvas()
        let pencil = StrokeProbe(key: "p")
        let brush = StrokeProbe(key: "b")
        let state = ToolState(registry: ToolRegistry(tools: [brush, pencil]))
        let view = CanvasView(canvas: canvas, toolState: state)
        var trace: [String] = []
        for tool in [pencil, brush] {
            let key = tool.key
            tool.onInput = { phase, context in
                trace.append("\(phase) \(key) selected \(context.state.currentTool?.key ?? "?")")
            }
        }
        canvas.onBeginGroup = { _ in trace.append("begin") }
        canvas.onEndGroup = { trace.append("end selected \(state.currentTool?.key ?? "?")") }

        view.keyDown(with: try keyEvent("p"))
        view.mouseDown(with: try mouseEvent(.leftMouseDown, at: 5))
        view.keyDown(with: try keyEvent("b"))
        XCTAssertTrue(state.currentTool === pencil)
        view.mouseDragged(with: try mouseEvent(.leftMouseDragged, at: 8))
        view.mouseUp(with: try mouseEvent(.leftMouseUp, at: 12))

        XCTAssertTrue(state.currentTool === brush)
        XCTAssertEqual(trace, ["begin", "down p selected p", "drag p selected p", "up p selected p", "end selected p"])
    }

    private func keyEvent(_ key: String, keyCode: UInt16? = nil) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, characters: key, charactersIgnoringModifiers: key,
            isARepeat: false, keyCode: keyCode ?? (key == "p" ? 35 : 11)
        ))
    }

    private func mouseEvent(_ type: NSEvent.EventType, at x: CGFloat) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: NSPoint(x: x, y: 30), modifierFlags: [.shift], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }
}

@MainActor
final class StrokeProbe: Tool {
    let key: Character
    let symbolName = "pencil"
    var onInput: ((String, ToolContext) -> Void)?
    var options: NSView?
    var capturesKeyboard = false
    private(set) var enteredText = ""

    init(key: Character) { self.key = key }

    func mouseDown(_ event: ToolEvent, _ context: ToolContext) {
        onInput?("down", context)
        edit(event, context)
    }

    func mouseDragged(_ event: ToolEvent, _ context: ToolContext) {
        onInput?("drag", context)
        edit(event, context)
    }

    func mouseUp(_ event: ToolEvent, _ context: ToolContext) {
        onInput?("up", context)
        edit(event, context)
    }

    func cancelGesture(_ context: ToolContext) {
        onInput?("cancel", context)
    }

    func keyDown(_ event: NSEvent, _ context: ToolContext) -> Bool {
        guard capturesKeyboard, let characters = event.characters else { return false }
        enteredText += characters
        return true
    }

    func optionsView(_ context: ToolContext) -> NSView? { options }

    private func edit(_ event: ToolEvent, _ context: ToolContext) {
        let dot = CGRect(origin: event.point, size: CGSize(width: 1, height: 1))
        context.canvas.edit(dirtyRect: dot) { $0.clear(dot) }
    }
}
