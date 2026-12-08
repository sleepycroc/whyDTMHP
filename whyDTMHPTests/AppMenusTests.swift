import AppKit
import XCTest
@testable import whyDTMHP

final class AppMenusTests: XCTestCase {
    @MainActor
    func testFileMenuRoutesOpenAndSaveAsToNativeDocumentActions() throws {
        let app = NSApplication.shared
        let previousMainMenu = app.mainMenu
        let previousWindowsMenu = app.windowsMenu
        defer {
            app.mainMenu = previousMainMenu
            app.windowsMenu = previousWindowsMenu
        }

        AppMenus.install(on: app)

        let file = try XCTUnwrap(app.mainMenu?.items.first { $0.submenu?.title == "File" }?.submenu)
        let open = try XCTUnwrap(file.item(withTitle: "Open…"))
        XCTAssertEqual(open.action, #selector(NSDocumentController.openDocument(_:)))
        let saveAs = try XCTUnwrap(file.item(withTitle: "Save As…"))
        XCTAssertEqual(saveAs.action, #selector(NSDocument.saveAs(_:)))
    }
}
