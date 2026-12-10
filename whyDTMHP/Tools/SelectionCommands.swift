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
        (toolContext.state.currentTool as? RectangleSelectionTool)?.cut(to: commandPasteboard, toolContext)
    }

    @objc func copy(_ sender: Any?) {
        guard acceptsImageTransfer else { return }
        let context = toolContext
        if let selection = context.state.currentTool as? RectangleSelectionTool, selection.canEditSelection {
            selection.copy(to: commandPasteboard, context)
        } else {
            ImagePasteboard.write(context.canvas.image, to: commandPasteboard)
        }
    }

    @objc func paste(_ sender: Any?) {
        guard acceptsImageTransfer, !visibleRect.isEmpty,
              let image = ImagePasteboard.read(from: commandPasteboard) else { return }
        let point = canvasPoint(for: visibleRect.origin)
        toolContext.placeFloating(image: image, at: CGPoint(x: max(0, point.x), y: max(0, point.y)))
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
        case #selector(cut(_:)), #selector(delete(_:)):
            (toolContext.state.currentTool as? RectangleSelectionTool)?.canEditSelection == true
        case #selector(copy(_:)):
            acceptsImageTransfer
        case #selector(paste(_:)):
            acceptsImageTransfer && !visibleRect.isEmpty && ImagePasteboard.containsImage(on: commandPasteboard)
        case #selector(selectAll(_:)):
            toolContext.state.registry.tools.contains { $0 is RectangleSelectionTool }
        case #selector(chooseTool(_:)):
            validateToolItem(item)
        case #selector(applyColorSizeCommand(_:)):
            validateColorSizeItem(item)
        default:
            true
        }
    }
}
