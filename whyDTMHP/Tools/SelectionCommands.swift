import AppKit

extension ToolContext {
    /// Selects the marquee tool and places pixels in top-left canvas coordinates.
    func placeFloating(image: CGImage, at point: CGPoint) {
        guard state.select(key: "m"), let tool = state.currentTool as? RectangleSelectionTool else { return }
        tool.placeFloating(image: image, at: point, in: self)
    }
}

extension CanvasView: NSUserInterfaceValidations {
    @objc func cut(_ sender: Any?) {
        (toolContext.state.currentTool as? RectangleSelectionTool)?.cut(to: .general, toolContext)
    }

    @objc func copy(_ sender: Any?) {
        (toolContext.state.currentTool as? RectangleSelectionTool)?.copy(to: .general, toolContext)
    }

    @objc func delete(_ sender: Any?) {
        (toolContext.state.currentTool as? RectangleSelectionTool)?.delete(toolContext)
    }

    override func selectAll(_ sender: Any?) {
        let context = toolContext
        guard context.state.select(key: "m") else { return }
        (context.state.currentTool as? RectangleSelectionTool)?.selectAll(context)
    }

    func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(cut(_:)), #selector(copy(_:)), #selector(delete(_:)):
            (toolContext.state.currentTool as? RectangleSelectionTool)?.canEditSelection == true
        case #selector(selectAll(_:)):
            toolContext.state.registry.tools.contains { $0 is RectangleSelectionTool }
        default:
            true
        }
    }
}
