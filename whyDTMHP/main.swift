import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.regular)
AppMenus.install(on: app)
_ = NSDocumentController.shared
app.run()
