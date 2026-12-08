import AppKit
import Combine

class CanvasView: NSView {
    private let canvas: Canvas
    private let toolState: ToolState
    private var gestureTool: (any Tool)?
    private var selectionObservation: AnyCancellable?
    private var windowObservation: AnyCancellable?
    private var viewport = CanvasViewport() {
        didSet {
            if oldValue != viewport { needsDisplay = true }
        }
    }
    private var spaceHeld = false
    private var lastPanPoint: NSPoint?

    init(canvas: Canvas, toolState: ToolState) {
        self.canvas = canvas
        self.toolState = toolState
        super.init(frame: canvas.bounds)
        clipsToBounds = true
        canvas.onInvalidate = { [weak self] rect in
            guard let self else { return }
            setNeedsDisplay(rect.applying(viewport.bitmapToView))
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
        viewport.canvasPoint(for: viewPoint)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .control, .option])
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        switch (event.charactersIgnoringModifiers, flags) {
        case ("+", [.command]), ("+", [.command, .shift]), ("=", [.command]):
            viewport.step(inward: true, around: center)
        case ("-", [.command]):
            viewport.step(inward: false, around: center)
        case ("0", [.command]):
            viewport.fit(canvas.bounds, in: bounds)
        default:
            return super.performKeyEquivalent(with: event)
        }
        return true
    }

    override func magnify(with event: NSEvent) {
        viewport.magnify(by: event.magnification, around: viewPoint(for: event))
    }

    override func scrollWheel(with event: NSEvent) {
        let pointsPerUnit: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 16
        viewport.pan(by: CGVector(dx: event.scrollingDeltaX * pointsPerUnit,
                                  dy: -event.scrollingDeltaY * pointsPerUnit))
    }

    override func keyDown(with event: NSEvent) {
        let reserved: NSEvent.ModifierFlags = [.command, .control, .option]
        if event.charactersIgnoringModifiers == " ", event.modifierFlags.intersection(reserved).isEmpty {
            if !spaceHeld {
                spaceHeld = true
                updatePanCursor()
            }
            return
        }
        if toolState.currentTool?.keyDown(event, toolContext) == true { return }
        if event.modifierFlags.intersection(reserved).isEmpty,
           let key = event.charactersIgnoringModifiers, key.count == 1,
           let character = key.first,
           toolState.applyColorSizeShortcut(character) || toolState.select(key: character) {
            return
        }
        super.keyDown(with: event)
    }

    override func keyUp(with event: NSEvent) {
        if spaceHeld, event.charactersIgnoringModifiers == " " {
            spaceHeld = false
            updatePanCursor()
            return
        }
        super.keyUp(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if spaceHeld, gestureTool == nil {
            // Keep the gesture owned by pan until mouse-up, even if Space is released.
            lastPanPoint = viewPoint(for: event)
            updatePanCursor()
            return
        }
        let input = toolEvent(for: event)
        guard gestureTool == nil, canvas.bounds.contains(input.point),
              let tool = toolState.currentTool else { return }
        gestureTool = tool
        toolState.beginGesture()
        canvas.beginGroup(name: tool.name)
        tool.mouseDown(input, toolContext)
    }

    override func mouseDragged(with event: NSEvent) {
        if let previous = lastPanPoint {
            let point = viewPoint(for: event)
            viewport.pan(by: CGVector(dx: point.x - previous.x, dy: point.y - previous.y))
            lastPanPoint = point
            return
        }
        gestureTool?.mouseDragged(toolEvent(for: event), toolContext)
    }

    override func mouseUp(with event: NSEvent) {
        if lastPanPoint != nil {
            lastPanPoint = nil
            updatePanCursor()
            return
        }
        guard let tool = gestureTool else { return }
        defer { endGesture() }
        tool.mouseUp(toolEvent(for: event), toolContext)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window {
            endGesture()
            resetPanInput()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowObservation = window.map { window in
            NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification, object: window)
                .sink { [weak self] _ in self?.resetPanInput() }
        }
    }

    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        resetPanInput()
        return true
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        if let panCursor { addCursorRect(visibleRect, cursor: panCursor) }
    }

    private var panCursor: NSCursor? {
        if lastPanPoint != nil { return .closedHand }
        if spaceHeld, gestureTool == nil { return .openHand }
        return nil
    }

    private func updatePanCursor() {
        guard let window else { return }
        window.invalidateCursorRects(for: self)
        let pointer = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        if window.isKeyWindow, visibleRect.contains(pointer) || lastPanPoint != nil {
            (panCursor ?? .arrow).set()
        }
    }

    private func resetPanInput() {
        guard spaceHeld || lastPanPoint != nil else { return }
        spaceHeld = false
        lastPanPoint = nil
        updatePanCursor()
    }

    private func endGesture() {
        guard gestureTool != nil else { return }
        gestureTool = nil
        canvas.endGroup()
        toolState.finishGesture()
        if spaceHeld { updatePanCursor() }
    }

    private func toolEvent(for event: NSEvent) -> ToolEvent {
        let point = canvasPoint(for: viewPoint(for: event))
        return ToolEvent(point: point, modifierFlags: event.modifierFlags, clickCount: event.clickCount)
    }

    private func viewPoint(for event: NSEvent) -> NSPoint {
        convert(event.locationInWindow, from: nil)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        Chrome.workspace.setFill()
        dirtyRect.fill()

        context.saveGState()
        context.clip(to: dirtyRect)
        let transform = viewport.bitmapToView
        let inverse = transform.inverted()
        context.concatenate(transform)

        let image = canvas.image
        var rects: UnsafePointer<NSRect>?
        var count = 0
        getRectsBeingDrawn(&rects, count: &count)
        if let rects, count > 0 {
            for rect in UnsafeBufferPointer(start: rects, count: count) {
                drawBitmap(image, in: rect.applying(inverse), context: context)
            }
        } else {
            drawBitmap(image, in: dirtyRect.applying(inverse), context: context)
        }
        context.clip(to: canvas.bounds)
        toolState.currentTool?.drawOverlay(in: context)
        context.restoreGState()
    }

    private func drawBitmap(_ image: CGImage, in dirtyRect: NSRect, context: CGContext) {
        let rect = dirtyRect.intersection(canvas.bounds).integral
        guard !rect.isEmpty, let pixels = image.cropping(to: rect) else { return }

        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .none
        context.draw(pixels, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }
}
