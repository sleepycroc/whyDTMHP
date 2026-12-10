import AppKit
import XCTest
@testable import whyDTMHP

final class SelectionInvalidationTests: XCTestCase {
    @MainActor
    func testMarqueeAnimationTickInvalidatesOnlyTheZoomedAndPannedBorder() throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Reduce Motion disables the timer")
        let canvas = Canvas()
        try canvas.resize(to: CGSize(width: 200, height: 160), anchor: .topLeft, fill: Canvas.white)
        let tool = RectangleSelectionTool()
        let state = ToolState(registry: ToolRegistry(tools: [tool]))
        let view = InvalidationSpy(canvas: canvas, toolState: state)
        view.setFrameSize(NSSize(width: 200, height: 160))
        let zoom = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.command], timestamp: 0, windowNumber: 0,
            context: nil, characters: "=", charactersIgnoringModifiers: "=", isARepeat: false, keyCode: 0
        ))
        XCTAssertTrue(view.performKeyEquivalent(with: zoom))
        let scroll = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel,
                                           wheelCount: 2, wheel1: 20, wheel2: -10, wheel3: 0))
        view.scrollWheel(with: try XCTUnwrap(NSEvent(cgEvent: scroll)))
        let marquee = CGRect(x: 70, y: 60, width: 30, height: 20)
        let projected = CGRect(x: 30, y: 20, width: 60, height: 40)
        let image = try XCTUnwrap(canvas.image.cropping(to: CGRect(origin: .zero, size: marquee.size)))
        view.toolContext.placeFloating(image: image, at: marquee.origin)
        view.invalidated.removeAll()
        let tick = expectation(description: "The next marquee animation tick requests display")
        view.onInvalidate = { tick.fulfill() }

        wait(for: [tick], timeout: 2)

        let interior = projected.insetBy(dx: 2, dy: 2)
        XCTAssertEqual(view.invalidated.reduce(CGRect.null) { $0.union($1) }, projected)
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
