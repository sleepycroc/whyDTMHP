extension ToolState {
    func applyColorSizeShortcut(_ key: Character) -> Bool {
        let limits = 1...100
        switch key.lowercased() {
        case "x":
            (primaryColor, secondaryColor) = (secondaryColor, primaryColor)
        case "[":
            if size > limits.lowerBound { size -= 1 }
        case "]":
            if size < limits.upperBound { size += 1 }
        default:
            return false
        }
        return true
    }
}
