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
            $0.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            $0.fill(painted)
        }
        let state = ToolState()
        state.select(key: "r")
        let view = DocumentView(canvas: canvas, toolState: state)
        view.frame.size.width += 20 // Expose the workspace beyond the bitmap.
        view.layoutSubtreeIfNeeded()

        let toolbar = try XCTUnwrap(view.subviews.compactMap { $0 as? ToolBar }.first)
        let status = try XCTUnwrap(view.subviews.compactMap { $0 as? StatusBar }.first)
        let selected = try XCTUnwrap(toolbar.subviews.compactMap { $0 as? ToolButton }.first { $0.state == .on })
        let shapeFill = try XCTUnwrap(toolbar.subviews.compactMap { $0 as? ShapeFillButton }.first)
        let swatches = status.paletteSlot.subviews
        let wells = status.subviews.compactMap { $0 as? StatusColorWell }

        func snapshot(_ appearance: NSAppearance.Name) throws -> (chrome: [[Int]], drawing: [[Int]]) {
            view.appearance = try XCTUnwrap(NSAppearance(named: appearance))
            let tools = try render(toolbar, rect: toolbar.bounds)
            let bar = try render(status, rect: status.bounds)
            let workspace = try render(view.canvasView, rect: CGRect(x: 805, y: 0, width: 2, height: 2))
            let ink = try render(selected, rect: selected.bounds)
            let option = try render(shapeFill, rect: shapeFill.bounds)
            let swatch = try XCTUnwrap(swatches.first)
            let border = try render(swatch, rect: swatch.bounds)
            let chrome = try [
                rgba(tools, x: 0, y: tools.pixelsHigh / 2),
                rgba(bar, x: 0, y: bar.pixelsHigh - 1), rgba(bar, x: 0, y: 0),
                rgba(workspace, x: 0, y: 0), rgba(ink, x: 0, y: 0),
                rgba(option, x: 0, y: 0), rgba(border, x: 0, y: 0),
            ]
            let art = try render(view.canvasView, rect: CGRect(x: 0, y: 0, width: 32, height: 32))
            let colors = try (swatches + wells).map {
                let bitmap = try render($0, rect: $0.bounds)
                return try rgba(bitmap, x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)
            }
            return (chrome, try [rgba(art, x: art.pixelsWide / 2, y: art.pixelsHigh / 2),
                                 rgba(art, x: 0, y: 0)] + colors)
        }

        let light = try snapshot(.aqua)
        let dark = try snapshot(.darkAqua)

        let lightShades = [255, 255, 179, 235, 0, 255, 0]
        for (index, shade) in lightShades.enumerated() {
            for (pixel, expected) in [(light.chrome[index], shade), (dark.chrome[index], 255 - shade)] {
                XCTAssertEqual(pixel, [pixel[0], pixel[0], pixel[0], 255], "Chrome sample \(index) is monochrome")
                XCTAssertLessThanOrEqual(abs(pixel[0] - expected), 1, "Chrome sample \(index) has the expected shade")
            }
        }
        let red = light.drawing[0]
        XCTAssertGreaterThan(red[0] - max(red[1], red[2]), 150, "The painted patch visibly renders red")
        XCTAssertEqual(light.drawing[1], [255, 255, 255, 255])
        XCTAssertEqual(Set(light.drawing.dropFirst(2).prefix(16)).count, 16)
        XCTAssertEqual(dark.drawing, light.drawing, "Artwork, palette and color wells keep their drawing colors")
    }
}
