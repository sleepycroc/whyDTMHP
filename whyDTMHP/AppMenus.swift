import AppKit

@MainActor
enum AppMenus {
    static func install(on app: NSApplication) {
        let mainMenu = NSMenu()
        let appMenu = addMenu("whyDTMHP", to: mainMenu)
        appMenu.addItem(withTitle: "Quit whyDTMHP", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = addMenu("File", to: mainMenu)
        file.addItem(withTitle: "New", action: #selector(NSDocumentController.newDocument(_:)), keyEquivalent: "n")
        file.addItem(withTitle: "Open…", action: #selector(NSDocumentController.openDocument(_:)), keyEquivalent: "o")
        file.addItem(.separator())
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        file.addItem(withTitle: "Save…", action: #selector(NSDocument.save(_:)), keyEquivalent: "s")
        let saveAs = file.addItem(withTitle: "Save As…", action: #selector(NSDocument.saveAs(_:)), keyEquivalent: "s")
        saveAs.keyEquivalentModifierMask = [.command, .shift]

        let edit = addMenu("Edit", to: mainMenu)
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Delete", action: #selector(CanvasView.delete(_:)), keyEquivalent: "")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let image = addMenu("Image", to: mainMenu)
        image.addItem(withTitle: "Canvas Size…", action: #selector(DrawingDocument.resizeCanvas(_:)), keyEquivalent: "")

        let view = addMenu("View", to: mainMenu)
        view.addItem(withTitle: "Zoom In", action: #selector(CanvasView.zoomIn(_:)), keyEquivalent: "+")
        view.addItem(withTitle: "Zoom Out", action: #selector(CanvasView.zoomOut(_:)), keyEquivalent: "-")
        view.addItem(withTitle: "Actual Size", action: #selector(CanvasView.zoomToActualSize(_:)), keyEquivalent: "1")
        view.addItem(withTitle: "Zoom to Fit", action: #selector(CanvasView.zoomToFit(_:)), keyEquivalent: "0")
        view.addItem(.separator())
        let fullScreen = view.addItem(
            withTitle: "Enter Full Screen",
            action: #selector(NSWindow.toggleFullScreen(_:)),
            keyEquivalent: "f"
        )
        fullScreen.keyEquivalentModifierMask = [.command, .control]

        let tools = addMenu("Tools", to: mainMenu, as: DisplayOnlyKeyMenu.self)
        for tool in ToolRegistry.all {
            addSingleKeyItem(tool.name, key: tool.key, action: #selector(CanvasView.chooseTool(_:)), to: tools)
        }
        tools.addItem(.separator())
        for (title, key) in [("Swap Colors", "x"), ("Bigger", "]"), ("Smaller", "[")] as [(String, Character)] {
            addSingleKeyItem(title, key: key, action: #selector(CanvasView.applyColorSizeCommand(_:)), to: tools)
        }
        tools.addItem(withTitle: "Show Colors", action: #selector(DocumentView.showColors(_:)), keyEquivalent: "")

        let window = addMenu("Window", to: mainMenu)
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")

        app.mainMenu = mainMenu
        app.windowsMenu = window
    }

    private static func addSingleKeyItem(_ title: String, key: Character, action: Selector, to menu: NSMenu) {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: String(key))
        item.keyEquivalentModifierMask = []
    }

    private static func addMenu(_ title: String, to mainMenu: NSMenu, as type: NSMenu.Type = NSMenu.self) -> NSMenu {
        let item = NSMenuItem()
        let menu = type.init(title: title)
        item.submenu = menu
        mainMenu.addItem(item)
        return menu
    }
}

/// Shows its items' single keys but never matches them: CanvasView.keyDown stays the only path for
/// single keys (it also resolves non-Latin input by physical key), so keys a focused view declines
/// cannot fall through to the canvas behind a panel such as the color panel.
private final class DisplayOnlyKeyMenu: NSMenu {
    override func performKeyEquivalent(with event: NSEvent) -> Bool { false }
}
