import AppKit
import XCTest
@testable import whyDTMHP

final class MenuShortcutTests: XCTestCase {
    @MainActor
    func testViewMenuShowsZoomKeysAndCommandKeysZoomThroughTheApp() throws {
        let view = try XCTUnwrap(NSApp.mainMenu?.items.compactMap(\.submenu).first { $0.title == "View" })
        let shown = ["Zoom In", "Zoom Out", "Actual Size", "Zoom to Fit"].compactMap(view.item(withTitle:))
        XCTAssertEqual(shown.map(\.keyEquivalent), ["+", "-", "1", "0"])
        XCTAssertTrue(shown.allSatisfy { $0.keyEquivalentModifierMask == [.command] })

        let (_, window, canvas) = try openDocument()
        let steps: [(String, UInt16, NSEvent.ModifierFlags, CGFloat)] = [
            ("+", 24, [.command, .shift], 2),
            ("=", 24, [.command], 4),
            ("-", 27, [.command], 2),
            ("1", 18, [.command], 1),
        ]
        for (character, keyCode, modifiers, expected) in steps {
            NSApp.sendEvent(try key(character, keyCode: keyCode, modifiers: modifiers, in: window))
            XCTAssertEqual(scale(of: canvas), expected, accuracy: 0.0001, "after Cmd \(character)")
        }

        NSApp.sendEvent(try key("0", keyCode: 29, modifiers: [.command], in: window))
        let fit = min(canvas.bounds.width / 40, canvas.bounds.height / 30)
        XCTAssertEqual(scale(of: canvas), fit, accuracy: 0.0001)
    }

    @MainActor
    func testActualSizeKeepsTheCanvasInPlaceWhenTheWindowResizes() throws {
        let (_, window, canvas) = try openDocument()
        let corner = canvas.convert(NSPoint(x: 0, y: 0), from: nil)
        let placed = canvas.canvasPoint(for: corner)

        NSApp.sendEvent(try key("1", keyCode: 18, modifiers: [.command], in: window))
        let content = try XCTUnwrap(window.contentView)
        window.setContentSize(NSSize(width: content.frame.width + 200, height: content.frame.height + 120))
        content.layoutSubtreeIfNeeded()

        XCTAssertEqual(scale(of: canvas), 1, accuracy: 0.0001)
        XCTAssertEqual(canvas.canvasPoint(for: corner), placed, "Actual Size counts as navigation")
    }

    @MainActor
    func testToolsMenuShowsEachKeyChecksCurrentToolAndRunsCommands() throws {
        let tools = try toolsMenu()
        let toolItems = tools.items.prefix { !$0.isSeparatorItem }
        XCTAssertEqual(toolItems.map(\.title), ToolRegistry.all.map(\.name))
        XCTAssertEqual(toolItems.map(\.keyEquivalent), ToolRegistry.all.map { String($0.key) })
        XCTAssertEqual(["Swap Colors", "Bigger", "Smaller"].map { tools.item(withTitle: $0)?.keyEquivalent },
                       ["x", "]", "["])
        XCTAssertTrue(tools.items.filter { !$0.keyEquivalent.isEmpty }.allSatisfy { $0.keyEquivalentModifierMask.isEmpty })

        let (document, window, _) = try openDocument()
        let state = document.toolState
        NSApp.sendEvent(try key("b", keyCode: 11, in: window))
        tools.update()
        XCTAssertEqual(tools.items.filter { $0.state == .on }.map(\.title), ["Brush"])

        try perform("Ellipse", in: tools)
        XCTAssertEqual(state.currentTool?.name, "Ellipse")
        tools.update()
        XCTAssertEqual(tools.items.filter { $0.state == .on }.map(\.title), ["Ellipse"])

        state.primaryColor = .red
        state.secondaryColor = .blue
        try perform("Swap Colors", in: tools)
        XCTAssertEqual([state.primaryColor, state.secondaryColor], [.blue, .red])
        try perform("Bigger", in: tools)
        try perform("Bigger", in: tools)
        try perform("Smaller", in: tools)
        XCTAssertEqual(state.size, 2)

        let panel = NSColorPanel.shared
        defer { panel.orderOut(nil) }
        try perform("Show Colors", in: tools)
        XCTAssertTrue(panel.isVisible)
        let shownColor = try XCTUnwrap(panel.color.usingColorSpace(.sRGB))
        XCTAssertEqual(shownColor.blueComponent, 1, accuracy: 0.001)
        XCTAssertEqual(shownColor.redComponent, 0, accuracy: 0.001)
    }

    @MainActor
    func testBiggerAndSmallerFollowWhetherTheCurrentToolHasASize() throws {
        let tools = try toolsMenu()
        let (_, window, _) = try openDocument()
        let sizeItems = try ["Bigger", "Smaller"].map { try XCTUnwrap(tools.item(withTitle: $0)) }
        let swap = try XCTUnwrap(tools.item(withTitle: "Swap Colors"))

        NSApp.sendEvent(try key("p", keyCode: 35, in: window))
        tools.update()
        XCTAssertEqual(sizeItems.map(\.isEnabled), [false, false], "Pencil has no size")
        XCTAssertTrue(swap.isEnabled)

        NSApp.sendEvent(try key("b", keyCode: 11, in: window))
        tools.update()
        XCTAssertEqual(sizeItems.map(\.isEnabled), [true, true], "Brush has a size")
    }

    @MainActor
    func testTextDraftReceivesToolLettersTypedThroughTheApp() throws {
        let (document, window, canvas) = try openDocument()
        let state = document.toolState
        let colors = [state.primaryColor, state.secondaryColor]
        NSApp.sendEvent(try key("t", keyCode: 17, in: window))
        XCTAssertEqual(state.currentTool?.name, "Text")
        // The window lacks window-server key status, so AppKit would treat a sent click as an activation click.
        let point = canvas.convert(NSPoint(x: canvas.bounds.midX, y: canvas.bounds.midY), to: nil)
        canvas.mouseDown(with: try click(.leftMouseDown, at: point, in: window))
        canvas.mouseUp(with: try click(.leftMouseUp, at: point, in: window))
        let blank = try XCTUnwrap(document.canvas.image.dataProvider?.data) as Data

        for (character, keyCode) in [("p", UInt16(35)), ("b", 11), ("x", 7), ("]", 30)] {
            NSApp.sendEvent(try key(character, keyCode: keyCode, in: window))
        }
        XCTAssertEqual(state.currentTool?.name, "Text")
        XCTAssertEqual([state.primaryColor, state.secondaryColor], colors)
        XCTAssertEqual(state.size, 1)
        NSApp.sendEvent(try key("\r", keyCode: 36, in: window))
        XCTAssertNotEqual(try XCTUnwrap(document.canvas.image.dataProvider?.data) as Data, blank)
    }

    @MainActor
    func testCanvasSizeSheetFieldReceivesSingleKeysTypedThroughTheApp() throws {
        let (document, window, _) = try openDocument()
        let state = document.toolState
        let colors = [state.primaryColor, state.secondaryColor]
        let item = try XCTUnwrap(NSApp.mainMenu?.items.compactMap(\.submenu)
            .first { $0.title == "Image" }?.item(withTitle: "Canvas Size…"))
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: document, from: item))
        let sheet = try XCTUnwrap(window.attachedSheet)
        defer { window.endSheet(sheet, returnCode: .alertSecondButtonReturn) }
        focus(sheet)
        XCTAssertTrue(sheet.makeFirstResponder(sheet.initialFirstResponder))
        let editor = try XCTUnwrap(sheet.firstResponder as? NSTextView)

        try type("pbx", into: sheet)

        XCTAssertTrue(editor.string.hasSuffix("pbx"), editor.string)
        XCTAssertEqual(state.currentTool?.name, "Pencil")
        XCTAssertEqual([state.primaryColor, state.secondaryColor], colors)
    }

    @MainActor
    func testColorPanelKeepsKeysItDeclinesAwayFromToolsMenu() throws {
        let (document, _, _) = try openDocument()
        let state = document.toolState
        let colors = [state.primaryColor, state.secondaryColor]
        try perform("Show Colors", in: try toolsMenu())
        let panel = NSColorPanel.shared
        defer { panel.orderOut(nil) }
        focus(panel)
        XCTAssertTrue(panel.makeFirstResponder(nil))

        try type("bx", into: panel)

        XCTAssertEqual(state.currentTool?.name, "Pencil")
        XCTAssertEqual([state.primaryColor, state.secondaryColor], colors)
    }

    @MainActor
    func testKoreanInputOnCanvasSelectsBrushThroughTheApp() throws {
        let (document, window, _) = try openDocument()

        // Korean 2-Set types "ㅠ" on the B key (kVK_ANSI_B).
        NSApp.sendEvent(try key("ㅠ", keyCode: 11, in: window))

        XCTAssertEqual(document.toolState.currentTool?.name, "Brush")
    }

    private var keyWindow: KeyWindowStandIn?

    @MainActor
    private func openDocument() throws -> (DrawingDocument, NSWindow, CanvasView) {
        let document = DrawingDocument()
        // Registered before anything below can throw, so a failed setup never leaks into later tests.
        addTeardownBlock { @MainActor [weak self] in
            self?.keyWindow?.restore()
            self?.keyWindow = nil
            document.close()
        }
        try document.prepareNewCanvas(size: CGSize(width: 40, height: 30))
        document.makeWindowControllers()
        let window = try XCTUnwrap(document.windowForSheet)
        window.makeKeyAndOrderFront(nil)
        keyWindow = KeyWindowStandIn(window)
        let content = try XCTUnwrap(window.contentView as? DocumentView)
        content.layoutSubtreeIfNeeded()
        XCTAssertTrue(window.makeFirstResponder(content.canvasView))
        return (document, window, content.canvasView)
    }

    @MainActor
    private func focus(_ sheet: NSWindow) {
        sheet.makeKey()
        keyWindow?.key = sheet
    }

    @MainActor
    private func toolsMenu() throws -> NSMenu {
        try XCTUnwrap(NSApp.mainMenu?.items.compactMap(\.submenu).first { $0.title == "Tools" })
    }

    @MainActor
    private func perform(_ title: String, in menu: NSMenu) throws {
        let index = menu.indexOfItem(withTitle: title)
        XCTAssertNotEqual(index, -1, title)
        menu.update()
        XCTAssertTrue(try XCTUnwrap(menu.item(at: index)).isEnabled, title)
        menu.performActionForItem(at: index)
    }

    @MainActor
    private func type(_ text: String, into window: NSWindow) throws {
        let codes: [Character: UInt16] = ["p": 35, "b": 11, "x": 7]
        for character in text {
            NSApp.sendEvent(try key(String(character), keyCode: try XCTUnwrap(codes[character]), in: window))
        }
    }

    @MainActor
    private func click(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }

    @MainActor
    private func scale(of canvas: CanvasView) -> CGFloat {
        100 / (canvas.canvasPoint(for: NSPoint(x: 100, y: 0)).x - canvas.canvasPoint(for: .zero).x)
    }

    @MainActor
    private func key(_ character: String, keyCode: UInt16, modifiers: NSEvent.ModifierFlags = [],
                     in window: NSWindow) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: character,
            charactersIgnoringModifiers: character, isARepeat: false, keyCode: keyCode
        ))
    }
}
