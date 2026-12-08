import AppKit
import UniformTypeIdentifiers
import XCTest
@testable import whyDTMHP

@MainActor
final class ImageTransferTests: XCTestCase {
    func testPasteCommitsExactVisiblePixelsWithoutGrowingCanvasAndUndoesOnce() throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        fixture.view.bounds.origin = CGPoint(x: 8, y: 7)
        try putImage(fixture.source, on: fixture.pasteboard, as: .png)
        let before = fixture.canvas.image

        fixture.view.paste(nil)
        XCTAssertFalse(fixture.undo.canUndo, "Pasted pixels should float until committed")
        fixture.commit()

        XCTAssertEqual(fixture.canvas.bounds.size, CGSize(width: 12, height: 12))
        try assertPixels(in: fixture.canvas.image, at: CGPoint(x: 8, y: 7),
                         match: fixture.source, size: CGSize(width: 4, height: 5))
        try assertPixels(in: fixture.canvas.image, at: .zero, match: before, size: CGSize(width: 8, height: 7))
        try assertSingleUndo(fixture, restores: before)
    }

    func testFileDropUsesWindowCoordinatesAndUndoesOnce() throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "dropped.png")
        try ImageFile.encode(fixture.source, type: UTType.png.identifier).write(to: url)
        XCTAssertTrue(fixture.pasteboard.writeObjects([url as NSURL]))
        let point = CGPoint(x: 4, y: 3)
        let before = fixture.canvas.image

        XCTAssertTrue(fixture.view.placeDroppedImage(from: fixture.pasteboard,
                                                     atWindowPoint: fixture.view.convert(point, to: nil)))
        fixture.commit()

        try assertPixels(in: fixture.canvas.image, at: point, match: fixture.source, size: CGSize(width: 6, height: 6))
        try assertSingleUndo(fixture, restores: before)
    }

    func testDroppedTIFFRendersFloatingAtDropPointBeforeCommit() throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        try putImage(fixture.source, on: fixture.pasteboard, as: .tiff)
        let point = CGPoint(x: 4, y: 3)
        let before = fixture.canvas.image

        XCTAssertTrue(fixture.view.placeDroppedImage(from: fixture.pasteboard,
                                                     atWindowPoint: fixture.view.convert(point, to: nil)))
        let bounds = fixture.view.bounds
        let render = try XCTUnwrap(fixture.view.bitmapImageRepForCachingDisplay(in: bounds))
        fixture.view.cacheDisplay(in: bounds, to: render)

        let scale = render.pixelsWide / Int(bounds.width)
        XCTAssertEqual(try whiteComponent(render, x: 6 * scale, y: 5 * scale), 0, accuracy: 0.01)
        XCTAssertEqual(try whiteComponent(render, x: 2 * scale, y: 5 * scale), 1, accuracy: 0.01)
        try assertPixels(in: fixture.canvas.image, at: .zero, match: before, size: fixture.canvas.bounds.size)
    }

    func testCopyWithoutSelectionCopiesWholeCanvasWithoutEditing() throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let before = fixture.canvas.image

        fixture.view.copy(nil)

        let data = try XCTUnwrap(fixture.pasteboard.data(forType: .png))
        let copied = try ImageFile.decode(data, type: UTType.png.identifier)
        XCTAssertEqual(copied.width, 12)
        XCTAssertEqual(copied.height, 12)
        try assertPixels(in: copied, at: .zero, match: before, size: fixture.canvas.bounds.size)
        XCTAssertFalse(fixture.undo.canUndo)
    }

    private func putImage(_ image: CGImage, on pasteboard: NSPasteboard, as type: NSBitmapImageRep.FileType) throws {
        let data = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: type, properties: [:]))
        XCTAssertTrue(pasteboard.setData(data, forType: type == .tiff ? .tiff : .png))
    }

    private func assertSingleUndo(_ fixture: Fixture, restores original: CGImage) throws {
        XCTAssertTrue(fixture.undo.canUndo)
        fixture.undo.undo()
        try assertPixels(in: fixture.canvas.image, at: .zero, match: original, size: fixture.canvas.bounds.size)
        XCTAssertFalse(fixture.undo.canUndo)
    }

    private func assertPixels(in image: CGImage, at point: CGPoint, match source: CGImage, size: CGSize) throws {
        let actual = NSBitmapImageRep(cgImage: try XCTUnwrap(image.cropping(to: CGRect(origin: point, size: size))))
        let expected = NSBitmapImageRep(cgImage: source)
        for y in 0..<Int(size.height) {
            for x in 0..<Int(size.width) {
                XCTAssertEqual(try rgba(actual, x: x, y: y), try rgba(expected, x: x, y: y), "Pixel at \(x), \(y)")
            }
        }
    }

    private func whiteComponent(_ image: NSBitmapImageRep, x: Int, y: Int) throws -> CGFloat {
        try XCTUnwrap(image.colorAt(x: x, y: y)?.usingColorSpace(.genericGray)).whiteComponent
    }

    private func rgba(_ image: NSBitmapImageRep, x: Int, y: Int) throws -> [Int] {
        let color = try XCTUnwrap(image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
            .map { Int(($0 * 255).rounded()) }
    }

    @MainActor
    private final class Fixture {
        let document = DrawingDocument()
        let pasteboard = NSPasteboard(name: .init(UUID().uuidString))
        let undo: UndoManager
        let view: CanvasView
        let window: NSWindow
        let source: CGImage
        var canvas: Canvas { document.canvas }

        init() throws {
            let content = NSView(frame: CGRect(x: 0, y: 0, width: 24, height: 24))
            window = NSWindow(contentRect: content.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let canvas = document.canvas
            undo = try XCTUnwrap(document.undoManager)
            undo.disableUndoRegistration()
            try canvas.resize(to: CGSize(width: 12, height: 12), anchor: .topLeft, fill: CGColor(gray: 1, alpha: 1))
            canvas.edit(dirtyRect: CGRect(x: 1, y: 1, width: 3, height: 3)) {
                $0.setFillColor(gray: 0, alpha: 1)
                $0.fill(CGRect(x: 1, y: 1, width: 3, height: 2))
                $0.setFillColor(NSColor(srgbRed: 0, green: 1, blue: 0, alpha: 1).cgColor)
                $0.fill(CGRect(x: 1, y: 3, width: 1, height: 1))
            }
            undo.enableUndoRegistration()
            source = try XCTUnwrap(canvas.image.cropping(to: CGRect(x: 0, y: 0, width: 6, height: 6)))
            view = CanvasView(canvas: canvas, toolState: document.toolState, pasteboard: pasteboard)
            view.frame.origin = CGPoint(x: 6, y: 5)
            content.addSubview(view)
            window.contentView = content
        }

        func commit() {
            document.toolState.select(key: "p")
        }

        func close() {
            pasteboard.releaseGlobally()
            window.close()
            document.close()
        }
    }
}
