import AppKit

/// Tools menu items carry their single-key shortcut as a display-only key equivalent.
extension CanvasView {
    @objc func chooseTool(_ sender: NSMenuItem) {
        guard let key = sender.keyEquivalent.first else { return }
        toolContext.state.select(key: key)
    }

    func validateToolItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if let menuItem = item as? NSMenuItem {
            let current = toolContext.state.currentTool.map { String($0.key) }
            menuItem.state = current == menuItem.keyEquivalent ? .on : .off
        }
        return true
    }

    func validateColorSizeItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        guard let key = (item as? NSMenuItem)?.keyEquivalent, key == "[" || key == "]" else { return true }
        return toolContext.state.canAdjustSize
    }

    @objc func applyColorSizeCommand(_ sender: NSMenuItem) {
        guard let key = sender.keyEquivalent.first else { return }
        _ = toolContext.state.applyColorSizeShortcut(key)
    }
}
