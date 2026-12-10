import AppKit
import XCTest
@testable import whyDTMHP

final class SizeControlTests: XCTestCase {
    @MainActor
    func testSliderFieldAndBracketsAgreeWithTheBrushStroke() throws {
        let fixture = try Fixture()
        defer { fixture.document.close() }
        let control = fixture.control
        try fixture.press("b")

        for _ in 0..<3 { try fixture.press("]") }
        XCTAssertEqual(fixture.state.size, 4)
        XCTAssertEqual([control.slider.integerValue, control.field.integerValue], [4, 4])
        XCTAssertEqual(control.unitLabel.stringValue, "px")

        // Slider tracking ignores synthesized drags; each drag step sets the value and sends the action.
        let slider = control.slider
        slider.doubleValue = 41.6
        XCTAssertTrue(slider.sendAction(slider.action, to: slider.target))
        let moved = fixture.state.size
        XCTAssertEqual(moved, 42)
        XCTAssertGreaterThan(moved, 4, "The slider changes the brush size")
        XCTAssertEqual([slider.integerValue, control.field.integerValue], [moved, moved])
        XCTAssertEqual(try fixture.dotWidth(at: CGPoint(x: 200, y: 200)), moved, accuracy: 2)

        XCTAssertTrue(fixture.window.makeFirstResponder(control.field))
        try XCTUnwrap(control.field.currentEditor()).selectAll(nil)
        try fixture.type("30")
        try fixture.press("\r", keyCode: 36)
        XCTAssertEqual(fixture.state.size, 30)
        XCTAssertEqual(slider.integerValue, 30)
        XCTAssertTrue(fixture.window.firstResponder === fixture.view.canvasView, "Return hands focus to the canvas")
        XCTAssertEqual(try fixture.dotWidth(at: CGPoint(x: 400, y: 400)), 30, accuracy: 2)

        XCTAssertTrue(fixture.window.makeFirstResponder(control.field))
        try XCTUnwrap(control.field.currentEditor()).selectAll(nil)
        try fixture.type("500")
        try fixture.press("\r", keyCode: 36)
        XCTAssertEqual(fixture.state.size, 100)
        XCTAssertEqual(control.field.stringValue, "100", "Out-of-range input shows the clamped value")
    }

    @MainActor
    func testEachToolAdjustsItsOwnSizeOrNone() throws {
        let fixture = try Fixture()
        defer { fixture.document.close() }
        let control = fixture.control
        let pixelTools: Set<Character> = ["b", "e", "l", "r", "o"]
        let sizeless: Set<Character> = ["p", "g", "i", "m"]

        for key in "pbelrogimt" {
            try fixture.press(String(key))
            let (size, textSize) = (fixture.state.size, fixture.state.textSize)
            try fixture.press("]")
            let label = "Tool \(key)"
            if pixelTools.contains(key) {
                XCTAssertEqual(fixture.state.size, size + 1, label)
                XCTAssertEqual(fixture.state.textSize, textSize, label)
                XCTAssertEqual(control.unitLabel.stringValue, "px", label)
                XCTAssertEqual(control.field.integerValue, fixture.state.size, label)
            } else if sizeless.contains(key) {
                XCTAssertEqual([fixture.state.size, fixture.state.textSize], [size, textSize], label)
                XCTAssertFalse(fixture.state.canAdjustSize, label)
                XCTAssertFalse(control.slider.isEnabled, label)
                XCTAssertFalse(control.field.isEnabled, label)
                XCTAssertEqual(control.field.stringValue, "", label)
                continue
            } else {
                XCTAssertEqual(fixture.state.textSize, textSize + 2, label)
                XCTAssertEqual(fixture.state.size, size, label)
                XCTAssertEqual(control.unitLabel.stringValue, "pt", label)
                XCTAssertEqual(control.field.integerValue, fixture.state.textSize, label)
            }
            XCTAssertTrue(fixture.state.canAdjustSize, label)
            XCTAssertTrue(control.slider.isEnabled && control.field.isEnabled, label)
            XCTAssertEqual(control.slider.integerValue, control.field.integerValue, label)
        }

        XCTAssertEqual(fixture.state.textSize, 14, "Text starts at 12 pt and steps by 2 pt")
        fixture.state.textSize = 95
        try fixture.press("]")
        try fixture.press("]")
        XCTAssertEqual(fixture.state.textSize, 96)
        fixture.state.textSize = 9
        try fixture.press("[")
        try fixture.press("[")
        XCTAssertEqual(fixture.state.textSize, 8)
        XCTAssertEqual(control.slider.maxValue, 96)
    }

    @MainActor
    func testBrushOutlineFollowsPointerAtOneAndTwoTimesZoom() throws {
        let fixture = try Fixture()
        defer { fixture.document.close() }
        let canvasView = fixture.view.canvasView
        let pointer = CGPoint(x: 60, y: 50)
        let probe = NSRect(x: 30, y: 20, width: 60, height: 60)
        try fixture.press("b")
        fixture.state.size = 10

        canvasView.mouseMoved(with: try fixture.mouse(.mouseMoved, at: canvasView.convert(pointer, to: nil)))
        try assertRect(try fixture.ink(in: probe), equals: CGRect(x: 55, y: 45, width: 10, height: 10))

        try fixture.press("]")
        try assertRect(try fixture.ink(in: probe), equals: CGRect(x: 54.5, y: 44.5, width: 11, height: 11))
        try fixture.press("[")

        let zoomIn = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.command], timestamp: 0,
            windowNumber: fixture.window.windowNumber, context: nil, characters: "=",
            charactersIgnoringModifiers: "=", isARepeat: false, keyCode: 24
        ))
        XCTAssertTrue(canvasView.performKeyEquivalent(with: zoomIn))
        canvasView.mouseMoved(with: try fixture.mouse(.mouseMoved, at: canvasView.convert(pointer, to: nil)))
        try assertRect(try fixture.ink(in: probe), equals: CGRect(x: 50, y: 40, width: 20, height: 20))

        try fixture.press(" ", keyCode: 49)
        XCTAssertNil(try fixture.ink(in: probe), "Hidden while Space pans")
        canvasView.keyUp(with: try fixture.keyEvent(" ", keyCode: 49, type: .keyUp))
        XCTAssertNotNil(try fixture.ink(in: probe))

        canvasView.mouseExited(with: try fixture.mouse(.mouseMoved, at: canvasView.convert(pointer, to: nil)))
        XCTAssertNil(try fixture.ink(in: probe), "Hidden outside the canvas")

        canvasView.mouseMoved(with: try fixture.mouse(.mouseMoved, at: canvasView.convert(pointer, to: nil)))
        try fixture.press("p")
        XCTAssertNil(try fixture.ink(in: probe), "Pencil has no outline")
    }

    @MainActor
    func testOpenTextDraftResizesAsSoonAsTheStatusControlChangesTextSize() throws {
        let fixture = try Fixture()
        defer { fixture.document.close() }
        let canvasView = fixture.view.canvasView
        // Give the canvas its own layer so its pending redraw is observable; AppKit forwards dirty rects there.
        canvasView.wantsLayer = true
        let layer = try XCTUnwrap(canvasView.layer)
        let probe = NSRect(x: 20, y: 20, width: 300, height: 120)
        try fixture.press("t")
        let location = canvasView.convert(CGPoint(x: 40, y: 40), to: nil)
        canvasView.mouseDown(with: try fixture.mouse(.leftMouseDown, at: location))
        canvasView.mouseUp(with: try fixture.mouse(.leftMouseUp, at: location))
        try fixture.type("Hello")
        // A display pass, as the run loop runs one; afterwards the canvas has nothing left to redraw.
        layer.displayIfNeeded()
        XCTAssertFalse(layer.needsDisplay())
        let small = try XCTUnwrap(try fixture.ink(in: probe))

        let slider = fixture.control.slider
        slider.doubleValue = 40
        XCTAssertTrue(slider.sendAction(slider.action, to: slider.target))

        XCTAssertEqual(fixture.state.textSize, 40)
        XCTAssertTrue(layer.needsDisplay(), "The next display pass redraws the draft without a keystroke")
        let large = try XCTUnwrap(try fixture.ink(in: probe))
        XCTAssertGreaterThan(large.height, small.height * 2, "Small: \(small), large: \(large)")
        XCTAssertEqual(fixture.state.currentTool?.capturesKeyboard, true, "The draft stays open")
        XCTAssertTrue(fixture.window.firstResponder === canvasView, "Typing still goes to the draft")
    }

    @MainActor
    func testSizeControlDrawsOnlyGraysInBothAppearances() throws {
        let fixture = try Fixture()
        defer { fixture.document.close() }
        let status = try XCTUnwrap(fixture.view.subviews.compactMap { $0 as? StatusBar }.first)
        for key in ["b", "p"] {
            try fixture.press(key)
            for name in [NSAppearance.Name.aqua, .darkAqua] {
                fixture.view.appearance = try XCTUnwrap(NSAppearance(named: name))
                let bitmap = try XCTUnwrap(status.bitmapImageRepForCachingDisplay(in: fixture.control.frame))
                status.cacheDisplay(in: fixture.control.frame, to: bitmap)
                var shades = Set<Int>()
                for y in 0..<bitmap.pixelsHigh {
                    for x in 0..<bitmap.pixelsWide {
                        let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                        let rgb = [pixel.redComponent, pixel.greenComponent, pixel.blueComponent]
                            .map { Int(($0 * 255).rounded()) }
                        XCTAssertLessThanOrEqual(rgb.max()! - rgb.min()!, 2, "Tool \(key) \(name.rawValue) at \(x),\(y)")
                        shades.insert(rgb[0])
                    }
                }
                XCTAssertGreaterThan(shades.count, 1, "Tool \(key) \(name.rawValue) draws the control")
            }
        }
    }

    @MainActor
    private func assertRect(_ actual: CGRect?, equals expected: CGRect,
                            file: StaticString = #filePath, line: UInt = #line) throws {
        let actual = try XCTUnwrap(actual, "No outline drawn", file: file, line: line)
        for (value, target) in zip([actual.minX, actual.minY, actual.maxX, actual.maxY],
                                   [expected.minX, expected.minY, expected.maxX, expected.maxY]) {
            XCTAssertEqual(value, target, accuracy: 1, "Outline \(actual), expected \(expected)", file: file, line: line)
        }
    }
}

@MainActor
private struct Fixture {
    let document = DrawingDocument()
    let window: NSWindow
    let view: DocumentView
    let control: SizeControl
    var state: ToolState { document.toolState }

    init() throws {
        document.makeWindowControllers()
        window = try XCTUnwrap(document.windowControllers.first?.window)
        view = try XCTUnwrap(window.contentView as? DocumentView)
        view.appearance = NSAppearance(named: .aqua)
        view.layoutSubtreeIfNeeded()
        control = try XCTUnwrap(view.subviews.compactMap { $0 as? StatusBar }.first).sizeControl
        XCTAssertTrue(window.makeFirstResponder(view.canvasView))
    }

    func keyEvent(_ key: String, keyCode: UInt16 = 0, type: NSEvent.EventType = .keyDown) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: keyCode
        ))
    }

    func press(_ key: String, keyCode: UInt16 = 0) throws {
        window.sendEvent(try keyEvent(key, keyCode: keyCode))
    }

    func type(_ text: String) throws {
        for character in text { try press(String(character)) }
    }

    func mouse(_ type: NSEvent.EventType, at windowPoint: NSPoint) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: windowPoint, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }

    /// Clicks at a bitmap point (the viewport starts at 1x) and measures the painted row through it.
    func dotWidth(at point: CGPoint) throws -> Int {
        let location = view.canvasView.convert(point, to: nil)
        view.canvasView.mouseDown(with: try mouse(.leftMouseDown, at: location))
        view.canvasView.mouseUp(with: try mouse(.leftMouseUp, at: location))
        let bitmap = NSBitmapImageRep(cgImage: document.canvas.image)
        return try (Int(point.x) - 60...Int(point.x) + 60).filter { x in
            try XCTUnwrap(bitmap.colorAt(x: x, y: Int(point.y))?.usingColorSpace(.sRGB)).redComponent < 0.5
        }.count
    }

    func render(_ rect: NSRect) throws -> NSBitmapImageRep {
        let bitmap = try XCTUnwrap(view.canvasView.bitmapImageRepForCachingDisplay(in: rect))
        view.canvasView.cacheDisplay(in: rect, to: bitmap)
        return bitmap
    }

    /// Bounds, in canvas-view points, of dark pixels rendered inside `rect`.
    func ink(in rect: NSRect) throws -> CGRect? {
        try darkBounds(in: rect, from: render(rect))
    }

    private func darkBounds(in rect: NSRect, from bitmap: NSBitmapImageRep) throws -> CGRect? {
        let scale = CGFloat(bitmap.pixelsWide) / rect.width
        var bounds: CGRect?
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide
            where try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)).redComponent < 0.5 {
                let pixel = CGRect(x: rect.minX + CGFloat(x) / scale, y: rect.minY + CGFloat(y) / scale,
                                   width: 1 / scale, height: 1 / scale)
                bounds = bounds?.union(pixel) ?? pixel
            }
        }
        return bounds
    }
}
