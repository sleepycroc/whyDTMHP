import AppKit

final class BucketTool: Tool {
    let key: Character = "g"
    let symbolName = "drop"
    let name = "Bucket Fill"

    func mouseDown(_ event: ToolEvent, _ context: ToolContext) {
        let canvas = context.canvas
        guard canvas.bounds.contains(event.point), let pixels = CanvasPixels(canvas.image) else { return }
        let x = Int(event.point.x)
        let y = Int(event.point.y)
        let target = pixels[x, y]
        let color = context.state.primaryColor.cgColor
        guard let replacement = pixels.pixel(for: color), replacement != target else { return }

        let runs = matchingRuns(in: pixels, from: (x, y), target: target)
        let dirtyRect = runs.reduce(CGRect.null) { $0.union($1) }
        canvas.edit(dirtyRect: dirtyRect) { drawing in
            drawing.setBlendMode(.copy)
            drawing.setFillColor(color)
            for run in runs { drawing.fill(run) }
        }
    }

    func mouseDragged(_ event: ToolEvent, _ context: ToolContext) {}
    func mouseUp(_ event: ToolEvent, _ context: ToolContext) {}

    private func matchingRuns(in pixels: CanvasPixels, from seed: (x: Int, y: Int),
                              target: CanvasPixels.Pixel) -> [CGRect] {
        let width = pixels.width
        let height = pixels.height
        var visited = Array(repeating: false, count: width * height)
        var runs: [CGRect] = []

        func matches(_ x: Int, _ y: Int) -> Bool {
            !visited[y * width + x] && pixels[x, y] == target
        }

        func enqueueRun(at x: Int, row y: Int) -> Int {
            var left = x
            while left > 0 && matches(left - 1, y) { left -= 1 }
            var end = x + 1
            while end < width && matches(end, y) { end += 1 }
            // Mark on discovery so a run shared by multiple neighbors is queued only once.
            for column in left..<end { visited[y * width + column] = true }
            runs.append(CGRect(x: left, y: y, width: end - left, height: 1))
            return end
        }

        _ = enqueueRun(at: seed.x, row: seed.y)
        var next = 0
        while next < runs.count {
            let run = runs[next]
            next += 1
            let row = Int(run.minY)
            for neighbor in [row - 1, row + 1] where neighbor >= 0 && neighbor < height {
                var column = Int(run.minX)
                while column < Int(run.maxX) {
                    column = matches(column, neighbor) ? enqueueRun(at: column, row: neighbor) : column + 1
                }
            }
        }
        return runs
    }
}
