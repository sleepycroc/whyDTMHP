import AppKit

final class EyedropperTool: Tool {
    let key: Character = "i"
    let symbolName = "eyedropper"
    let name = "Eyedropper"

    func mouseDown(_ event: ToolEvent, _ context: ToolContext) {
        let canvas = context.canvas
        guard canvas.bounds.contains(event.point), let pixels = CanvasPixels(canvas.image) else { return }
        let color = pixels[Int(event.point.x), Int(event.point.y)].color
        if event.modifierFlags.contains(.option) {
            context.state.secondaryColor = color
        } else {
            context.state.primaryColor = color
        }
    }

    func mouseDragged(_ event: ToolEvent, _ context: ToolContext) {}
    func mouseUp(_ event: ToolEvent, _ context: ToolContext) {}
}
