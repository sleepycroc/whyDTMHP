import AppKit
import XCTest
@testable import whyDTMHP

extension ChromeTests {
    @MainActor
    func testShapeOptionButtonsSwitchFillAndTheNextShapeRendersIt() throws {
        for key: Character in ["r", "o"] {
            let (window, view, state) = try minimumWindow(selecting: key)
            defer { window.close() }
            state.size = 4
            let (outline, fill) = try shapeFillButtons(in: view)
            XCTAssertEqual([outline.toolTip, fill.toolTip], ["Outline", "Fill"])
            XCTAssertEqual(try corner(outline), [0, 0, 0, 255], "Outline starts selected (\(key))")
            XCTAssertEqual(try corner(fill), [255, 255, 255, 255])

            try click(fill)
            XCTAssertEqual(state.shapeFill, .filled)
            XCTAssertEqual(try corner(outline), [255, 255, 255, 255])
            XCTAssertEqual(try corner(fill), [0, 0, 0, 255], "Fill is selected after the click (\(key))")
            try drag(view.canvasView, from: CGPoint(x: 12, y: 12), to: CGPoint(x: 52, y: 44))
            XCTAssertEqual(try pixel(view.canvasView, at: CGPoint(x: 32, y: 28)), [0, 0, 0, 255],
                           "A filled \(key) paints its interior")

            try click(outline)
            XCTAssertEqual(state.shapeFill, .outline)
            XCTAssertEqual(try corner(outline), [0, 0, 0, 255])
            try drag(view.canvasView, from: CGPoint(x: 72, y: 12), to: CGPoint(x: 112, y: 44))
            XCTAssertEqual(try pixel(view.canvasView, at: CGPoint(x: 92, y: 28)), [255, 255, 255, 255],
                           "An outlined \(key) leaves its interior")
            XCTAssertEqual(try pixel(view.canvasView, at: CGPoint(x: 92, y: 12)), [0, 0, 0, 255],
                           "An outlined \(key) strokes its edge")
        }
    }

    @MainActor
    func testEraserSwatchTracksTheSecondaryColorItPaints() throws {
        let (window, view, state) = try minimumWindow(selecting: "e")
        defer { window.close() }
        let swatch = try eraserOptions(in: view)
        XCTAssertEqual(swatch.toolTip, "Eraser paints with the secondary color")
        XCTAssertEqual(try center(swatch), [255, 255, 255, 255])

        state.secondaryColor = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        XCTAssertTrue(isRed(try center(swatch)), "The swatch follows a new secondary color")

        let swap = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: "x", charactersIgnoringModifiers: "x", isARepeat: false, keyCode: 7
        ))
        view.canvasView.keyDown(with: swap)
        XCTAssertEqual(try center(swatch), [0, 0, 0, 255], "X swaps black into the secondary color")

        // A wide dab keeps the hover size outline, drawn around the click point, away from the sampled pixel.
        state.size = 16
        try drag(view.canvasView, from: CGPoint(x: 20, y: 20), to: CGPoint(x: 20, y: 20))
        XCTAssertEqual(try pixel(view.canvasView, at: CGPoint(x: 20, y: 20)), try center(swatch),
                       "The eraser paints the color the swatch shows")
    }

    @MainActor
    func testToolOptionViewsRenderMonochromeInLightAndDark() throws {
        let state = ToolState()
        state.secondaryColor = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        let shapes = ShapeFillOptions(state: state, symbolName: "rectangle")
        let eraser = EraserOptions(state: state)
        for (name, ink) in [(NSAppearance.Name.aqua, 0), (.darkAqua, 255)] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            shapes.appearance = appearance
            eraser.appearance = appearance
            let surface = 255 - ink

            let options = try render(shapes, rect: shapes.bounds)
            let half = options.pixelsHigh / 2
            XCTAssertEqual(try rgba(options, x: 1, y: 1), [ink, ink, ink, 255], "Selected Outline is inverted")
            XCTAssertEqual(try rgba(options, x: 1, y: half + 1), [surface, surface, surface, 255])
            var glyphs = (outline: 0, fill: 0)
            for y in 0..<options.pixelsHigh {
                for x in 0..<options.pixelsWide {
                    let pixel = try rgba(options, x: x, y: y)
                    XCTAssertEqual(pixel, [pixel[0], pixel[0], pixel[0], 255], "Monochrome at (\(x), \(y)) in \(name)")
                    if y < half, abs(pixel[0] - ink) > 127 { glyphs.outline += 1 }
                    if y >= half, abs(pixel[0] - surface) > 127 { glyphs.fill += 1 }
                }
            }
            XCTAssertGreaterThan(glyphs.outline, 0, "The Outline glyph is drawn in \(name)")
            XCTAssertGreaterThan(glyphs.fill, glyphs.outline, "The Fill glyph is solid in \(name)")

            let swatch = try render(eraser, rect: eraser.bounds)
            let scale = swatch.pixelsWide / Int(eraser.bounds.width)
            let border = (Int(eraser.bounds.width - Chrome.swatchSize) / 2) * scale
            XCTAssertEqual(try rgba(swatch, x: 0, y: 0), [surface, surface, surface, 255])
            XCTAssertEqual(try rgba(swatch, x: border, y: border), [ink, ink, ink, 255], "Swatch border in \(name)")
            XCTAssertTrue(isRed(try rgba(swatch, x: swatch.pixelsWide / 2, y: swatch.pixelsHigh / 2)),
                          "The drawing color is not inverted in \(name)")
        }
    }

    @MainActor
    func testToolAndOptionButtonsStayVisibleAndClickableAtMinimumWindowSize() throws {
        for key: Character in ["r", "o", "e"] {
            let document = DrawingDocument()
            document.makeWindowControllers()
            defer { document.close() }
            let window = try XCTUnwrap(document.windowControllers.first?.window)
            let view = try XCTUnwrap(window.contentView as? DocumentView)
            XCTAssertTrue(document.toolState.select(key: key))
            window.setContentSize(window.contentMinSize)
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(view.bounds.size, Chrome.minimumContentSize)

            let toolbar = try XCTUnwrap(view.subviews.compactMap { $0 as? ToolBar }.first)
            let options = try XCTUnwrap(toolbar.subviews.first { $0 is ShapeFillOptions || $0 is EraserOptions })
            let controls: [NSView] = toolbar.subviews.compactMap { $0 as? ToolButton }
                + (options is EraserOptions ? [options] : options.subviews)
            XCTAssertEqual(controls.count, key == "e" ? 11 : 12)
            let frames = controls.map { toolbar.convert($0.bounds, from: $0) }
            for (control, frame) in zip(controls, frames) {
                let label = control.accessibilityLabel() ?? "\(control)"
                XCTAssertTrue(toolbar.visibleRect.contains(frame), "\(label) is clipped with \(key)")
                XCTAssertFalse(frames.contains { $0 != frame && $0.intersects(frame) }, "\(label) overlaps with \(key)")
                let center = control.convert(NSPoint(x: control.bounds.midX, y: control.bounds.midY), to: nil)
                XCTAssertTrue(window.contentView?.hitTest(center) === control, "\(label) is covered with \(key)")
            }

            view.appearance = NSAppearance(named: .aqua)
            let lastTool = try XCTUnwrap(toolbar.subviews.compactMap { $0 as? ToolButton }.last)
            let bitmap = try render(toolbar, rect: toolbar.bounds)
            let scale = CGFloat(bitmap.pixelsHigh) / toolbar.bounds.height
            // The toolbar is flipped, so view y maps directly onto bitmap rows.
            let gap = Int((lastTool.frame.maxY * scale).rounded())..<Int((options.frame.minY * scale).rounded())
            let shades = try gap.map { try rgba(bitmap, x: Int(toolbar.bounds.midX * scale), y: $0) }
            let divider = shades.filter { $0 != [255, 255, 255, 255] }
            XCTAssertFalse(divider.isEmpty, "A divider separates the tools from the options with \(key)")
            for pixel in divider {
                XCTAssertTrue(pixel == [pixel[0], pixel[0], pixel[0], 255] && (150...210).contains(pixel[0]),
                              "The divider uses the chrome divider gray: \(pixel)")
            }
            XCTAssertEqual(shades.first, [255, 255, 255, 255], "A gap precedes the divider with \(key)")
            XCTAssertEqual(shades.last, [255, 255, 255, 255], "A gap follows the divider with \(key)")
        }
    }

    @MainActor
    private func minimumWindow(selecting key: Character) throws -> (NSWindow, DocumentView, ToolState) {
        let state = ToolState()
        XCTAssertTrue(state.select(key: key))
        // A bitmap exactly the size of the canvas view maps canvas points onto view points
        // wherever the viewport places the canvas, so the fixed sample points below stay on the bitmap.
        let canvas = Canvas()
        try canvas.resize(to: CGSize(width: Chrome.minimumContentSize.width - Chrome.toolBarWidth,
                                     height: Chrome.minimumContentSize.height - Chrome.statusBarHeight),
                          anchor: .topLeft, fill: Canvas.white)
        let view = DocumentView(canvas: canvas, toolState: state)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Chrome.minimumContentSize),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(view.canvasView.bounds.size, canvas.bounds.size)
        XCTAssertEqual(view.canvasView.canvasPoint(for: NSPoint(x: 12, y: 34)), CGPoint(x: 12, y: 34),
                       "Canvas points coincide with view points")
        return (window, view, state)
    }

    @MainActor
    private func shapeFillButtons(in view: DocumentView) throws -> (outline: ShapeFillButton, fill: ShapeFillButton) {
        let toolbar = try XCTUnwrap(view.subviews.compactMap { $0 as? ToolBar }.first)
        let options = try XCTUnwrap(toolbar.subviews.compactMap { $0 as? ShapeFillOptions }.first)
        let buttons = options.subviews.compactMap { $0 as? ShapeFillButton }
        return try (XCTUnwrap(buttons.first { $0.fill == .outline }), XCTUnwrap(buttons.first { $0.fill == .filled }))
    }

    @MainActor
    private func eraserOptions(in view: DocumentView) throws -> EraserOptions {
        let toolbar = try XCTUnwrap(view.subviews.compactMap { $0 as? ToolBar }.first)
        return try XCTUnwrap(toolbar.subviews.compactMap { $0 as? EraserOptions }.first)
    }

    @MainActor
    private func click(_ control: NSView) throws {
        let window = try XCTUnwrap(control.window)
        let point = control.convert(NSPoint(x: control.bounds.midX, y: control.bounds.midY), to: nil)
        let target = try XCTUnwrap(window.contentView?.hitTest(point))
        XCTAssertTrue(target === control, "The click lands on \(target), not the control")
        func event(_ type: NSEvent.EventType) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        // NSButton tracks the press in a nested loop that dequeues this mouse-up.
        NSApp.postEvent(try event(.leftMouseUp), atStart: false)
        target.mouseDown(with: try event(.leftMouseDown))
    }

    @MainActor
    private func drag(_ view: CanvasView, from start: CGPoint, to end: CGPoint) throws {
        for (type, point) in [(NSEvent.EventType.leftMouseDown, start), (.leftMouseUp, end)] {
            let input = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
                windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            type == .leftMouseDown ? view.mouseDown(with: input) : view.mouseUp(with: input)
        }
    }

    @MainActor
    private func pixel(_ view: NSView, at point: CGPoint) throws -> [Int] {
        try rgba(render(view, rect: NSRect(origin: point, size: CGSize(width: 1, height: 1))), x: 0, y: 0)
    }

    private func isRed(_ pixel: [Int]) -> Bool {
        pixel[0] - max(pixel[1], pixel[2]) > 150
    }

    @MainActor
    private func corner(_ view: NSView) throws -> [Int] {
        try pixel(view, at: CGPoint(x: 1, y: 1))
    }

    @MainActor
    private func center(_ view: NSView) throws -> [Int] {
        try pixel(view, at: CGPoint(x: view.bounds.midX, y: view.bounds.midY))
    }
}
