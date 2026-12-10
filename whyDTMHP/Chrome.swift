import AppKit

@MainActor
enum Chrome {
    static let surface = adaptiveGray(light: 1)
    static let ink = adaptiveGray(light: 0)
    static let divider = adaptiveGray(light: 0.70)
    static let workspace = adaptiveGray(light: 0.92)

    private static func adaptiveGray(light: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? 1 - light : light
            return NSColor(srgbRed: value, green: value, blue: value, alpha: 1)
        }
    }

    static let toolBarWidth: CGFloat = 36
    static let statusBarHeight: CGFloat = 28
    static let toolButtonSize: CGFloat = 28
    static let toolButtonInset: CGFloat = 4
    static let statusInset: CGFloat = 10
    static let swatchSize: CGFloat = 14
    static let paletteStart: CGFloat = 130
    static let optionsDividerGap: CGFloat = toolButtonInset
    // Reserve room for the complete v1 stack (ten tools, the options divider, two stacked options)
    // so registry additions do not change the window minimum.
    static let minimumContentSize = CGSize(
        width: 280,
        height: statusBarHeight + 2 * toolButtonInset + 10 * (toolButtonSize + toolButtonInset)
            + optionsDividerGap + 2 * toolButtonSize
    )

    static func contentSize(for bitmapSize: CGSize) -> CGSize {
        CGSize(width: max(bitmapSize.width + toolBarWidth, minimumContentSize.width),
               height: max(bitmapSize.height + statusBarHeight, minimumContentSize.height))
    }

    static func pixel(in view: NSView) -> NSSize {
        view.convertFromBacking(NSSize(width: 1, height: 1))
    }
}
