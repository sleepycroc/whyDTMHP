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
    func commit(to canvas: Canvas, actionName: String) {
        guard let lift else {
            canvas.editUndoably(dirtyRect: rect, name: actionName, drawCommit)
            return
        }
        if lift.rect == rect { return }
        canvas.withEditGroup(name: actionName) {
            canvas.edit(dirtyRect: lift.rect) { context in
                context.setBlendMode(.copy)
                context.setFillColor(lift.color)
                context.fill(lift.rect)
            }
            canvas.edit(dirtyRect: rect, drawCommit)
        }
    }

    private func drawCommit(_ context: CGContext) {
        context.setBlendMode(.copy)
        drawPixels(in: context)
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
