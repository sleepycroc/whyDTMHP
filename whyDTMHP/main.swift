import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let documents = DrawingDocumentController()
AppMenus.install(on: app)
withExtendedLifetime(documents) { app.run() }
