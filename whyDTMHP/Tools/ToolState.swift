import AppKit
import Combine

@MainActor
final class ToolState: ObservableObject {
    enum ShapeFill {
        case outline, filled
    }

    private enum SelectionTiming {
        case immediate
        case afterGesture((any Tool)?)
    }

    private var selectionTiming = SelectionTiming.immediate
    let registry: ToolRegistry
    @Published private(set) var currentTool: (any Tool)?
    @Published var primaryColor: NSColor = .black
    @Published var secondaryColor: NSColor = .white
    @Published var size = 1
    @Published var textSize = 12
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
        switch selectionTiming {
        case .immediate:
            applySelection(tool)
        case .afterGesture:
            selectionTiming = .afterGesture(tool)
        }
        return true
    }

    func beginGesture() {
        selectionTiming = .afterGesture(nil)
    }

    func finishGesture() {
        guard case let .afterGesture(tool) = selectionTiming else { return }
        selectionTiming = .immediate
        if let tool { applySelection(tool) }
    }

    private func applySelection(_ tool: any Tool) {
        if currentTool !== tool { currentTool = tool }
    }
}
