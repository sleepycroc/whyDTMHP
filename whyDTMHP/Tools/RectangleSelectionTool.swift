import AppKit
import Combine
import UniformTypeIdentifiers

@MainActor
final class RectangleSelectionTool: Tool {
    private enum Selection {
        case marquee(CGRect)
        case floating(FloatingSelection)

        var rect: CGRect {
            switch self {
            case let .marquee(rect): rect
            case let .floating(pixels): pixels.rect
            }
        }

        var liftRect: CGRect? {
            switch self {
            case .marquee: nil
            case let .floating(pixels): pixels.lift?.rect
            }
        }
    }

    private enum Gesture {
        case marquee(anchor: CGPoint)
        case move(anchor: CGPoint, initial: Selection)
    }

    let key: Character = "m"
    let name = "Rectangle Selection"
    let symbolName = "rectangle.dashed"

    private var selection: Selection?
    private var gesture: Gesture?
    private var toolObservation: AnyCancellable?
    private var animation: Timer?
    private var phase: CGFloat = 0
    private var invalidateOverlayRect: ((CGRect) -> Void)?

    var canEditSelection: Bool { selection != nil && gesture == nil }

    func mouseDown(_ event: ToolEvent, _ context: ToolContext) {
        connect(context)
        let anchor = pixel(at: event.point)
        if let selection, selection.rect.contains(anchor) {
            gesture = .move(anchor: anchor, initial: selection)
        } else {
            finish(in: context.canvas)
            gesture = .marquee(anchor: anchor)
        }
    }

    func mouseDragged(_ event: ToolEvent, _ context: ToolContext) {
        guard let gesture else { return }
        let point = pixel(at: event.point)
        switch gesture {
        case let .marquee(anchor):
            let rect = CGRect(x: min(anchor.x, point.x), y: min(anchor.y, point.y),
                              width: abs(point.x - anchor.x) + 1, height: abs(point.y - anchor.y) + 1)
            show(point == anchor ? nil : .marquee(rect.intersection(context.canvas.bounds)))
        case let .move(anchor, initial):
            guard let selection else { return }
            let origin = initial.rect.origin
            let destination = CGPoint(x: origin.x + point.x - anchor.x, y: origin.y + point.y - anchor.y)
            guard destination != selection.rect.origin else { return }
            var pixels: FloatingSelection
            switch selection {
            case let .marquee(rect):
                guard let image = context.canvas.image.cropping(to: rect) else { return }
                pixels = FloatingSelection(image: image, lift: .init(rect: rect, color: context.state.secondaryColor.cgColor),
                                           origin: destination)
            case let .floating(floating):
                pixels = floating
                pixels.origin = destination
            }
            if let lift = pixels.lift, lift.rect == pixels.rect {
                show(.marquee(lift.rect))
            } else {
                show(.floating(pixels))
            }
        }
    }

    func mouseUp(_ event: ToolEvent, _ context: ToolContext) {
        mouseDragged(event, context)
        gesture = nil
    }

    func cancelGesture(_ context: ToolContext) {
        guard let gesture else { return }
        self.gesture = nil
        switch gesture {
        case .marquee:
            show(nil)
        case let .move(_, initial):
            show(initial)
        }
    }

    func keyDown(_ event: NSEvent, _ context: ToolContext) -> Bool {
        switch event.charactersIgnoringModifiers {
        case "\u{1b}" where selection != nil || gesture != nil:
            finish(in: context.canvas)
            return true
        case "\u{7f}", "\u{f728}":
            guard canEditSelection else { return false }
            delete(context)
            return true
        default:
            return false
        }
    }

    func drawOverlay(in context: CGContext) {
        guard let selection else { return }
        context.saveGState()
        if case let .floating(pixels) = selection { pixels.drawPreview(in: context) }
        context.setShouldAntialias(false)
        context.setLineWidth(1)
        let border = selection.rect.insetBy(dx: 0.5, dy: 0.5)
        context.setStrokeColor(Chrome.surface.cgColor)
        context.stroke(border)
        context.setStrokeColor(Chrome.ink.cgColor)
        context.setLineDash(phase: phase, lengths: [4, 4])
        context.stroke(border)
        context.restoreGState()
    }

    func selectAll(_ context: ToolContext) {
        guard gesture == nil else { return }
        connect(context)
        finish(in: context.canvas)
        show(.marquee(context.canvas.bounds))
    }

    func copy(to pasteboard: NSPasteboard, _ context: ToolContext) {
        guard writeSelection(to: pasteboard, from: context.canvas) else { return }
        if case let .floating(pixels) = selection {
            // Copy accepts the floating move without deselecting its destination.
            pixels.commit(to: context.canvas, actionName: name)
            let rect = pixels.rect.intersection(context.canvas.bounds)
            show(rect.isEmpty ? nil : .marquee(rect))
        }
    }

    func cut(to pasteboard: NSPasteboard, _ context: ToolContext) {
        guard writeSelection(to: pasteboard, from: context.canvas) else { return }
        delete(context)
    }

    func delete(_ context: ToolContext) {
        guard canEditSelection, let selection else { return }
        let rect: CGRect?
        switch selection {
        case let .marquee(selected): rect = selected
        case let .floating(pixels): rect = pixels.lift?.rect
        }
        if let rect {
            context.canvas.edit(dirtyRect: rect) { drawing in
                drawing.setBlendMode(.copy)
                drawing.setFillColor(context.state.secondaryColor.cgColor)
                drawing.fill(rect)
            }
        }
        show(nil)
    }

    func placeFloating(image: CGImage, at point: CGPoint, in context: ToolContext) {
        guard gesture == nil else { return }
        connect(context)
        finish(in: context.canvas)
        show(.floating(FloatingSelection(image: image, lift: nil, origin: pixel(at: point))))
    }

    private func connect(_ context: ToolContext) {
        invalidateOverlayRect = context.invalidateOverlayRect
        guard toolObservation == nil else { return }
        toolObservation = context.state.$currentTool.dropFirst().sink { [weak self, weak canvas = context.canvas] next in
            guard let self, let canvas, next !== self else { return }
            self.finish(in: canvas)
        }
    }

    private func finish(in canvas: Canvas) {
        if case let .floating(pixels) = selection { pixels.commit(to: canvas, actionName: name) }
        gesture = nil
        show(nil)
    }

    private func show(_ selection: Selection?) {
        let previous = self.selection
        self.selection = selection
        if let previous { invalidateOverlayRect?(previous.rect) }
        if let selection, selection.rect != previous?.rect { invalidateOverlayRect?(selection.rect) }
        if previous?.liftRect != selection?.liftRect {
            if let source = previous?.liftRect { invalidateOverlayRect?(source) }
            if let source = selection?.liftRect { invalidateOverlayRect?(source) }
        }
        if selection == nil {
            animation?.invalidate()
            animation = nil
            phase = 0
        } else if animation == nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] timer in
                guard let self else {
                    timer.invalidate()
                    return
                }
                MainActor.assumeIsolated {
                    self.phase = (self.phase + 1).truncatingRemainder(dividingBy: 8)
                    self.invalidateMarqueeBorder()
                }
            }
            timer.tolerance = 0.02
            RunLoop.main.add(timer, forMode: .common)
            animation = timer
        }
    }

    private func invalidateMarqueeBorder() {
        guard let rect = selection?.rect, let invalidateOverlayRect else { return }
        if rect.width <= 2 || rect.height <= 2 {
            invalidateOverlayRect(rect)
            return
        }
        invalidateOverlayRect(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1))
        invalidateOverlayRect(CGRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1))
        invalidateOverlayRect(CGRect(x: rect.minX, y: rect.minY + 1, width: 1, height: rect.height - 2))
        invalidateOverlayRect(CGRect(x: rect.maxX - 1, y: rect.minY + 1, width: 1, height: rect.height - 2))
    }

    private func writeSelection(to pasteboard: NSPasteboard, from canvas: Canvas) -> Bool {
        guard canEditSelection, let selection else { return false }
        let image = switch selection {
        case let .marquee(rect): canvas.image.cropping(to: rect)
        case let .floating(pixels): pixels.image
        }
        guard let image, let data = try? ImageFile.encode(image, type: UTType.png.identifier) else { return false }
        let item = NSPasteboardItem()
        guard item.setData(data, forType: .png) else { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }

    private func pixel(at point: CGPoint) -> CGPoint {
        CGPoint(x: floor(point.x), y: floor(point.y))
    }
}
