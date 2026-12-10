extension ToolState {
    /// Whether the current tool has a size; tools without one ignore `[` and `]`.
    var canAdjustSize: Bool { currentTool?.sizeUnit != nil }

    /// The current tool's size in its own unit: `size` in px, or `textSize` in pt for Text.
    var currentToolSize: Int? {
        switch currentTool?.sizeUnit {
        case .pixels: size
        case .points: textSize
        case nil: nil
        }
    }

    func setCurrentToolSize(_ value: Int) {
        guard let unit = currentTool?.sizeUnit else { return }
        let clamped = min(max(value, unit.range.lowerBound), unit.range.upperBound)
        switch unit {
        case .pixels: if size != clamped { size = clamped }
        case .points: if textSize != clamped { textSize = clamped }
        }
    }

    func applyColorSizeShortcut(_ key: Character) -> Bool {
        let direction: Int
        switch key.lowercased() {
        case "x":
            (primaryColor, secondaryColor) = (secondaryColor, primaryColor)
            return true
        case "[":
            direction = -1
        case "]":
            direction = 1
        default:
            return false
        }
        if let unit = currentTool?.sizeUnit, let value = currentToolSize {
            setCurrentToolSize(value + direction * unit.step)
        }
        return true
    }
}
