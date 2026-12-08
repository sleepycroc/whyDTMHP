import AppKit
import XCTest
@testable import whyDTMHP

final class DrawingDocumentTests: XCTestCase {
    @MainActor
    func testCanvasViewRendersOpaqueWhiteThenEditedPixel() throws {
        let document = DrawingDocument()
        document.makeWindowControllers()
        defer { document.close() }
        let view = try XCTUnwrap(document.windowControllers.first?.window?.contentView)
        let pixelRect = CGRect(x: 90, y: 120, width: 1, height: 1)

        func renderedRGBA() throws -> [Int] {
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: pixelRect))
            view.cacheDisplay(in: pixelRect, to: bitmap)
            let color = try XCTUnwrap(
                bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB)
            )
            return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
                .map { Int(($0 * 255).rounded()) }
        }

        XCTAssertEqual(try renderedRGBA(), [255, 255, 255, 255], "A fresh document renders opaque white")

        document.canvas.edit(dirtyRect: pixelRect) { context in
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(pixelRect)
        }

        XCTAssertEqual(try renderedRGBA(), [0, 0, 0, 255], "The same view pixel renders the edit")
    }

    @MainActor
    func testUntitledDocumentReportsUnsupportedWrite() {
        let document = DrawingDocument()

        XCTAssertThrowsError(try document.data(ofType: "io.github.sleepycroc.whydtmhp.document")) { error in
            XCTAssertEqual((error as? CocoaError)?.code, .fileWriteUnsupportedScheme)
        }
    }
}
