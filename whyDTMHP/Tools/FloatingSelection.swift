import AppKit

struct FloatingSelection {
    struct Lift {
        let rect: CGRect
        let color: CGColor
    }

    let image: CGImage
    let lift: Lift?
    var origin: CGPoint

    var rect: CGRect {
        CGRect(x: origin.x, y: origin.y, width: CGFloat(image.width), height: CGFloat(image.height))
    }

    @MainActor
    func commit(to canvas: Canvas) {
        if lift?.rect == rect { return }
        let destination = rect.intersection(canvas.bounds)
        let dirty = lift.map { $0.rect.intersection(canvas.bounds).union(destination) } ?? destination
        canvas.edit(dirtyRect: dirty) { context in
            context.setBlendMode(.copy)
            if let lift {
                context.setFillColor(lift.color)
                context.fill(lift.rect)
            }
            drawPixels(in: context)
        }
    }

    @MainActor
    func drawPreview(in context: CGContext) {
        if let lift {
            context.setFillColor(Chrome.workspace.cgColor)
            context.fill(lift.rect)
            context.setFillColor(lift.color)
            context.fill(lift.rect)
        }
        context.setFillColor(Chrome.workspace.cgColor)
        context.fill(rect)
        drawPixels(in: context)
    }

    private func drawPixels(in context: CGContext) {
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }
}
