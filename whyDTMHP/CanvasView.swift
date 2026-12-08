import AppKit
import Combine

class CanvasView: NSView {
    private let canvas: Canvas
    private let toolState: ToolState
    private var gestureTool: (any Tool)?
    private var selectionObservation: AnyCancellable?

    init(canvas: Canvas, toolState: ToolState) {
        self.canvas = canvas
        self.toolState = toolState
        super.init(frame: canvas.bounds)
        clipsToBounds = true
        canvas.onInvalidate = { [weak self] rect in
            self?.setNeedsDisplay(rect)
        }
        selectionObservation = toolState.$currentTool.sink { [weak self] _ in
            self?.needsDisplay = true
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("CanvasView requires a canvas")
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    var toolContext: ToolContext {
        ToolContext(
            canvas: canvas, state: toolState,
            invalidateOverlay: { [weak self] in self?.needsDisplay = true },
            invalidateOverlayRect: { [weak self] rect in
                guard let self else { return }
                let visible = rect.intersection(self.canvas.bounds).intersection(self.bounds)
                // The bitmap and view currently share the same top-left coordinates.
                if !visible.isEmpty { self.setNeedsDisplay(visible) }
            }
        )
    }

    /// Takes a view-local point and returns an unclamped, top-left bitmap point.
    func canvasPoint(for viewPoint: NSPoint) -> CGPoint {
        viewPoint // One point per pixel, with matching origins until zoom and pan.
    }

    override func keyDown(with event: NSEvent) {
        if toolState.currentTool?.keyDown(event, toolContext) == true { return }
        let reserved: NSEvent.ModifierFlags = [.command, .control, .option]
        if event.modifierFlags.intersection(reserved).isEmpty,
           let key = event.charactersIgnoringModifiers, key.count == 1,
           let character = key.first,
           toolState.applyColorSizeShortcut(character) || toolState.select(key: character) {
            return
        }
        super.keyDown(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let input = toolEvent(for: event)
        guard gestureTool == nil, canvas.bounds.contains(input.point),
              let tool = toolState.currentTool else { return }
        gestureTool = tool
        toolState.beginGesture()
        canvas.beginGroup(name: tool.name)
        tool.mouseDown(input, toolContext)
    }

    override func mouseDragged(with event: NSEvent) {
        gestureTool?.mouseDragged(toolEvent(for: event), toolContext)
    }

    override func mouseUp(with event: NSEvent) {
        guard let tool = gestureTool else { return }
        defer { endGesture() }
        tool.mouseUp(toolEvent(for: event), toolContext)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window { endGesture() }
        super.viewWillMove(toWindow: newWindow)
    }

    private func endGesture() {
        guard gestureTool != nil else { return }
        gestureTool = nil
        canvas.endGroup()
        toolState.finishGesture()
    }

    private func toolEvent(for event: NSEvent) -> ToolEvent {
        let point = canvasPoint(for: convert(event.locationInWindow, from: nil))
        return ToolEvent(point: point, modifierFlags: event.modifierFlags, clickCount: event.clickCount)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        Chrome.workspace.setFill()
        dirtyRect.fill()

        let image = canvas.image
        var rects: UnsafePointer<NSRect>?
        var count = 0
        getRectsBeingDrawn(&rects, count: &count)
        if let rects, count > 0 {
            for rect in UnsafeBufferPointer(start: rects, count: count) {
                drawBitmap(image, in: rect, context: context)
            }
        } else {
            drawBitmap(image, in: dirtyRect, context: context)
        }
        context.saveGState()
        context.clip(to: canvas.bounds)
        toolState.currentTool?.drawOverlay(in: context)
        context.restoreGState()
    }

    private func drawBitmap(_ image: CGImage, in dirtyRect: NSRect, context: CGContext) {
        let rect = dirtyRect.intersection(canvas.bounds).integral
        guard !rect.isEmpty, let pixels = image.cropping(to: rect) else { return }

        context.saveGState()
        context.clip(to: dirtyRect)
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .none
        context.draw(pixels, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }
}
