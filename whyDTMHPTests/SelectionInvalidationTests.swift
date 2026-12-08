import AppKit
import XCTest
@testable import whyDTMHP

final class SelectionInvalidationTests: XCTestCase {
    @MainActor
    func testMarqueeAnimationTickInvalidatesOnlyItsBorder() throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Reduce Motion disables the timer")
        let canvas = Canvas()
        let tool = RectangleSelectionTool()
        let state = ToolState(registry: ToolRegistry(tools: [tool]))
        let view = InvalidationSpy(canvas: canvas, toolState: state)
        let marquee = CGRect(x: 21, y: 31, width: 30, height: 20)
        let image = try XCTUnwrap(canvas.image.cropping(to: CGRect(origin: .zero, size: marquee.size)))
        view.toolContext.placeFloating(image: image, at: marquee.origin)
        view.invalidated.removeAll()
        let tick = expectation(description: "The next marquee animation tick requests display")
        view.onInvalidate = { tick.fulfill() }

        wait(for: [tick], timeout: 2)

        let interior = marquee.insetBy(dx: 1, dy: 1)
        XCTAssertEqual(view.invalidated.reduce(CGRect.null) { $0.union($1) }, marquee)
        XCTAssertFalse(view.invalidated.contains { $0.intersects(interior) })
    }
}

@MainActor
private final class InvalidationSpy: CanvasView {
    var invalidated: [CGRect] = []
    var onInvalidate: (() -> Void)?

    override var needsDisplay: Bool {
        get { super.needsDisplay }
        set {
            super.needsDisplay = newValue
            if newValue { record(bounds) }
        }
    }

    override func setNeedsDisplay(_ invalidRect: NSRect) {
        super.setNeedsDisplay(invalidRect)
        record(invalidRect)
    }

    private func record(_ rect: CGRect) {
        invalidated.append(rect)
        let notify = onInvalidate
        onInvalidate = nil
        notify?()
    }
}
