import AppKit
import UniformTypeIdentifiers
import XCTest
@testable import whyDTMHP

final class ImageDocumentTests: XCTestCase {
    @MainActor
    func testReadingPNGLeavesNoUndoActionAndKeepsDocumentClean() throws {
        let document = DrawingDocument()
        let manager = try XCTUnwrap(document.undoManager)
        let size = CGSize(width: 41, height: 23)
        let data = try fixture(size: size, type: .png)
        // Exercise the canvas history contract without depending on issue #8.
        document.canvas.onReplace = { [weak document] _, _ in
            guard let document, manager.isUndoRegistrationEnabled else { return }
            manager.beginUndoGrouping()
            manager.registerUndo(withTarget: document) { $0.updateChangeCount(.changeUndone) }
            manager.endUndoGrouping()
        }

        try document.read(from: data, ofType: UTType.png.identifier)

        XCTAssertEqual(document.canvas.bounds.size, size)
        XCTAssertFalse(manager.canUndo)
        XCTAssertFalse(document.isDocumentEdited)
        XCTAssertTrue(manager.isUndoRegistrationEnabled)
    }

    @MainActor
    func testPNGRoundTripPreservesPremultipliedPixelsExactly() throws {
        let original = DrawingDocument()
        try original.canvas.resize(to: CGSize(width: 3, height: 2), anchor: .topLeft, fill: CGColor(gray: 1, alpha: 1))
        let red = CGRect(x: 0, y: 0, width: 1, height: 1)
        let clear = CGRect(x: 1, y: 1, width: 1, height: 1)
        original.canvas.edit(dirtyRect: original.canvas.bounds) { context in
            context.setBlendMode(.copy)
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 0.5)
            context.fill(red)
            context.clear(clear)
        }
        let reopened = DrawingDocument()

        let data = try original.data(ofType: UTType.png.identifier)
        try reopened.read(from: data, ofType: UTType.png.identifier)

        XCTAssertEqual(try pixelRows(reopened.canvas.image), try pixelRows(original.canvas.image))
    }

    @MainActor
    func testBothSaveAsFormatsReopenAtOriginalDimensions() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let controller = NSDocumentController.shared
        let size = CGSize(width: 41, height: 23)
        let formats: [UTType] = [.png, .jpeg]

        for (input, output) in zip(formats, formats.reversed()) {
            let originalURL = folder.appending(path: "original.\(try XCTUnwrap(input.preferredFilenameExtension))")
            try fixture(size: size, type: input).write(to: originalURL)
            let original = try XCTUnwrap(controller.makeDocument(
                withContentsOf: originalURL, ofType: controller.typeForContents(of: originalURL)
            ) as? DrawingDocument)
            defer { original.close() }

            XCTAssertEqual(original.canvas.bounds.size, size)
            XCTAssertEqual(Set(original.writableTypes(for: .saveAsOperation)), Set(formats.map(\.identifier)))
            let outputURL = folder.appending(path: "converted.\(try XCTUnwrap(output.preferredFilenameExtension))")
            try original.write(to: outputURL, ofType: output.identifier)
            let reopened = try XCTUnwrap(controller.makeDocument(
                withContentsOf: outputURL, ofType: controller.typeForContents(of: outputURL)
            ) as? DrawingDocument)
            defer { reopened.close() }

            XCTAssertEqual(reopened.canvas.bounds.size, size, "\(input) → \(output)")
        }
    }

    @MainActor
    func testJPEGFlattensTranslucentPixelsOntoWhite() throws {
        let document = DrawingDocument()
        try document.canvas.resize(to: CGSize(width: 32, height: 16), anchor: .topLeft, fill: CGColor(gray: 1, alpha: 1))
        document.canvas.edit(dirtyRect: document.canvas.bounds) { context in
            context.clear(document.canvas.bounds)
            context.setBlendMode(.copy)
            context.setFillColor(gray: 0, alpha: 0.5)
            context.fill(CGRect(x: 16, y: 0, width: 16, height: 16))
        }

        let data = try document.data(ofType: UTType.jpeg.identifier)

        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: data))
        let white = try XCTUnwrap(bitmap.colorAt(x: 8, y: 8)?.usingColorSpace(.sRGB))
        let gray = try XCTUnwrap(bitmap.colorAt(x: 24, y: 8)?.usingColorSpace(.sRGB))
        for channel in [white.redComponent, white.greenComponent, white.blueComponent, white.alphaComponent] {
            XCTAssertEqual(channel, 1, accuracy: 0.01)
        }
        XCTAssertEqual(gray.alphaComponent, 1)
        for channel in [gray.redComponent, gray.greenComponent, gray.blueComponent] {
            // JPEG tone conversion can shift mid-gray, but neither white nor black is a blend.
            XCTAssertTrue((0.4...0.8).contains(channel), "Expected a blended midtone, got \(channel)")
        }
    }

    @MainActor
    func testWindowRendersOpenedPNGAtItsCanvasCoordinates() throws {
        let document = DrawingDocument()
        try document.read(from: fixture(size: CGSize(width: 48, height: 32), type: .png), ofType: UTType.png.identifier)
        document.makeWindowControllers()
        defer { document.close() }
        let view = try XCTUnwrap(document.windowControllers.first?.window?.contentView)

        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)

        for (row, gray) in [(bitmap.pixelsHigh / 4, 0), (3 * bitmap.pixelsHigh / 4, 255)] {
            let color = try XCTUnwrap(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: row)?.usingColorSpace(.sRGB))
            let rgba = [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
                .map { Int(($0 * 255).rounded()) }
            XCTAssertEqual(rgba, [gray, gray, gray, 255])
        }
    }

    private func fixture(size: CGSize, type: UTType) throws -> Data {
        let bitmap = try XCTUnwrap(CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        bitmap.setFillColor(gray: 1, alpha: 1)
        bitmap.fill(CGRect(origin: .zero, size: size))
        bitmap.setFillColor(gray: 0, alpha: 1)
        bitmap.fill(CGRect(x: 0, y: size.height / 2, width: size.width, height: size.height / 2))
        let image = try XCTUnwrap(bitmap.makeImage())
        let representation = NSBitmapImageRep(cgImage: image)
        return try XCTUnwrap(representation.representation(using: type == .png ? .png : .jpeg, properties: [:]))
    }

    private func pixelRows(_ image: CGImage) throws -> [Data] {
        let data = try XCTUnwrap(image.dataProvider?.data) as Data
        return (0..<image.height).map { row in
            let start = row * image.bytesPerRow
            return data.subdata(in: start..<(start + 4 * image.width))
        }
    }
}
