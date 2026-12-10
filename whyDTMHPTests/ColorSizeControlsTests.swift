import AppKit
import XCTest
@testable import whyDTMHP

final class ColorSizeControlsTests: XCTestCase {
    @MainActor
    func testXSwapsPrimaryAndSecondary() throws {
        let state = ToolState()
        let canvas = CanvasView(canvas: Canvas(), toolState: state)
        state.primaryColor = .red
        state.secondaryColor = .blue

        canvas.keyDown(with: try keyEvent("X"))

        XCTAssertEqual(state.primaryColor, .blue)
        XCTAssertEqual(state.secondaryColor, .red)
    }

    @MainActor
    func testNonLatinInputSwapsColorsByPhysicalKey() throws {
        let state = ToolState()
        let canvas = CanvasView(canvas: Canvas(), toolState: state)
        state.primaryColor = .red
        state.secondaryColor = .blue

        // Korean 2-Set types "ㅌ" on the X key (kVK_ANSI_X).
        canvas.keyDown(with: try keyEvent("ㅌ", keyCode: 7))

        XCTAssertEqual(state.primaryColor, .blue)
        XCTAssertEqual(state.secondaryColor, .red)
    }

    @MainActor
    func testSizeShortcutsStepAndClampAtOneAndOneHundred() throws {
        let state = ToolState()
        let canvas = CanvasView(canvas: Canvas(), toolState: state)
        canvas.keyDown(with: try keyEvent("B"))
        let steps = [(1, "[", 1), (2, "[", 1), (99, "]", 100), (100, "]", 100)]

        for (initial, key, expected) in steps {
            state.size = initial
            canvas.keyDown(with: try keyEvent(key))
            XCTAssertEqual(state.size, expected, "\(initial) followed by \(key)")
        }
    }

    @MainActor
    func testPaletteHasSixteenDistinctDrawingColors() {
        XCTAssertEqual(Set(ColorPalette.entries.map(\.color)).count, 16)
        XCTAssertEqual(ColorPalette.entries.count, 16)
    }

    @MainActor
    func testPaletteRendersBothRowsAtMinimumWindowWidth() throws {
        let rect = NSRect(origin: .zero, size: CGSize(width: Chrome.minimumContentSize.width,
                                                     height: Chrome.statusBarHeight))
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        let status = StatusBar(state: ToolState())
        window.contentView = status
        status.layoutSubtreeIfNeeded()

        let bitmap = try XCTUnwrap(status.bitmapImageRepForCachingDisplay(in: status.bounds))
        status.cacheDisplay(in: status.bounds, to: bitmap)

        let palette = status.paletteSlot
        XCTAssertEqual(palette.subviews.count, 16)
        let xScale = CGFloat(bitmap.pixelsWide) / rect.width
        let yScale = CGFloat(bitmap.pixelsHigh) / rect.height
        var renderedColors = Set<[Int]>()
        for swatch in palette.subviews {
            XCTAssertTrue(palette.bounds.contains(swatch.frame), "Clipped swatch: \(swatch.frame)")
            let center = swatch.convert(NSPoint(x: swatch.bounds.midX, y: swatch.bounds.midY), to: status)
            let pixel = try XCTUnwrap(bitmap.colorAt(x: Int(center.x * xScale),
                                                     y: Int((rect.height - center.y) * yScale))?.usingColorSpace(.sRGB))
            renderedColors.insert([pixel.redComponent, pixel.greenComponent, pixel.blueComponent]
                .map { Int(($0 * 255).rounded()) })
            XCTAssertEqual(pixel.alphaComponent, 1)
        }
        XCTAssertEqual(renderedColors.count, 16)
    }

    @MainActor
    func testPaletteClickSetsPrimaryAndOptionClickSetsSecondary() throws {
        let state = ToolState()
        let status = StatusBar(state: state)
        let buttons = status.paletteSlot.subviews.compactMap { $0 as? PaletteButton }
        let red = try XCTUnwrap(buttons.first { $0.accessibilityLabel() == "Red" })
        let teal = try XCTUnwrap(buttons.first { $0.accessibilityLabel() == "Teal" })
        let secondary = state.secondaryColor

        red.performClick(nil)
        XCTAssertEqual(state.primaryColor, red.color)
        XCTAssertEqual(state.secondaryColor, secondary, "A plain click leaves the secondary color alone")

        status.currentModifierFlags = { [.option] }
        teal.performClick(nil)
        XCTAssertEqual(state.secondaryColor, teal.color)
        XCTAssertEqual(state.primaryColor, red.color, "Option-click leaves the primary color alone")
    }

    @MainActor
    func testEachColorWellActivatesThePanelAndEditsOnlyItsOwnColor() throws {
        let state = ToolState()
        let status = StatusBar(state: state)
        let wells = status.subviews.compactMap { $0 as? StatusColorWell }
        XCTAssertEqual(wells.count, 2)
        defer { wells.forEach { $0.deactivate() } }

        for (index, edited) in [NSColor.systemGreen, NSColor.systemPurple].enumerated() {
            let well = wells[index]
            let untouched = index == 0 ? state.secondaryColor : state.primaryColor
            XCTAssertTrue(well.accessibilityPerformPress())
            XCTAssertTrue(well.isActive, "Pressing the well hands it the shared color panel")
            XCTAssertFalse(wells[1 - index].isActive)

            // The color panel reports an edit by setting the active well's color and sending its action.
            well.color = edited
            XCTAssertTrue(well.sendAction(well.action, to: well.target))
            XCTAssertEqual(index == 0 ? state.primaryColor : state.secondaryColor, edited)
            XCTAssertEqual(index == 0 ? state.secondaryColor : state.primaryColor, untouched)
            well.deactivate()
        }
    }

    private func keyEvent(_ key: String, keyCode: UInt16 = 0) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                      timestamp: 0, windowNumber: 0, context: nil, characters: key,
                                      charactersIgnoringModifiers: key, isARepeat: false, keyCode: keyCode))
    }
}
