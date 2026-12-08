import AppKit
import Combine

@MainActor
final class ToolState: ObservableObject {
    enum ShapeFill {
        case outline, filled
    }

    let registry: ToolRegistry
    @Published private(set) var currentTool: (any Tool)?
    @Published var primaryColor: NSColor = .black
    @Published var secondaryColor: NSColor = .white
    @Published var size = 1
    @Published var shapeFill: ShapeFill = .outline

    init(registry: ToolRegistry = ToolRegistry()) {
        self.registry = registry
        currentTool = registry.tools.first
    }

    @discardableResult
    func select(key: Character) -> Bool {
        guard let tool = registry.tools.first(where: { $0.key.lowercased() == key.lowercased() }) else {
            return false
        }
        if currentTool !== tool { currentTool = tool }
        return true
    }
}
