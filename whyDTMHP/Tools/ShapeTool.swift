import AppKit

@MainActor
final class ShapeTool: Tool {
    enum Kind {
        case line, rectangle, ellipse

        func path(from start: CGPoint, event: ToolEvent) -> CGPath? {
            let end = event.point
            let constrained = event.modifierFlags.contains(.shift)
            switch self {
            case .line:
                let tip = constrained ? Self.snappedLineEnd(from: start, to: end) : end
                let path = CGMutablePath()
                path.move(to: start)
                path.addLine(to: tip)
                return path
            case .rectangle, .ellipse:
                let bounds = Self.box(from: start, to: end, constrained: constrained)
                guard !bounds.isEmpty else { return nil }
                return self == .rectangle
                    ? CGPath(rect: bounds, transform: nil)
                    : CGPath(ellipseIn: bounds, transform: nil)
            }
        }

        private static func snappedLineEnd(from start: CGPoint, to end: CGPoint) -> CGPoint {
            let dx = end.x - start.x
            let dy = end.y - start.y
            let step = CGFloat.pi / 4
            let angle = (atan2(dy, dx) / step).rounded() * step
            let length = dx * cos(angle) + dy * sin(angle)
            return CGPoint(x: start.x + length * cos(angle), y: start.y + length * sin(angle))
        }

        private static func box(from start: CGPoint, to end: CGPoint, constrained: Bool) -> CGRect {
            var dx = end.x - start.x
            var dy = end.y - start.y
            if constrained {
                let side = max(abs(dx), abs(dy))
                dx = dx < 0 ? -side : side
                dy = dy < 0 ? -side : side
            }
            return CGRect(x: start.x + min(0, dx), y: start.y + min(0, dy),
                          width: abs(dx), height: abs(dy))
        }
    }

    let key: Character
    let symbolName: String
    let name: String
    let sizeUnit: ToolSizeUnit? = .pixels
    let pointerStyle = ToolPointerStyle.crosshair
    private let kind: Kind
    private var start: CGPoint?
    private var preview: Mark?

    init(_ kind: Kind) {
        self.kind = kind
        let identity: (Character, String, String) = switch kind {
        case .line: ("l", "line.diagonal", "Line")
        case .rectangle: ("r", "rectangle", "Rectangle")
        case .ellipse: ("o", "oval", "Ellipse")
        }
        (key, symbolName, name) = identity
    }

    func mouseDown(_ event: ToolEvent, _ context: ToolContext) {
        start = event.point
        preview = nil
        context.invalidateOverlay()
    }

    func mouseDragged(_ event: ToolEvent, _ context: ToolContext) {
        preview = mark(for: event, state: context.state)
        context.invalidateOverlay()
    }

    func mouseUp(_ event: ToolEvent, _ context: ToolContext) {
        let mark = mark(for: event, state: context.state)
        cancelGesture(context)
        if let mark {
            context.canvas.edit(dirtyRect: mark.dirtyRect) { mark.draw(in: $0) }
        }
    }

    func cancelGesture(_ context: ToolContext) {
        start = nil
        preview = nil
        context.invalidateOverlay()
    }

    func drawOverlay(in context: CGContext) {
        preview?.draw(in: context)
    }

    func optionsView(_ context: ToolContext) -> NSView? {
        switch kind {
        case .line: nil
        case .rectangle, .ellipse: ShapeFillOptions(state: context.state, symbolName: symbolName)
        }
    }

    private func mark(for event: ToolEvent, state: ToolState) -> Mark? {
        let width = CGFloat(max(1, state.size))
        guard let start, let path = kind.path(from: start, event: event) else { return nil }
        let filled = kind != .line && state.shapeFill == .filled
        return Mark(path: path, color: state.primaryColor.cgColor, width: width, filled: filled)
    }
}

private struct Mark {
    let path: CGPath
    let color: CGColor
    let width: CGFloat
    let filled: Bool

    var dirtyRect: CGRect {
        let padding = (filled ? 0 : width / 2) + 1 // Stroke and antialias coverage.
        return path.boundingBoxOfPath.insetBy(dx: -padding, dy: -padding).integral
    }

    func draw(in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        context.setShouldAntialias(true)
        context.beginPath()
        context.addPath(path)
        if filled {
            context.setFillColor(color)
            context.fillPath()
        } else {
            context.setStrokeColor(color)
            context.setLineWidth(width)
            context.setLineCap(.round)
            context.strokePath()
        }
    }
}
