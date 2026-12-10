import CoreGraphics

struct CanvasViewport: Equatable {
    private(set) var scale: CGFloat = 1
    private(set) var origin: CGPoint = .zero
    /// Set by any zoom or pan; until then `place` keeps the bitmap centered in the view.
    private(set) var isNavigated = false

    private static let minimumScale: CGFloat = 0.125
    private static let maximumScale: CGFloat = 32
    private static let steps: [CGFloat] = [minimumScale, 0.25, 0.5, 1, 2, 4, 8, 16, maximumScale]

    var bitmapToView: CGAffineTransform {
        CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: origin.x, ty: origin.y)
    }

    func canvasPoint(for point: CGPoint) -> CGPoint {
        point.applying(bitmapToView.inverted())
    }

    mutating func pan(by delta: CGVector) {
        isNavigated = true
        origin.x += delta.dx
        origin.y += delta.dy
    }

    mutating func step(inward: Bool, around anchor: CGPoint) {
        isNavigated = true
        let next = inward
            ? Self.steps.first { $0 > scale }
            : Self.steps.last { $0 < scale }
        if let next { setScale(next, around: anchor) }
    }

    mutating func showActualSize(around anchor: CGPoint) {
        isNavigated = true
        setScale(1, around: anchor)
    }

    mutating func magnify(by amount: CGFloat, around anchor: CGPoint) {
        isNavigated = true
        let minimum = min(scale, Self.minimumScale)
        let next = max(minimum, min(Self.maximumScale, scale * (1 + amount)))
        setScale(next, around: anchor)
    }

    mutating func fit(_ bitmap: CGRect, in bounds: CGRect) {
        isNavigated = true
        center(bitmap, in: bounds, at: Self.fittingScale(of: bitmap, in: bounds))
    }

    /// Initial placement: 100% when the bitmap fits the view, otherwise fit, always centered.
    mutating func place(_ bitmap: CGRect, in bounds: CGRect) {
        guard !isNavigated else { return }
        center(bitmap, in: bounds, at: min(1, Self.fittingScale(of: bitmap, in: bounds)))
    }

    private static func fittingScale(of bitmap: CGRect, in bounds: CGRect) -> CGFloat {
        // Fit can go below the ordinary zoom limits for very large bitmaps.
        min(maximumScale, bounds.width / bitmap.width, bounds.height / bitmap.height)
    }

    private mutating func center(_ bitmap: CGRect, in bounds: CGRect, at next: CGFloat) {
        guard !bounds.isEmpty else { return }
        scale = next
        // Whole-point offsets keep 100% pixels on the backing grid.
        origin = CGPoint(x: (bounds.midX - bitmap.midX * scale).rounded(),
                         y: (bounds.midY - bitmap.midY * scale).rounded())
    }

    private mutating func setScale(_ next: CGFloat, around anchor: CGPoint) {
        guard next != scale else { return }
        let pixel = canvasPoint(for: anchor)
        scale = next
        origin = CGPoint(x: anchor.x - pixel.x * next, y: anchor.y - pixel.y * next)
    }
}
