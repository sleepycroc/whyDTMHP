import AppKit

struct ToolEvent {
    let point: CGPoint
    let modifierFlags: NSEvent.ModifierFlags
    let clickCount: Int
}

@MainActor
struct ToolContext {
    let canvas: Canvas
    let state: ToolState
    let invalidateOverlay: () -> Void
    let invalidateOverlayRect: (CGRect) -> Void
}

@MainActor
protocol Tool: AnyObject {
    var key: Character { get }
    var symbolName: String { get }
    var name: String { get }

    func mouseDown(_ event: ToolEvent, _ context: ToolContext)
    func mouseDragged(_ event: ToolEvent, _ context: ToolContext)
    func mouseUp(_ event: ToolEvent, _ context: ToolContext)
    func keyDown(_ event: NSEvent, _ context: ToolContext) -> Bool
    func drawOverlay(in context: CGContext)
    func optionsView(_ context: ToolContext) -> NSView?
}

extension Tool {
    var name: String { key.uppercased() }
    func keyDown(_ event: NSEvent, _ context: ToolContext) -> Bool { false }
    func drawOverlay(in context: CGContext) {}
    func optionsView(_ context: ToolContext) -> NSView? { nil }
}
