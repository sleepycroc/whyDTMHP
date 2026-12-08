import AppKit
import UniformTypeIdentifiers
import XCTest
@testable import whyDTMHP

final class RectangleSelectionTests: XCTestCase {
    @MainActor
    func testEscapeAndToolChangeCommitLiftedPixelsInOneUndo() throws {
        let otherTool = StrokeProbe(key: "p")
        for exit in [Character("\u{1b}"), "p"] {
            let fixture = try Fixture(tools: [otherTool] + ToolRegistry.all)
            try fixture.view.keyDown(with: key("m"))
            try fixture.movePatch()
            XCTAssertEqual(try pixel(fixture.canvas.image, 6, 6), red, "Lift only changes the preview")
            XCTAssertFalse(fixture.undo.canUndo)

            try fixture.view.keyDown(with: key(exit))

            XCTAssertEqual(try pixel(fixture.canvas.image, 6, 6), black)
            XCTAssertEqual(try pixel(fixture.canvas.image, 26, 14), red)
            XCTAssertEqual(try pixel(fixture.canvas.image, 26, 15), blue, "Rows retain their orientation")
            XCTAssertEqual(try pixel(fixture.canvas.image, 26, 13), white)
            XCTAssertTrue(fixture.undo.canUndo)
            fixture.undo.undo()
            XCTAssertEqual(try pixel(fixture.canvas.image, 6, 6), red)
            XCTAssertEqual(try pixel(fixture.canvas.image, 26, 14), white)
            XCTAssertFalse(fixture.undo.canUndo)
        }
    }

    @MainActor
    func testCopyAfterMoveWritesOnlySelectedPixelsAndLeavesOneUndo() throws {
        let fixture = try Fixture()
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let original = try XCTUnwrap(fixture.canvas.image.cropping(to: CGRect(x: 5, y: 5, width: 12, height: 10)))
        try fixture.movePatch()

        fixture.tool.copy(to: pasteboard, fixture.view.toolContext)

        let copied = try clipboardImage(pasteboard)
        XCTAssertEqual(copied.width, 12)
        XCTAssertEqual(copied.height, 10)
        for y in 0..<10 {
            for x in 0..<12 {
                XCTAssertEqual(try pixel(copied, x, y), try pixel(original, x, y))
            }
        }
        XCTAssertEqual(try pixel(fixture.canvas.image, 26, 14), red)
        XCTAssertTrue(fixture.undo.canUndo)
        fixture.undo.undo()
        XCTAssertEqual(try pixel(fixture.canvas.image, 6, 6), red)
        XCTAssertEqual(try pixel(fixture.canvas.image, 26, 14), white)
        XCTAssertFalse(fixture.undo.canUndo)
    }

    @MainActor
    func testFarMoveThenCopyUndoesBothEndpointsAndPreservesEarlierEdit() throws {
        let fixture = try Fixture(size: CGSize(width: 3200, height: 2000))
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let source = CGRect(x: 5, y: 5, width: 2, height: 2)
        let destination = CGRect(x: 3005, y: 1805, width: 2, height: 2)
        fixture.canvas.edit(dirtyRect: destination) {
            $0.setFillColor(gray: 0, alpha: 1)
            $0.fill(destination)
        }
        let before = fixture.canvas.image
        try fixture.drag(from: source.origin, to: CGPoint(x: 6, y: 6))
        try fixture.drag(from: source.origin, to: destination.origin)

        fixture.tool.copy(to: pasteboard, fixture.view.toolContext)
        XCTAssertEqual(try pixel(fixture.canvas.image, 3006, 1806), red)
        XCTAssertTrue(fixture.undo.canUndo, "Moving four pixels must not exceed the history cap")
        fixture.undo.undo()

        for rect in [source, destination] {
            for x in Int(rect.minX)..<Int(rect.maxX) {
                for y in Int(rect.minY)..<Int(rect.maxY) {
                    XCTAssertEqual(try pixel(fixture.canvas.image, x, y), try pixel(before, x, y))
                }
            }
        }
        XCTAssertTrue(fixture.undo.canUndo, "The earlier paint edit must still be available")
        fixture.undo.undo()
        XCTAssertEqual(try pixel(fixture.canvas.image, 3005, 1805), white)
        XCTAssertFalse(fixture.undo.canUndo)
    }

    @MainActor
    func testCutCopiesBeforeClearingAndUndoRestoresOnlyOneEdit() throws {
        let fixture = try Fixture()
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        try fixture.drag(from: CGPoint(x: 5, y: 5), to: CGPoint(x: 16, y: 14))

        fixture.tool.cut(to: pasteboard, fixture.view.toolContext)

        XCTAssertEqual(try pixel(clipboardImage(pasteboard), 1, 1), red)
        XCTAssertEqual(try pixel(fixture.canvas.image, 6, 6), black)
        XCTAssertEqual(try pixel(fixture.canvas.image, 4, 6), white)
        XCTAssertTrue(fixture.undo.canUndo)
        fixture.undo.undo()
        XCTAssertEqual(try pixel(fixture.canvas.image, 6, 6), red)
        XCTAssertFalse(fixture.undo.canUndo)
    }

    @MainActor
    func testSelectAllThenDeleteClearsThroughCanvasEdgesAndUndoRestores() throws {
        let fixture = try Fixture()
        fixture.view.selectAll(nil)

        try fixture.view.keyDown(with: key("\u{7f}"))

        XCTAssertEqual(try pixel(fixture.canvas.image, 0, 0), black)
        XCTAssertEqual(try pixel(fixture.canvas.image, 63, 39), black)
        XCTAssertTrue(fixture.undo.canUndo)
        fixture.undo.undo()
        XCTAssertEqual(try pixel(fixture.canvas.image, 6, 6), red)
        XCTAssertEqual(try pixel(fixture.canvas.image, 63, 39), white)
        XCTAssertFalse(fixture.undo.canUndo)
    }

    @MainActor
    func testCanvasRendersFloatingPixelsAndBlackWhiteDashedMarquee() throws {
        let fixture = try Fixture()
        try fixture.movePatch()
        let bounds = fixture.view.bounds
        let window = fixture.hostWindow()
        let bitmap = try fixture.render()

        let scale = bitmap.pixelsWide / Int(bounds.width)
        XCTAssertEqual(try rgba(bitmap, 6 * scale, 6 * scale), black)
        XCTAssertRed(try rgba(bitmap, 26 * scale, 14 * scale))
        let bluePixel = try rgba(bitmap, 26 * scale, 15 * scale)
        XCTAssertGreaterThan(bluePixel[2] - max(bluePixel[0], bluePixel[1]), 100)
        let edge = try (25..<37).map { try rgba(bitmap, $0 * scale, 13 * scale) }
        XCTAssertEqual(Set(edge), [black, white])
        XCTAssertEqual(try rgba(bitmap, 28 * scale, 12 * scale), white)
        withExtendedLifetime(window) {}
    }

    private let red = [255, 0, 0, 255]
    private let blue = [0, 0, 255, 255]
    private let black = [0, 0, 0, 255]
    let white = [255, 255, 255, 255]

    func XCTAssertRed(_ pixel: [Int], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertGreaterThan(pixel[0] - max(pixel[1], pixel[2]), 100, file: file, line: line)
    }

    func key(_ key: Character) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, characters: String(key), charactersIgnoringModifiers: String(key),
            isARepeat: false, keyCode: 0
        ))
    }

    private func clipboardImage(_ pasteboard: NSPasteboard) throws -> CGImage {
        try ImageFile.decode(XCTUnwrap(pasteboard.data(forType: .png)), type: UTType.png.identifier)
    }

    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) throws -> [Int] {
        let sample = try XCTUnwrap(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        var bytes = [UInt8](repeating: 0, count: 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let drawing = try XCTUnwrap(CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: space, bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
                    | CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            drawing.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return bytes.map(Int.init)
    }

    func rgba(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) throws -> [Int] {
        let color = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
            .map { Int(($0 * 255).rounded()) }
    }

    @MainActor
    final class Fixture {
        let document = DrawingDocument()
        let state: ToolState
        let tool: RectangleSelectionTool
        let undo: UndoManager
        let view: CanvasView
        var canvas: Canvas { document.canvas }

        init(tools: [any Tool] = ToolRegistry.all.filter { $0 is RectangleSelectionTool },
             size: CGSize = CGSize(width: 64, height: 40)) throws {
            state = ToolState(registry: ToolRegistry(tools: tools))
            tool = try XCTUnwrap(tools.compactMap { $0 as? RectangleSelectionTool }.first)
            let manager = try XCTUnwrap(document.undoManager)
            undo = manager
            let canvas = document.canvas
            manager.disableUndoRegistration()
            defer { manager.enableUndoRegistration() }
            try canvas.resize(to: size, anchor: .topLeft, fill: CGColor(gray: 1, alpha: 1))
            let patch = CGRect(x: 6, y: 6, width: 1, height: 2)
            canvas.edit(dirtyRect: patch) {
                $0.setFillColor(NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1).cgColor)
                $0.fill(CGRect(x: 6, y: 6, width: 1, height: 1))
                $0.setFillColor(NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1).cgColor)
                $0.fill(CGRect(x: 6, y: 7, width: 1, height: 1))
            }
            state.secondaryColor = .black
            view = CanvasView(canvas: canvas, toolState: state)
        }

        func movePatch() throws {
            try drag(from: CGPoint(x: 5, y: 5), to: CGPoint(x: 16, y: 14))
            try drag(from: CGPoint(x: 6, y: 6), to: CGPoint(x: 26, y: 14))
        }

        func drag(from start: CGPoint, to end: CGPoint) throws {
            try beginDrag(from: start, to: end)
            view.mouseUp(with: try mouse(.leftMouseUp, at: end))
        }

        func beginDrag(from start: CGPoint, to end: CGPoint) throws {
            view.mouseDown(with: try mouse(.leftMouseDown, at: start))
            view.mouseDragged(with: try mouse(.leftMouseDragged, at: end))
        }

        func finishDrag(at end: CGPoint) throws {
            view.mouseDragged(with: try mouse(.leftMouseDragged, at: end))
            view.mouseUp(with: try mouse(.leftMouseUp, at: end))
        }

        func render() throws -> NSBitmapImageRep {
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            return bitmap
        }

        func hostWindow() -> NSWindow {
            let window = NSWindow(contentRect: view.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = view
            return window
        }

        private func mouse(_ type: NSEvent.EventType, at point: CGPoint) throws -> NSEvent {
            let location = view.convert(point, to: nil)
            return try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [], timestamp: 0, windowNumber: 0,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
    }
}
