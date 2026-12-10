import AppKit
import ObjectiveC

/// Stands in for the app's key and main windows, which a test host launched in the background
/// cannot obtain, so menu items find their first-responder targets the way they do in the app.
@MainActor
final class KeyWindowStandIn {
    private typealias WindowGetter = @convention(c) (AnyObject, Selector) -> NSWindow?

    weak var key: NSWindow?
    weak var main: NSWindow?
    private var restores: [() -> Void] = []

    /// Call `makeKey()` on the window first: AppKit routes plain key events by its own key state.
    init(_ window: NSWindow) {
        key = window
        main = window
        replace(#selector(getter: NSApplication.keyWindow)) { $0.key }
        replace(#selector(getter: NSApplication.mainWindow)) { $0.main }
    }

    func restore() {
        restores.forEach { $0() }
        restores = []
    }

    private func replace(_ selector: Selector, with standIn: @escaping (KeyWindowStandIn) -> NSWindow?) {
        let method = class_getInstanceMethod(NSApplication.self, selector)!
        let original = unsafeBitCast(method_getImplementation(method), to: WindowGetter.self)
        let block: @convention(block) (AnyObject) -> NSWindow? = { [weak self] app in
            MainActor.assumeIsolated { self.flatMap(standIn) } ?? original(app, selector)
        }
        let previous = method_setImplementation(method, imp_implementationWithBlock(block))
        restores.append { method_setImplementation(method, previous) }
    }
}
