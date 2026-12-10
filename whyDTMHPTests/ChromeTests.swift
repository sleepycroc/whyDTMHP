import AppKit
import XCTest
@testable import whyDTMHP

@MainActor
private final class UpArrowProbe: Tool {
    let key: Character = "u"
    let symbolName = "arrow.up"
    func mouseDown(_ event: ToolEvent, _ context: ToolContext) {}
    func mouseDragged(_ event: ToolEvent, _ context: ToolContext) {}
    func mouseUp(_ event: ToolEvent, _ context: ToolContext) {}
}

final class ChromeTests: XCTestCase {
    @MainActor
    func testSelectedButtonReportsAndRendersInversion() throws {
        let state = ToolState(registry: ToolRegistry(tools: [StrokeProbe(key: "p"), StrokeProbe(key: "b")]))
        let canvas = CanvasView(canvas: Canvas(), toolState: state)
        let toolbar = ToolBar(context: canvas.toolContext)
        toolbar.appearance = NSAppearance(named: .aqua)
        toolbar.frame.size = NSSize(width: 36, height: 100)
        toolbar.layoutSubtreeIfNeeded()
        let buttons = toolbar.subviews.compactMap { $0 as? ToolButton }
        let inactive = try XCTUnwrap(buttons.first(where: { $0.tool.key == "p" }))
        let selected = try XCTUnwrap(buttons.first(where: { $0.tool.key == "b" }))

        selected.performClick(nil)

        XCTAssertEqual([inactive.state, selected.state], [.off, .on])
        let normal = try render(inactive, rect: inactive.bounds)
        let inverted = try render(selected, rect: selected.bounds)
        XCTAssertEqual(try rgba(normal, x: 2, y: 2), [255, 255, 255, 255])
        XCTAssertEqual(try rgba(inverted, x: 2, y: 2), [0, 0, 0, 255])
        let normalValues = try redValues(in: normal)
        let invertedValues = try redValues(in: inverted)
        let normalMinimum = try XCTUnwrap(normalValues.min())
        let invertedMaximum = try XCTUnwrap(invertedValues.max())
        let inkEvidence = "inactive=\(normal.pixelsWide)x\(normal.pixelsHigh), min=\(normalMinimum), "
            + "nonwhite=\(normalValues.filter { $0 != 255 }.count); selected max=\(invertedMaximum), "
            + "nonblack=\(invertedValues.filter { $0 != 0 }.count)"
        // Antialiasing may leave no fully opaque stroke pixels at 1×.
        let minimumContrast = 128
        XCTAssertGreaterThanOrEqual(255 - normalMinimum, minimumContrast, "The inactive symbol is dark. \(inkEvidence)")
        XCTAssertGreaterThanOrEqual(invertedMaximum, minimumContrast, "The selected symbol is light. \(inkEvidence)")
    }

    @MainActor
    func testShapeOptionsKeepEveryToolAndTheDividerVisible() throws {
        let state = ToolState()
        let toolbar = ToolBar(context: CanvasView(canvas: Canvas(), toolState: state).toolContext)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: Chrome.toolBarWidth, height: 420),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = toolbar

        XCTAssertTrue(state.select(key: "r"))
        toolbar.layoutSubtreeIfNeeded()

        XCTAssertTrue(toolbar.subviews.contains { $0 is ShapeFillOptions })
        let bitmap = try render(toolbar, rect: toolbar.bounds)
        let scale = CGFloat(bitmap.pixelsWide) / toolbar.bounds.width
        let buttons = toolbar.subviews.compactMap { $0 as? ToolButton }
        XCTAssertEqual(buttons.count, 10)
        for button in buttons {
            // The toolbar is flipped, so view y maps directly onto bitmap rows.
            let pixels = NSRect(x: button.frame.minX * scale, y: button.frame.minY * scale,
                                width: button.frame.width * scale, height: button.frame.height * scale)
            let reds = try (Int(pixels.minY)..<Int(pixels.maxY)).flatMap { y in
                try (Int(pixels.minX)..<Int(pixels.maxX)).map { x in try rgba(bitmap, x: x, y: y)[0] }
            }
            let background = try rgba(bitmap, x: Int(pixels.minX) + 1, y: Int(pixels.minY) + 1)
            if button.isInverted {
                XCTAssertEqual(background, [0, 0, 0, 255], "Tool \(button.tool.key) is inverted")
                XCTAssertGreaterThanOrEqual(try XCTUnwrap(reds.max()), 128, "Tool \(button.tool.key) glyph is drawn")
            } else {
                XCTAssertEqual(background, [255, 255, 255, 255], "Tool \(button.tool.key) background")
                XCTAssertLessThanOrEqual(try XCTUnwrap(reds.min()), 127, "Tool \(button.tool.key) glyph is drawn")
            }
        }
        XCTAssertEqual(buttons.filter(\.isInverted).map(\.tool.key), ["r"])
        let divider = try rgba(bitmap, x: bitmap.pixelsWide - 1, y: bitmap.pixelsHigh / 2)
        XCTAssertTrue((150...210).contains(divider[0]), "The divider is drawn: \(divider)")
    }

    @MainActor
    func testToolSymbolsRenderUpright() throws {
        let button = ToolButton(tool: UpArrowProbe())
        button.appearance = NSAppearance(named: .aqua)
        button.frame = NSRect(x: 0, y: 0, width: 32, height: 32)
        let bitmap = try XCTUnwrap(button.bitmapImageRepForCachingDisplay(in: button.bounds))
        button.cacheDisplay(in: button.bounds, to: bitmap)
        // Row 0 of the bitmap is the top of the button. An upright up-arrow is widest at its head.
        let inkPerRow = (0..<bitmap.pixelsHigh).map { y in
            (0..<bitmap.pixelsWide).filter { x in (bitmap.colorAt(x: x, y: y)?.redComponent ?? 1) < 0.5 }.count
        }
        let widest = try XCTUnwrap(inkPerRow.indices.max { inkPerRow[$0] < inkPerRow[$1] })
        XCTAssertGreaterThan(inkPerRow[widest], 0, "The symbol rendered no ink")
        XCTAssertLessThan(widest, bitmap.pixelsHigh / 2, "The arrowhead must be in the top half: \(inkPerRow)")
    }

    @MainActor
    func testStatusRendersBothColorsAndTracksSizeChanges() throws {
        let state = ToolState()
        state.primaryColor = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        state.secondaryColor = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
        state.select(key: "b")
        let status = StatusBar(state: state)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: Chrome.minimumContentSize.width, height: 28),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = status
        status.layoutSubtreeIfNeeded()
        let sizeRect = status.sizeControl.frame
        let sizeOne = try render(status, rect: sizeRect)

        state.size = 48

        let red = try sample(status, x: 17, y: 14)
        let blue = try sample(status, x: 41, y: 14)
        XCTAssertGreaterThan(red[0] - max(red[1], red[2]), 150)
        XCTAssertGreaterThan(blue[2] - max(blue[0], blue[1]), 150)
        let size48 = try render(status, rect: sizeRect)
        XCTAssertNotEqual(sizeOne.tiffRepresentation, size48.tiffRepresentation)
    }

    @MainActor
    func testAllTenToolsAndOptionsAreVisibleAtMinimumWindowSize() throws {
        let document = DrawingDocument()
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowControllers.first?.window)
        let tools = "pbelrogimt".map(StrokeProbe.init)
        let options = NSView(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
        let lastTool = try XCTUnwrap(tools.last)
        lastTool.options = options
        let state = ToolState(registry: ToolRegistry(tools: tools))
        state.select(key: lastTool.key)
        let view = DocumentView(canvas: document.canvas, toolState: state)
        window.contentView = view

        window.setContentSize(window.contentMinSize)
        view.layoutSubtreeIfNeeded()

        let toolbar = try XCTUnwrap(view.subviews.compactMap { $0 as? ToolBar }.first)
        let buttons = toolbar.subviews.compactMap { $0 as? ToolButton }
        XCTAssertEqual(buttons.count, 10)
        for button in buttons {
            XCTAssertFalse(button.frame.isEmpty)
            XCTAssertTrue(toolbar.visibleRect.contains(button.frame), "Tool \(button.tool.key) is clipped")
        }
        XCTAssertTrue(options.superview === toolbar)
        XCTAssertFalse(options.frame.isEmpty)
        XCTAssertTrue(toolbar.visibleRect.contains(options.frame), "Tool options are clipped")
    }

    @MainActor
    func testResizedWindowFillsWorkspaceWithoutResizingBitmap() throws {
        let document = DrawingDocument()
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowControllers.first?.window)
        let view = try XCTUnwrap(window.contentView as? DocumentView)
        view.appearance = NSAppearance(named: .aqua)

        window.setContentSize(NSSize(width: 936, height: 728))
        view.layoutSubtreeIfNeeded()

        XCTAssertEqual(view.canvasView.frame, NSRect(x: 36, y: 28, width: 900, height: 700))
        XCTAssertEqual(document.canvas.bounds.size, CGSize(width: 800, height: 600))
        let toolBar = try XCTUnwrap(view.subviews.compactMap { $0 as? ToolBar }.first)
        let statusBar = try XCTUnwrap(view.subviews.compactMap { $0 as? StatusBar }.first)
        XCTAssertEqual(toolBar.frame, NSRect(x: 0, y: 28, width: 36, height: 700))
        XCTAssertEqual(statusBar.frame, NSRect(x: 0, y: 0, width: 936, height: 28))
        func sampleBitmap(x: CGFloat, y: CGFloat) throws -> [Int] {
            let point = view.canvasView.viewPoint(forCanvasPoint: CGPoint(x: x, y: y))
            return try sample(view.canvasView, x: Int(point.x), y: Int(point.y))
        }
        let workspace = try sampleBitmap(x: 830, y: 30)
        XCTAssertTrue((225...250).contains(workspace[0]), "Past the bitmap is light gray: \(workspace)")
        XCTAssertEqual(workspace, [workspace[0], workspace[0], workspace[0], 255])
        XCTAssertEqual(try sampleBitmap(x: 100, y: 630), workspace)
        XCTAssertEqual(try sampleBitmap(x: 100, y: 30), [255, 255, 255, 255])
        // Exactly one backing row/column, including on Retina.
        let statusPixels = try render(statusBar, rect: statusBar.bounds)
        let toolbarPixels = try render(toolBar, rect: toolBar.bounds)
        let horizontal = try rgba(statusPixels, x: statusPixels.pixelsWide / 2, y: 0)
        let vertical = try rgba(toolbarPixels, x: toolbarPixels.pixelsWide - 1, y: toolbarPixels.pixelsHigh / 2)
        XCTAssertTrue((150...210).contains(horizontal[0]), "Status separator: \(horizontal)")
        XCTAssertEqual(vertical, horizontal)
        XCTAssertEqual(try rgba(statusPixels, x: statusPixels.pixelsWide / 2, y: 1), [255, 255, 255, 255])
        XCTAssertEqual(try rgba(toolbarPixels, x: toolbarPixels.pixelsWide - 2, y: toolbarPixels.pixelsHigh / 2),
                       [255, 255, 255, 255])
        let composed = try render(view, rect: view.bounds)
        XCTAssertEqual(try rgba(composed, x: toolbarPixels.pixelsWide - 1, y: composed.pixelsHigh / 2), vertical,
                       "The divider stays visible next to the canvas in the composed window")
    }

    @MainActor
    func testFlatChromeAllowsSelectedToolAndPaletteColors() throws {
        let state = ToolState(registry: ToolRegistry(tools: [StrokeProbe(key: "p")]))
        let view = DocumentView(canvas: Canvas(), toolState: state)
        view.appearance = NSAppearance(named: .aqua)
        view.layoutSubtreeIfNeeded()
        let toolbar = try XCTUnwrap(view.subviews.compactMap { $0 as? ToolBar }.first)
        let status = try XCTUnwrap(view.subviews.compactMap { $0 as? StatusBar }.first)
        let button = try XCTUnwrap(toolbar.subviews.compactMap { $0 as? ToolButton }.first)
        XCTAssertEqual(button.state, .on)
        let swatch = PaletteSwatch(frame: NSRect(x: 4, y: 7, width: 14, height: 14))
        status.paletteSlot.addSubview(swatch)
        let point = swatch.convert(NSPoint(x: 7, y: 7), to: status)
        let color = try sample(status, x: Int(point.x), y: Int(point.y))
        XCTAssertGreaterThan(color[0] - max(color[1], color[2]), 150)
        // Skip the divider and the actual tool and options views, not the gutters around them.
        var toolbarSurface = toolbar.bounds
        toolbarSurface.size.width -= Chrome.pixel(in: toolbar).width
        try assertFlatSurface(toolbar, in: toolbarSurface, excluding: toolbar.subviews.map(\.frame))

        // The left side paints current colors and text; the reserved slot may host drawing colors.
        let statusSurface = NSRect(x: Chrome.paletteStart, y: 0,
                                   width: status.bounds.width - Chrome.paletteStart,
                                   height: status.bounds.height - Chrome.pixel(in: status).height)
        try assertFlatSurface(status, in: statusSurface, excluding: [status.paletteSlot.frame])
    }

    @MainActor
    func render(_ view: NSView, rect: NSRect) throws -> NSBitmapImageRep {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: rect))
        view.cacheDisplay(in: rect, to: bitmap)
        return bitmap
    }

    @MainActor
    private func sample(_ view: NSView, x: Int, y: Int) throws -> [Int] {
        let bitmap = try render(view, rect: NSRect(x: x, y: y, width: 1, height: 1))
        return try rgba(bitmap, x: 0, y: 0)
    }

    func rgba(_ bitmap: NSBitmapImageRep, x: Int, y: Int) throws -> [Int] {
        let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        return [pixel.redComponent, pixel.greenComponent, pixel.blueComponent, pixel.alphaComponent]
            .map { Int(($0 * 255).rounded()) }
    }

    @MainActor
    private func assertFlatSurface(_ view: NSView, in rect: NSRect, excluding controls: [NSRect]) throws {
        let bitmap = try render(view, rect: rect)
        let pixelWidth = rect.width / CGFloat(bitmap.pixelsWide)
        let pixelHeight = rect.height / CGFloat(bitmap.pixelsHigh)
        for y in 0..<bitmap.pixelsHigh {
            let row = (CGFloat(y) + 0.5) * pixelHeight
            let viewY = view.isFlipped ? rect.minY + row : rect.maxY - row
            for x in 0..<bitmap.pixelsWide {
                let point = NSPoint(x: rect.minX + (CGFloat(x) + 0.5) * pixelWidth, y: viewY)
                if controls.contains(where: { $0.contains(point) }) { continue }
                let pixel = try rgba(bitmap, x: x, y: y)
                if pixel != [255, 255, 255, 255] {
                    XCTFail("Non-Chrome surface pixel at (\(x), \(y)): \(pixel)")
                    return
                }
            }
        }
    }

    private func redValues(in bitmap: NSBitmapImageRep) throws -> [Int] {
        try (0..<bitmap.pixelsHigh).flatMap { y in
            try (0..<bitmap.pixelsWide).map { x in try rgba(bitmap, x: x, y: y)[0] }
        }
    }
}

private final class PaletteSwatch: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1).setFill()
        bounds.fill()
    }
}
