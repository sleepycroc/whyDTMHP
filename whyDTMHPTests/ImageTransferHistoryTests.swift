import AppKit
import UniformTypeIdentifiers
import XCTest
@testable import whyDTMHP

final class ImageTransferHistoryTests: XCTestCase {
    @MainActor
    func testLargeCompressiblePasteAndDropEachUndoWithoutLosingPriorStroke() throws {
        let size = CGSize(width: 2560, height: 1800)
        for transfer in Transfer.allCases {
            let fixture = try Fixture(size: size)
            defer { fixture.close() }
            let original = try pixels(fixture.canvas.image)
            fixture.paintStroke()
            let withStroke = try pixels(fixture.canvas.image)

            try fixture.importImage(fixture.blank, via: transfer)
            fixture.commit()

            XCTAssertTrue(try pixels(fixture.canvas.image) == original, "\(transfer) commits the white image")
            fixture.undo.undo()
            XCTAssertTrue(try pixels(fixture.canvas.image) == withStroke, "\(transfer) is one undo step")
            XCTAssertTrue(fixture.undo.canUndo)
            fixture.undo.undo()
            XCTAssertTrue(try pixels(fixture.canvas.image) == original)
            XCTAssertFalse(fixture.undo.canUndo)
        }
    }

    @MainActor
    func testOverBudgetPasteAndDropEachShowRefusalAndPreserveBitmapAndHistory() async throws {
        // Two independent opaque noise images have more than 32 MiB of RGB data alone.
        let size = CGSize(width: 2880, height: 2200)
        let baseline = try noise(size, seed: 0x5B7258F2)
        let imported = try noise(size, seed: 0xFA10A38E)
        for transfer in Transfer.allCases {
            let fixture = try Fixture(size: size)
            defer { fixture.close() }
            try fixture.installBaseline(baseline)
            let original = try pixels(fixture.canvas.image)
            fixture.paintStroke()
            let withStroke = try pixels(fixture.canvas.image)
            let shown = expectation(forNotification: NSWindow.willBeginSheetNotification, object: fixture.window)

            try fixture.importImage(imported, via: transfer)
            fixture.commit()

            XCTAssertTrue(try pixels(fixture.canvas.image) == withStroke, "\(transfer) must not modify the bitmap")
            XCTAssertTrue(fixture.undo.canUndo)
            let result = await XCTWaiter.fulfillment(of: [shown], timeout: 2)
            XCTAssertEqual(result, .completed, "\(transfer) must show the refusal sheet")
            let alert = try XCTUnwrap(fixture.window.attachedSheet)
            XCTAssertEqual(alert.defaultButtonCell?.title, "OK")
            fixture.window.endSheet(alert)
            fixture.undo.undo()
            XCTAssertTrue(try pixels(fixture.canvas.image) == original, "The earlier stroke must still undo")
            XCTAssertFalse(fixture.undo.canUndo)
        }
    }

    private func pixels(_ image: CGImage) throws -> Data {
        try XCTUnwrap(image.dataProvider?.data) as Data
    }

    private func noise(_ size: CGSize, seed: UInt32) throws -> CGImage {
        let width = Int(size.width)
        let height = Int(size.height)
        let stride = width * 4
        var state = seed
        var data = Data(count: stride * height)
        data.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
            for index in 0..<(width * height) {
                state ^= state << 13
                state ^= state >> 17
                state ^= state << 5
                bytes.storeBytes(of: ((state & 0xFFFF_FF00) | 0xFF).bigEndian,
                                 toByteOffset: index * 4, as: UInt32.self)
            }
        }
        let provider = try XCTUnwrap(CGDataProvider(data: data as CFData))
        let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        return try XCTUnwrap(CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: stride,
            space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue
                                                        | CGBitmapInfo.byteOrder32Big.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ))
    }

    private enum Transfer: CaseIterable { case paste, drop }

    @MainActor
    private final class Fixture {
        let document = DrawingDocument()
        let pasteboard = NSPasteboard(name: .init(UUID().uuidString))
        let window: NSWindow
        let view: CanvasView
        let undo: UndoManager
        let blank: CGImage
        var canvas: Canvas { document.canvas }

        init(size: CGSize) throws {
            try document.prepareNewCanvas(size: size)
            blank = document.canvas.image
            undo = try XCTUnwrap(document.undoManager)
            let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
            window = NSWindow(contentRect: bounds, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            view = CanvasView(canvas: document.canvas, toolState: document.toolState, pasteboard: pasteboard)
            window.contentView = view
            document.addWindowController(NSWindowController(window: window))
        }

        func installBaseline(_ image: CGImage) throws {
            undo.disableUndoRegistration()
            defer { undo.enableUndoRegistration() }
            try canvas.replace(with: image)
        }

        func paintStroke() {
            let stroke = CGRect(x: 1, y: 1, width: 8, height: 1)
            canvas.edit(dirtyRect: stroke) {
                $0.setFillColor(gray: 0, alpha: 1)
                $0.fill(stroke)
            }
        }

        func importImage(_ image: CGImage, via transfer: Transfer) throws {
            let png = try ImageFile.encode(image, type: UTType.png.identifier)
            switch transfer {
            case .paste:
                XCTAssertTrue(pasteboard.setData(png, forType: .png))
                view.paste(nil)
            case .drop:
                let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
                defer { try? FileManager.default.removeItem(at: folder) }
                let url = folder.appending(path: "transfer.png")
                try png.write(to: url)
                XCTAssertTrue(pasteboard.writeObjects([url as NSURL]))
                let drag = FileDrag(pasteboard: pasteboard, window: window, location: view.convert(view.viewPoint(forCanvasPoint: .zero), to: nil))
                XCTAssertEqual(view.draggingEntered(drag), .copy)
                XCTAssertTrue(view.prepareForDragOperation(drag))
                XCTAssertTrue(view.performDragOperation(drag))
            }
        }

        func commit() { document.toolState.select(key: "p") }

        func close() {
            pasteboard.releaseGlobally()
            document.close()
        }
    }
}
