import AppKit

@MainActor
final class FreehandTool: Tool {
    enum Kind {
        case pencil, brush, eraser
    }

    private let kind: Kind
    private var previousPoint: CGPoint?

    init(_ kind: Kind) {
        self.kind = kind
    }

    var key: Character {
        switch kind {
        case .pencil: "p"
        case .brush: "b"
        case .eraser: "e"
        }
    }

    var symbolName: String {
        switch kind {
        case .pencil: "pencil"
        case .brush: "paintbrush"
        case .eraser: "eraser"
        }
    }

    var name: String {
        switch kind {
        case .pencil: "Pencil"
        case .brush: "Brush"
        case .eraser: "Eraser"
        }
    }

    var sizeUnit: ToolSizeUnit? {
        switch kind {
        case .pencil: nil
        case .brush, .eraser: .pixels
        }
    }

    var pointerStyle: ToolPointerStyle {
        switch kind {
        case .pencil: .arrow
        case .brush, .eraser: .sizeOutline
        }
    }

    func optionsView(_ context: ToolContext) -> NSView? {
        switch kind {
        case .pencil, .brush: nil
        case .eraser: EraserOptions(state: context.state)
        }
    }

    func mouseDown(_ event: ToolEvent, _ context: ToolContext) {
        previousPoint = nil
        extend(to: event.point, in: context)
    }

    func mouseDragged(_ event: ToolEvent, _ context: ToolContext) {
        extend(to: event.point, in: context)
    }

    func mouseUp(_ event: ToolEvent, _ context: ToolContext) {
        extend(to: event.point, in: context)
        cancelGesture(context)
    }

    func cancelGesture(_ context: ToolContext) {
        previousPoint = nil
    }

    private func extend(to point: CGPoint, in context: ToolContext) {
        let start = previousPoint
        previousPoint = point
        guard start != point else { return }

        switch kind {
        case .pencil:
            pencil(from: start, to: point, in: context)
        case .brush, .eraser:
            let color = kind == .eraser ? context.state.secondaryColor : context.state.primaryColor
            guard let ink = color.usingColorSpace(.sRGB)?.cgColor else { return }
            let diameter = CGFloat(max(1, context.state.size))
            let end = CGRect(x: point.x - diameter / 2, y: point.y - diameter / 2,
                             width: diameter, height: diameter)
            let first = start ?? point
            let dirty = end.union(end.offsetBy(dx: first.x - point.x, dy: first.y - point.y))
            context.canvas.edit(dirtyRect: dirty) { graphics in
                graphics.setShouldAntialias(true)
                if kind == .eraser { graphics.setBlendMode(.copy) }
                if let start {
                    // A round-capped segment sweeps the circular stamp continuously between samples.
                    graphics.setStrokeColor(ink)
                    graphics.setLineWidth(diameter)
                    graphics.setLineCap(.round)
                    graphics.strokeLineSegments(between: [start, point])
                } else {
                    graphics.setFillColor(ink)
                    graphics.fillEllipse(in: end)
                }
            }
        }
    }

    private func pencil(from start: CGPoint?, to end: CGPoint, in context: ToolContext) {
        guard let color = context.state.primaryColor.usingColorSpace(.sRGB)?.cgColor else { return }
        let last = CGPoint(x: floor(end.x), y: floor(end.y))
        let first = start.map { CGPoint(x: floor($0.x), y: floor($0.y)) } ?? last
        let dx = last.x - first.x
        let dy = last.y - first.y
        let steps = Int(max(abs(dx), abs(dy)))
        guard start == nil || steps > 0 else { return }

        let dirty = CGRect(x: min(first.x, last.x), y: min(first.y, last.y),
                           width: abs(dx) + 1, height: abs(dy) + 1)
        context.canvas.edit(dirtyRect: dirty) { graphics in
            graphics.setFillColor(color)
            if steps == 0 {
                graphics.fill(dirty)
            } else {
                // Walk the dominant axis one pixel at a time. The first cell was already painted.
                for index in 1...steps {
                    let fraction = CGFloat(index) / CGFloat(steps)
                    graphics.fill(CGRect(x: (first.x + fraction * dx).rounded(),
                                         y: (first.y + fraction * dy).rounded(), width: 1, height: 1))
                }
            }
        }
    }
}
