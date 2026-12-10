import AppKit
import XCTest
@testable import whyDTMHP

extension ChromeTests {
    @MainActor
    func testSheetDefaultButtonUsesTheAdaptiveMonochromeTint() throws {
        let alert = NSAlert()
        let button = alert.addMonochromeDefaultButton(withTitle: "OK")
        for (name, shade) in [(NSAppearance.Name.aqua, 0.70), (.darkAqua, 0.30)] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            appearance.performAsCurrentDrawingAppearance {
                guard let tint = button.bezelColor?.usingColorSpace(.sRGB) else {
                    XCTFail("The default button has no sRGB tint")
                    return
                }
                XCTAssertEqual(tint.redComponent, shade, accuracy: 0.01)
                XCTAssertEqual(tint.greenComponent, shade, accuracy: 0.01)
                XCTAssertEqual(tint.blueComponent, shade, accuracy: 0.01)
            }
        }
    }

    @MainActor
    func testDarkAppearanceInvertsChromeWithoutRecoloringCanvasOrSwatches() throws {
        let canvas = Canvas()
        let painted = CGRect(x: 10, y: 10, width: 12, height: 12)
        canvas.edit(dirtyRect: painted) {
            $0.setBlendMode(.copy)
            $0.setFillColor(red: 1, green: 0, blue: 0, alpha: 0.5)
            $0.fill(painted)
        }
        let state = ToolState()
        state.select(key: "r")
        let view = DocumentView(canvas: canvas, toolState: state)
        let sample = ToolEvent(point: CGPoint(x: painted.midX, y: painted.midY), modifierFlags: [], clickCount: 1)
        EyedropperTool().mouseDown(sample, view.canvasView.toolContext)
        view.frame.size.width += 20 // Expose the workspace beyond the bitmap.
        view.layoutSubtreeIfNeeded()

        let toolbar = try XCTUnwrap(view.subviews.compactMap { $0 as? ToolBar }.first)
        let status = try XCTUnwrap(view.subviews.compactMap { $0 as? StatusBar }.first)
        let selected = try XCTUnwrap(toolbar.subviews.compactMap { $0 as? ToolButton }.first { $0.state == .on })
        let options = try XCTUnwrap(toolbar.subviews.compactMap { $0 as? ShapeFillOptions }.first)
        let shapeFill = try XCTUnwrap(options.subviews.compactMap { $0 as? ShapeFillButton }.first { !$0.isInverted })
        let swatches = status.paletteSlot.subviews
        let wells = status.subviews.compactMap { $0 as? StatusColorWell }
        let primaryWell = try XCTUnwrap(wells.first { $0.accessibilityLabel() == "Primary color" })

        func snapshot(_ appearance: NSAppearance.Name) throws
            -> (chrome: [[Int]], art: [[Int]], swatches: [[Int]], primary: [Int]) {
            view.appearance = try XCTUnwrap(NSAppearance(named: appearance))
            let tools = try render(toolbar, rect: toolbar.bounds)
            let bar = try render(status, rect: status.bounds)
            let workspace = try render(view.canvasView, rect: CGRect(
                origin: view.canvasView.viewPoint(forCanvasPoint: CGPoint(x: 805, y: 0)), size: CGSize(width: 2, height: 2)
            ))
            let ink = try render(selected, rect: selected.bounds)
            let option = try render(shapeFill, rect: shapeFill.bounds)
            let swatch = try XCTUnwrap(swatches.first)
            let border = try render(swatch, rect: swatch.bounds)
            let well = try render(primaryWell, rect: primaryWell.bounds)
            let chrome = try [
                rgba(tools, x: 0, y: tools.pixelsHigh / 2),
                rgba(bar, x: 0, y: bar.pixelsHigh - 1), rgba(bar, x: 0, y: 0),
                rgba(workspace, x: 0, y: 0), rgba(ink, x: 0, y: 0),
                rgba(option, x: 0, y: 0), rgba(border, x: 0, y: 0), rgba(well, x: 0, y: 0),
            ]
            let art = try render(view.canvasView, rect: CGRect(
                origin: view.canvasView.viewPoint(forCanvasPoint: .zero), size: CGSize(width: 32, height: 32)
            ))
            let colors = try swatches.map {
                let bitmap = try render($0, rect: $0.bounds)
                return try rgba(bitmap, x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)
            }
            return (chrome, try [rgba(art, x: art.pixelsWide / 2, y: art.pixelsHigh / 2),
                                 rgba(art, x: 0, y: 0)], colors,
                    try rgba(well, x: well.pixelsWide / 2, y: well.pixelsHigh / 2))
        }

        let light = try snapshot(.aqua)
        let dark = try snapshot(.darkAqua)

        let lightShades = [255, 255, 179, 235, 0, 255, 0, 0]
        for (index, shade) in lightShades.enumerated() {
            for (pixel, expected) in [(light.chrome[index], shade), (dark.chrome[index], 255 - shade)] {
                XCTAssertEqual(pixel, [pixel[0], pixel[0], pixel[0], 255], "Chrome sample \(index) is monochrome")
                XCTAssertLessThanOrEqual(abs(pixel[0] - expected), 1, "Chrome sample \(index) has the expected shade")
            }
        }
        XCTAssertEqual(state.primaryColor.alphaComponent, 128.0 / 255, accuracy: 0.001)
        let red = light.art[0]
        XCTAssertTrue((100...180).contains(red[1]) && red[0] - red[1] > 80,
                      "Translucent red is visibly composited over white: \(red)")
        XCTAssertEqual(light.art[1], [255, 255, 255, 255])
        XCTAssertEqual(dark.art, light.art, "Translucent artwork keeps the same rendered color")
        XCTAssertEqual(Set(light.swatches).count, 16)
        XCTAssertEqual(dark.swatches, light.swatches, "Palette swatch colors do not change")
        XCTAssertEqual(dark.primary, light.primary, "The translucent picked well color does not change")
    }

    @MainActor
    func testTranslucentFloatingSelectionPreviewMatchesCommittedPixelsInBothAppearances() throws {
        let canvas = Canvas()
        let source = CGRect(x: 4, y: 4, width: 12, height: 12)
        canvas.edit(dirtyRect: source) {
            $0.setBlendMode(.copy)
            $0.setFillColor(red: 1, green: 0, blue: 0, alpha: 0.5)
            $0.fill(source)
        }
        let tool = RectangleSelectionTool()
        let state = ToolState(registry: ToolRegistry(tools: [tool]))
        state.secondaryColor = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 0.5)
        let view = CanvasView(canvas: canvas, toolState: state)
        let context = view.toolContext
        func event(_ x: CGFloat, _ y: CGFloat) -> ToolEvent {
            ToolEvent(point: CGPoint(x: x, y: y), modifierFlags: [], clickCount: 1)
        }
        tool.mouseDown(event(4, 4), context)
        tool.mouseUp(event(15, 15), context)
        tool.mouseDown(event(10, 10), context)
        tool.mouseUp(event(30, 10), context)

        func samples() throws -> [[Int]] {
            try [10, 30].map { x in
                let pixel = try render(view, rect: CGRect(x: x, y: 10, width: 1, height: 1))
                return try rgba(pixel, x: 0, y: 0)
            }
        }
        view.appearance = try XCTUnwrap(NSAppearance(named: .aqua))
        let light = try samples()
        view.appearance = try XCTUnwrap(NSAppearance(named: .darkAqua))
        let dark = try samples()
        XCTAssertEqual(dark, light, "Both the lifted area and the floating pixels keep their preview colors")
        XCTAssertGreaterThan(light[0][2] - light[0][0], 80, "The source shows the translucent blue replacement")
        XCTAssertGreaterThan(light[1][0] - light[1][1], 80, "The destination shows the translucent red selection")

        let escape = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53
        ))
        XCTAssertTrue(tool.keyDown(escape, context))
        // Committing the secondary color introduces RGBA8 quantization that the preview skips.
        for (committed, preview) in try zip(samples(), dark) {
            for (channel, expected) in zip(committed, preview) {
                XCTAssertLessThanOrEqual(abs(channel - expected), 1)
            }
        }
    }
}
