import AppKit

@MainActor
enum ColorPalette {
    static let entries: [(name: String, color: NSColor)] = [
        ("Black", rgb(0x000000)), ("Gray", rgb(0x777777)),
        ("Light gray", rgb(0xBBBBBB)), ("White", rgb(0xFFFFFF)),
        ("Red", rgb(0xE53935)), ("Orange", rgb(0xFB8C00)),
        ("Yellow", rgb(0xFDD835)), ("Green", rgb(0x43A047)),
        ("Mint", rgb(0x66D9AA)), ("Teal", rgb(0x00897B)),
        ("Cyan", rgb(0x00ACC1)), ("Blue", rgb(0x1E52DB)),
        ("Purple", rgb(0x8E24AA)), ("Pink", rgb(0xEC72A9)),
        ("Brown", rgb(0x795548)), ("Tan", rgb(0xD4A373)),
    ]

    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

final class PaletteButton: NSButton {
    let color: NSColor

    init(name: String, color: NSColor) {
        self.color = color
        super.init(frame: .zero)
        title = ""
        isBordered = false
        focusRingType = .none
        setAccessibilityLabel(name)
        toolTip = "\(name) — click for primary, Option-click for secondary"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("PaletteButton requires a color")
    }

    override func draw(_ dirtyRect: NSRect) {
        drawColorSwatch(color, in: bounds, of: self, outlined: isHighlighted || window?.firstResponder === self)
    }
}

final class StatusColorWell: NSColorWell {
    init(label: String) {
        super.init(frame: .zero)
        focusRingType = .none
        toolTip = "Edit \(label.lowercased())"
        setAccessibilityLabel(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("StatusColorWell requires a label")
    }

    override func mouseDown(with event: NSEvent) {
        activate(true)
    }

    override func accessibilityPerformPress() -> Bool {
        activate(true)
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        drawColorSwatch(color, in: bounds, of: self, outlined: isActive)
    }
}

@MainActor
func drawColorSwatch(_ color: NSColor, in rect: NSRect, of view: NSView, outlined: Bool) {
    let pixel = Chrome.pixel(in: view)
    let border: CGFloat = outlined ? 2 : 1
    Chrome.ink.setFill()
    rect.fill()
    NSColor.white.setFill()
    let interior = rect.insetBy(dx: border * pixel.width, dy: border * pixel.height)
    interior.fill()
    color.setFill()
    interior.fill()
}
