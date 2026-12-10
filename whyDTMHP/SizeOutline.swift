import CoreGraphics

enum SizeOutline {
    /// Smallest ring drawn, in view points, so a 1 px brush stays findable.
    static let minimumDiameter: CGFloat = 4

    static func rect(around center: CGPoint, size: Int, scale: CGFloat) -> CGRect {
        let diameter = max(CGFloat(size) * scale, minimumDiameter)
        return CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
    }

    /// A black ring with a white ring inside it, so one of them contrasts with any paint.
    static func draw(in rect: CGRect, context: CGContext, pixel: CGFloat) {
        context.saveGState()
        defer { context.restoreGState() }
        context.setLineWidth(pixel)
        context.setStrokeColor(CGColor(gray: 0, alpha: 1))
        context.strokeEllipse(in: rect.insetBy(dx: pixel / 2, dy: pixel / 2))
        context.setStrokeColor(CGColor(gray: 1, alpha: 1))
        context.strokeEllipse(in: rect.insetBy(dx: pixel * 1.5, dy: pixel * 1.5))
    }
}
