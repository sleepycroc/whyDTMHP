import AppKit
import XCTest
@testable import whyDTMHP

final class DocumentLaunchTests: XCTestCase {
    @MainActor
    func testReopenWithNoWindowsShowsReadyCanvasAndCommandNAsksForSize() throws {
        let controller = try XCTUnwrap(NSDocumentController.shared as? DrawingDocumentController)
        let suite = "whyDTMHPTests.DocumentLaunch"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set([123, 91], forKey: "NewCanvasSize")
        controller.defaults = defaults
        defer {
            controller.defaults = .standard
            defaults.removePersistentDomain(forName: suite)
        }

        let ready = try reopenWithNoVisibleWindows()
        defer { ready.close() }
        let window = try XCTUnwrap(ready.windowForSheet)
        XCTAssertTrue(window.isVisible)
        XCTAssertNil(window.attachedSheet, "Launch and Dock reopen must not block on the size sheet")
        XCTAssertEqual(ready.canvas.bounds.size, CGSize(width: 123, height: 91))
        XCTAssertEqual(try renderedRGBA(in: try canvasView(in: window), atBitmapPoint: CGPoint(x: 122, y: 90)),
                       [255, 255, 255, 255])

        let existing = NSDocumentController.shared.documents
        let commandN = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0,
            context: nil, characters: "n", charactersIgnoringModifiers: "n", isARepeat: false, keyCode: 45
        ))
        XCTAssertTrue(try XCTUnwrap(NSApp.mainMenu).performKeyEquivalent(with: commandN))
        let new = try XCTUnwrap(NSDocumentController.shared.documents.first { document in
            !existing.contains { $0 === document }
        } as? DrawingDocument)
        let newWindow = try XCTUnwrap(new.windowForSheet)
        let sheet = try XCTUnwrap(newWindow.attachedSheet, "Command-N must ask for the canvas size")
        XCTAssertEqual(sheet.defaultButtonCell?.title, "Create")

        newWindow.endSheet(sheet, returnCode: .alertSecondButtonReturn)

        XCTAssertFalse(NSDocumentController.shared.documents.contains { $0 === new })
        XCTAssertTrue(NSDocumentController.shared.documents.contains { $0 === ready })
        XCTAssertTrue(window.isVisible, "Cancel closes only the new document")
    }

    @MainActor
    func testSmallCanvasStartsCenteredAtActualSizeAndStaysCenteredUntilPanned() throws {
        let document = DrawingDocument()
        try document.prepareNewCanvas(size: CGSize(width: 123, height: 91))
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowForSheet)
        let view = try canvasView(in: window)

        try assertCentered(document.canvas, in: view, scale: 1)
        XCTAssertEqual(try renderedRGBA(in: view, atBitmapPoint: .zero), [255, 255, 255, 255])
        XCTAssertNotEqual(try renderedRGBA(in: view, atBitmapPoint: CGPoint(x: -1, y: 0)), [255, 255, 255, 255])

        window.setContentSize(NSSize(width: 700, height: 520))
        window.contentView?.layoutSubtreeIfNeeded()
        try assertCentered(document.canvas, in: view, scale: 1)

        let wheel = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel,
                                          wheelCount: 2, wheel1: -10, wheel2: 20, wheel3: 0))
        view.scrollWheel(with: try XCTUnwrap(NSEvent(cgEvent: wheel)))
        let panned = view.canvasPoint(for: .zero)
        window.setContentSize(NSSize(width: 600, height: 480))
        window.contentView?.layoutSubtreeIfNeeded()

        XCTAssertEqual(view.canvasPoint(for: .zero), panned, "A panned view keeps the user's placement")
    }

    @MainActor
    func testCanvasLargerThanTheViewStartsCenteredAtFit() throws {
        let document = DrawingDocument()
        try document.prepareNewCanvas(size: CGSize(width: 3000, height: 1500))
        document.makeWindowControllers()
        defer { document.close() }
        let window = try XCTUnwrap(document.windowForSheet)
        window.setContentSize(NSSize(width: 636, height: 528))
        let view = try canvasView(in: window)

        try assertCentered(document.canvas, in: view, scale: view.bounds.width / 3000)
        XCTAssertEqual(view.canvasPoint(for: NSPoint(x: view.bounds.minX, y: 0)).x, 0, accuracy: 0.5)
        XCTAssertEqual(view.canvasPoint(for: NSPoint(x: view.bounds.maxX, y: 0)).x, 3000, accuracy: 0.5)
    }

    @MainActor
    private func reopenWithNoVisibleWindows() throws -> DrawingDocument {
        let hidden = NSApp.windows.filter(\.isVisible)
        hidden.forEach { $0.orderOut(nil) }
        defer { hidden.forEach { $0.orderFront(nil) } }
        let existing = NSDocumentController.shared.documents
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEReopenApplication),
            targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        let raw = try XCTUnwrap(event.aeDesc)
        var reply = AppleEvent()
        var unusedContext = 0
        let status = withUnsafeMutablePointer(to: &unusedContext) { context in
            NSAppleEventManager.shared().dispatchRawAppleEvent(raw, withRawReply: &reply, handlerRefCon: context)
        }
        XCTAssertEqual(status, OSErr(noErr))
        return try XCTUnwrap(NSDocumentController.shared.documents.first { document in
            !existing.contains { $0 === document }
        } as? DrawingDocument, "Reopen with no visible windows opens an untitled document")
    }

    @MainActor
    private func assertCentered(_ canvas: Canvas, in view: CanvasView, scale: CGFloat,
                                file: StaticString = #filePath, line: UInt = #line) throws {
        let center = view.canvasPoint(for: NSPoint(x: view.bounds.midX, y: view.bounds.midY))
        XCTAssertEqual(center.x, canvas.bounds.midX, accuracy: 0.5 / scale, file: file, line: line)
        XCTAssertEqual(center.y, canvas.bounds.midY, accuracy: 0.5 / scale, file: file, line: line)
        let step = view.canvasPoint(for: NSPoint(x: 10, y: 0)).x - view.canvasPoint(for: .zero).x
        XCTAssertEqual(step, 10 / scale, accuracy: 0.0001, file: file, line: line)
    }

    @MainActor
    private func canvasView(in window: NSWindow) throws -> CanvasView {
        let content = try XCTUnwrap(window.contentView as? DocumentView)
        content.layoutSubtreeIfNeeded()
        return content.canvasView
    }

    @MainActor
    private func renderedRGBA(in view: CanvasView, atBitmapPoint point: CGPoint) throws -> [Int] {
        let pixel = CGRect(origin: view.viewPoint(forCanvasPoint: point), size: CGSize(width: 1, height: 1))
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: pixel))
        view.cacheDisplay(in: pixel, to: bitmap)
        let color = try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB))
        return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
            .map { Int(($0 * 255).rounded()) }
    }
}

extension CanvasView {
    /// Inverts `canvasPoint(for:)` under the current zoom and pan, wherever the canvas was placed.
    func viewPoint(forCanvasPoint point: CGPoint) -> NSPoint {
        let origin = canvasPoint(for: .zero)
        let scale = 1 / (canvasPoint(for: NSPoint(x: 1, y: 1)).x - origin.x)
        return NSPoint(x: (point.x - origin.x) * scale, y: (point.y - origin.y) * scale)
    }
}
