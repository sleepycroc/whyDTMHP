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

enum ToolSizeUnit {
    case pixels, points

    var range: ClosedRange<Int> {
        switch self {
        case .pixels: 1...100
        case .points: 8...96
        }
    }

    /// Change per `[` or `]` press.
    var step: Int {
        switch self {
        case .pixels: 1
        case .points: 2
        }
    }

    var label: String {
        switch self {
        case .pixels: "px"
        case .points: "pt"
        }
    }
}

enum ToolPointerStyle {
    case arrow, crosshair, iBeam
    /// An outline circle of the current pixel size follows the pointer.
    case sizeOutline
}

@MainActor
protocol Tool: AnyObject {
    var key: Character { get }
    var symbolName: String { get }
    var name: String { get }
    /// Unit of the size this tool reads; nil when the tool has no size.
    var sizeUnit: ToolSizeUnit? { get }
    var pointerStyle: ToolPointerStyle { get }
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
    var sizeUnit: ToolSizeUnit? { nil }
    var pointerStyle: ToolPointerStyle { .arrow }
    var capturesKeyboard: Bool { false }
    func cancelGesture(_ context: ToolContext) {}
    func keyDown(_ event: NSEvent, _ context: ToolContext) -> Bool { false }
    func drawOverlay(in context: CGContext) {}
    func optionsView(_ context: ToolContext) -> NSView? { nil }
}
