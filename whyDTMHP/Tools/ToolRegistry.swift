@MainActor
struct ToolRegistry {
    // Build fresh tools per document so transient tool state cannot leak between windows.
    static var all: [any Tool] {
        [
            FreehandTool(.pencil),
            FreehandTool(.brush),
            FreehandTool(.eraser),
            ShapeTool(.line),
            ShapeTool(.rectangle),
            ShapeTool(.ellipse),
            BucketTool(),
            EyedropperTool(),
            TextTool(),
            RectangleSelectionTool(),
        ]
    }

    let tools: [any Tool]

    init(tools: [any Tool] = ToolRegistry.all) {
        self.tools = tools
    }
}
