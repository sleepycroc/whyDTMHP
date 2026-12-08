import AppKit

@MainActor
enum Chrome {
    static let surface = NSColor.white
    static let ink = NSColor.black
    static let divider = NSColor(srgbRed: 0.70, green: 0.70, blue: 0.70, alpha: 1)
    static let workspace = NSColor(srgbRed: 0.92, green: 0.92, blue: 0.92, alpha: 1)

    static let toolBarWidth: CGFloat = 36
    static let statusBarHeight: CGFloat = 28
    static let toolButtonSize: CGFloat = 28
    static let toolButtonInset: CGFloat = 4
    static let statusInset: CGFloat = 10
    static let swatchSize: CGFloat = 14
    static let paletteStart: CGFloat = 130
    // Reserve room for the complete v1 stack so registry additions do not change the window minimum.
    static let minimumContentSize = CGSize(
        width: 280,
        height: statusBarHeight + 2 * toolButtonInset + 10 * (toolButtonSize + toolButtonInset) + 56
    )

    static func contentSize(for bitmapSize: CGSize) -> CGSize {
        CGSize(width: max(bitmapSize.width + toolBarWidth, minimumContentSize.width),
               height: max(bitmapSize.height + statusBarHeight, minimumContentSize.height))
    }

    static func pixel(in view: NSView) -> NSSize {
        view.convertFromBacking(NSSize(width: 1, height: 1))
    }
}
