import AppKit

final class CanvasView: NSView {
    private let canvas: Canvas

    init(canvas: Canvas) {
        self.canvas = canvas
        super.init(frame: canvas.bounds)
        canvas.onInvalidate = { [weak self] rect in
            self?.setNeedsDisplay(rect)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("CanvasView requires a canvas")
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    /// Takes a view-local point and returns an unclamped, top-left bitmap point.
    func canvasPoint(for viewPoint: NSPoint) -> CGPoint {
        viewPoint // One point per pixel, with matching origins until zoom and pan.
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setFillColor(gray: 0.9, alpha: 1)
        context.fill(dirtyRect)

        let rect = dirtyRect.intersection(canvas.bounds).integral
        guard !rect.isEmpty, let pixels = canvas.image.cropping(to: rect) else { return }

        context.saveGState()
        context.clip(to: dirtyRect)
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .none
        context.draw(pixels, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }
}
