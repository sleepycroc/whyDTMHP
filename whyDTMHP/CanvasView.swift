import AppKit
import Combine

class CanvasView: NSView {
    private struct PointerDrag {
        enum Route {
            case workspace
            case tool(any Tool)
            case pan
        }

        var location: NSPoint
        var route: Route
    }

    private let canvas: Canvas
    private let toolState: ToolState
    private let pasteboard: NSPasteboard?
    private var pointerDrag: PointerDrag?
    private var selectionObservation: AnyCancellable?
    private var windowObservation: AnyCancellable?
    private var viewport = CanvasViewport() {
        didSet {
            if oldValue != viewport { needsDisplay = true }
        }
    }
    private var spaceHeld = false

    init(canvas: Canvas, toolState: ToolState, pasteboard: NSPasteboard? = nil) {
        self.canvas = canvas
        self.toolState = toolState
        self.pasteboard = pasteboard
        super.init(frame: canvas.bounds)
        clipsToBounds = true
        registerForDraggedTypes(ImagePasteboard.dropTypes)
        canvas.onInvalidate = { [weak self] rect in
            // A resize or replaced bitmap reports through here; keep an unnavigated view centered.
            self?.placeCanvas()
            self?.invalidateBitmapRect(rect)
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

    var commandPasteboard: NSPasteboard { pasteboard ?? .general }
    var acceptsImageTransfer: Bool { pointerDrag == nil }

    var toolContext: ToolContext {
        ToolContext(
            canvas: canvas, state: toolState,
            invalidateOverlay: { [weak self] in self?.needsDisplay = true },
            invalidateOverlayRect: { [weak self] rect in
                guard let self else { return }
                invalidateBitmapRect(rect.intersection(canvas.bounds))
            }
        )
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        placeCanvas()
    }

    private func placeCanvas() {
        viewport.place(canvas.bounds, in: bounds)
    }

    private func invalidateBitmapRect(_ rect: CGRect) {
        guard !rect.isEmpty else { return }
        let visible = rect.applying(viewport.bitmapToView).intersection(bounds)
        if !visible.isEmpty { setNeedsDisplay(visible) }
    }

    /// Takes a view-local point and returns an unclamped, top-left bitmap point.
    func canvasPoint(for viewPoint: NSPoint) -> CGPoint {
        viewport.canvasPoint(for: viewPoint)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // The View menu owns the other zoom keys; its Cmd+ item does not match unshifted Cmd= on US layouts.
        let flags = event.modifierFlags.intersection([.command, .shift, .control, .option])
        guard event.charactersIgnoringModifiers == "=", flags == [.command] else {
            return super.performKeyEquivalent(with: event)
        }
        zoomIn(nil)
        return true
    }

    private var center: NSPoint { NSPoint(x: bounds.midX, y: bounds.midY) }

    @objc func zoomIn(_ sender: Any?) {
        viewport.step(inward: true, around: center)
    }

    @objc func zoomOut(_ sender: Any?) {
        viewport.step(inward: false, around: center)
    }

    @objc func zoomToActualSize(_ sender: Any?) {
        viewport.showActualSize(around: center)
    }

    @objc func zoomToFit(_ sender: Any?) {
        viewport.fit(canvas.bounds, in: bounds)
    }

    override func magnify(with event: NSEvent) {
        viewport.magnify(by: event.magnification, around: viewPoint(for: event))
    }

    override func scrollWheel(with event: NSEvent) {
        let pointsPerUnit: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 16
        viewport.pan(by: CGVector(dx: event.scrollingDeltaX * pointsPerUnit,
                                  dy: -event.scrollingDeltaY * pointsPerUnit))
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        let pasteboard = sender.draggingPasteboard
        guard acceptsImageTransfer, sender.draggingSourceOperationMask.contains(.copy),
              ImagePasteboard.containsImage(on: pasteboard) || ImagePasteboard.containsImageFile(on: pasteboard)
        else { return [] }
        return .copy
    }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        acceptsImageTransfer && canvas.bounds.contains(canvasPoint(for: convert(sender.draggingLocation, from: nil)))
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        placeDroppedImage(from: sender.draggingPasteboard, atWindowPoint: sender.draggingLocation)
    }

    func placeDroppedImage(from pasteboard: NSPasteboard, atWindowPoint windowPoint: NSPoint) -> Bool {
        let point = canvasPoint(for: convert(windowPoint, from: nil))
        guard acceptsImageTransfer, canvas.bounds.contains(point),
              let image = ImagePasteboard.readDrop(from: pasteboard) else { return false }
        window?.makeFirstResponder(self)
        toolContext.placeFloating(image: image, at: point)
        return true
    }

    override func keyDown(with event: NSEvent) {
        let reserved: NSEvent.ModifierFlags = [.command, .control, .option]
        if event.charactersIgnoringModifiers == " ", event.modifierFlags.intersection(reserved).isEmpty {
            guard !spaceHeld else { return }
            if let tool = toolState.currentTool, tool.capturesKeyboard, tool.keyDown(event, toolContext) {
                return
            }
            spaceHeld = true
            if let drag = pointerDrag {
                pointerDrag?.route = .pan
                if case let .tool(tool) = drag.route { cancelToolGesture(tool) }
            }
            updatePanCursor()
            return
        }
        if toolState.currentTool?.keyDown(event, toolContext) == true { return }
        if event.modifierFlags.intersection(reserved).isEmpty,
           let character = event.shortcutCharacter,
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
        guard pointerDrag == nil else { return }
        let location = viewPoint(for: event)
        if spaceHeld {
            pointerDrag = PointerDrag(location: location, route: .pan)
            updatePanCursor()
            return
        }
        let input = toolEvent(for: event, at: location)
        guard canvas.bounds.contains(input.point), let tool = toolState.currentTool else {
            pointerDrag = PointerDrag(location: location, route: .workspace)
            return
        }
        pointerDrag = PointerDrag(location: location, route: .tool(tool))
        toolState.beginGesture()
        canvas.beginGroup(name: tool.name)
        tool.mouseDown(input, toolContext)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag = pointerDrag else { return }
        let point = viewPoint(for: event)
        pointerDrag?.location = point
        switch drag.route {
        case .workspace:
            break
        case let .tool(tool):
            tool.mouseDragged(toolEvent(for: event, at: point), toolContext)
        case .pan:
            viewport.pan(by: CGVector(dx: point.x - drag.location.x, dy: point.y - drag.location.y))
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let drag = pointerDrag else { return }
        pointerDrag = nil
        switch drag.route {
        case .workspace:
            break
        case let .tool(tool):
            tool.mouseUp(toolEvent(for: event, at: viewPoint(for: event)), toolContext)
            endToolGesture()
        case .pan:
            updatePanCursor()
        }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window { resetInput() }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowObservation = window.map { window in
            NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification, object: window)
                .sink { [weak self] _ in self?.resetInput() }
        }
    }

    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        resetInput()
        return true
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        if let panCursor { addCursorRect(visibleRect, cursor: panCursor) }
    }

    private var panCursor: NSCursor? {
        if case .pan? = pointerDrag?.route { return .closedHand }
        if spaceHeld { return .openHand }
        return nil
    }

    private func updatePanCursor() {
        guard let window else { return }
        window.invalidateCursorRects(for: self)
        let pointer = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        if window.isKeyWindow, visibleRect.contains(pointer) || panCursor == .closedHand {
            (panCursor ?? .arrow).set()
        }
    }

    private func resetInput() {
        guard spaceHeld || pointerDrag != nil else { return }
        let route = pointerDrag?.route
        spaceHeld = false
        pointerDrag = nil
        if case let .tool(tool)? = route { cancelToolGesture(tool) }
        updatePanCursor()
    }

    private func cancelToolGesture(_ tool: any Tool) {
        tool.cancelGesture(toolContext)
        endToolGesture()
    }

    private func endToolGesture() {
        canvas.endGroup()
        toolState.finishGesture()
    }

    private func toolEvent(for event: NSEvent, at location: NSPoint) -> ToolEvent {
        let point = canvasPoint(for: location)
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
        context.setFillColor(Canvas.white)
        context.fill(rect)
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .none
        context.draw(pixels, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }
}
