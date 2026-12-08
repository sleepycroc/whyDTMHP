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
    /// Gives an active text entry first refusal of Space, which normally starts pan mode.
    var capturesKeyboard: Bool { get }

    func mouseDown(_ event: ToolEvent, _ context: ToolContext)
    func mouseDragged(_ event: ToolEvent, _ context: ToolContext)
    func mouseUp(_ event: ToolEvent, _ context: ToolContext)
    /// Clear transient gesture state without writing pixels. Earlier edits stay in the group.
    func cancelGesture(_ context: ToolContext)
    func keyDown(_ event: NSEvent, _ context: ToolContext) -> Bool
    func drawOverlay(in context: CGContext)
    func optionsView(_ context: ToolContext) -> NSView?
}

extension Tool {
    var name: String { key.uppercased() }
    var capturesKeyboard: Bool { false }
    func cancelGesture(_ context: ToolContext) {}
    func keyDown(_ event: NSEvent, _ context: ToolContext) -> Bool { false }
    func drawOverlay(in context: CGContext) {}
    func optionsView(_ context: ToolContext) -> NSView? { nil }
}
