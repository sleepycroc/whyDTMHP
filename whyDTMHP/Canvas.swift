import CoreGraphics

@MainActor
final class Canvas {
    static let defaultSize = CGSize(width: 800, height: 600)
    static let white = CGColor(gray: 1, alpha: 1)

    enum ResizeAnchor {
        case topLeft
    }

    enum BitmapError: Error {
        case invalidSize
        case allocationFailed
    }

    struct StagedEdit {
        let rect: CGRect
        let before: CGImage
        let after: CGImage
    }

    private enum Recording {
        case ordinary
        case required(name: String)
    }

    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private var bitmap: CGContext
    private var isEditing = false
    private var groupIsOpen = false

    /// The integral, clipped canvas rect and immutable local snapshots of its pixels.
    var onEdit: ((_ rect: CGRect, _ before: CGImage, _ after: CGImage) -> Void)?
    var onRecordRequiredEdit: ((StagedEdit, String) -> Bool)?
    var onUndoBudgetExceeded: (() -> Void)?
    var onReplace: ((_ oldBitmap: CGImage, _ newBitmap: CGImage) -> Void)?
    var onBeginGroup: ((_ name: String) -> Void)?
    var onEndGroup: (() -> Void)?
    var onInvalidate: ((_ rect: CGRect) -> Void)?

    init() {
        guard let bitmap = try? Self.makeBitmap(size: Self.defaultSize) else {
            preconditionFailure("Cannot allocate the default canvas")
        }
        self.bitmap = bitmap
        bitmap.setFillColor(Self.white)
        bitmap.fill(bounds)
    }

    var bounds: CGRect {
        CGRect(x: 0, y: 0, width: bitmap.width, height: bitmap.height)
    }

    var image: CGImage { Self.snapshot(bitmap) }
    var bitmapByteCount: Int { bitmap.bytesPerRow * bitmap.height }

    static func bitmapByteCount(for size: CGSize) throws(BitmapError) -> Int {
        let layout = try BitmapLayout(size: size)
        return layout.bytesPerRow * layout.height
    }

    /// Draw in top-left canvas coordinates. The context is backed only by the
    /// dirty region, so even resetting its clip cannot modify neighboring pixels.
    func edit(dirtyRect: CGRect, _ draw: (CGContext) -> Void) {
        applyEdit(dirtyRect: dirtyRect, recording: .ordinary, draw)
    }

    /// Stages an edit and installs its pixels only if history can retain the exact patch.
    func editUndoably(dirtyRect: CGRect, name: String, _ draw: (CGContext) -> Void) {
        applyEdit(dirtyRect: dirtyRect, recording: .required(name: name), draw)
    }

    private func applyEdit(dirtyRect: CGRect, recording: Recording, _ draw: (CGContext) -> Void) {
        precondition(!isEditing, "Canvas edits cannot be nested")
        guard !dirtyRect.isEmpty else { return }
        let rect = dirtyRect.intersection(bounds).integral
        guard !rect.isEmpty else { return }

        guard let region = try? Self.makeBitmap(size: rect.size) else {
            preconditionFailure("Cannot allocate the canvas edit region")
        }
        do {
            guard let pixels = image.cropping(to: rect) else {
                preconditionFailure("Cannot read the canvas edit region")
            }
            region.draw(pixels, in: CGRect(origin: .zero, size: rect.size))
        } // Release the full-canvas snapshot before writing to the backing context.
        let reportEdit = onEdit
        let before: CGImage?
        switch recording {
        case .ordinary: before = reportEdit.map { _ in Self.snapshot(region) }
        case .required: before = Self.snapshot(region)
        }
        region.setBlendMode(.normal)
        region.translateBy(x: -rect.minX, y: rect.maxY)
        region.scaleBy(x: 1, y: -1)

        isEditing = true
        draw(region)
        isEditing = false

        let after = Self.snapshot(region)
        if case let .required(name) = recording, let before {
            guard onRecordRequiredEdit?(StagedEdit(rect: rect, before: before, after: after), name) == true else {
                onUndoBudgetExceeded?()
                return
            }
        }
        bitmap.draw(after, in: CGRect(x: rect.minX, y: bounds.height - rect.maxY,
                                      width: rect.width, height: rect.height))
        onInvalidate?(rect)
        if case .ordinary = recording, let before { reportEdit?(rect, before, after) }
    }

    func resize(to size: CGSize, anchor: ResizeAnchor, fill: CGColor) throws(BitmapError) {
        precondition(!isEditing, "Cannot resize inside a canvas edit")
        let resized = try Self.makeBitmap(size: size)
        let oldBitmap = image
        resized.setFillColor(fill)
        resized.fill(CGRect(origin: .zero, size: size))
        switch anchor {
        case .topLeft:
            // The backing context has a bottom-left origin; tools use top-left.
            resized.draw(oldBitmap, in: bounds.offsetBy(dx: 0, dy: size.height - bounds.height))
        }
        install(resized, replacing: oldBitmap)
    }

    func replace(with newBitmap: CGImage) throws(BitmapError) {
        precondition(!isEditing, "Cannot replace inside a canvas edit")
        let replacement = try Self.makeBitmap(size: CGSize(width: newBitmap.width, height: newBitmap.height))
        replacement.draw(newBitmap, in: CGRect(x: 0, y: 0, width: newBitmap.width, height: newBitmap.height))
        install(replacement, replacing: image)
    }

    func beginGroup(name: String) {
        precondition(!groupIsOpen, "Canvas groups cannot be nested")
        groupIsOpen = true
        onBeginGroup?(name)
    }

    func endGroup() {
        groupIsOpen = false
        onEndGroup?()
    }

    /// Joins the current gesture if one already owns the undo group.
    func withEditGroup(name: String, _ edit: () -> Void) {
        if groupIsOpen {
            edit()
            return
        }
        beginGroup(name: name)
        defer { endGroup() }
        edit()
    }

    private func install(_ replacement: CGContext, replacing oldBitmap: CGImage) {
        let oldBounds = bounds
        bitmap = replacement
        onInvalidate?(oldBounds.union(bounds))
        if let onReplace { onReplace(oldBitmap, image) }
    }

    private struct BitmapLayout {
        let width: Int
        let height: Int
        let bytesPerRow: Int

        init(size: CGSize) throws(BitmapError) {
            // Choose a stride explicitly so size queries and snapshots include identical padding.
            let alignment = 16
            guard let width = Int(exactly: size.width), let height = Int(exactly: size.height),
                  width > 0, height > 0, width <= (Int.max - (alignment - 1)) / 4 else {
                throw .invalidSize
            }
            let stride = ((width * 4 + alignment - 1) / alignment) * alignment
            guard stride <= Int.max / height else { throw .invalidSize }
            self.width = width
            self.height = height
            self.bytesPerRow = stride
        }
    }

    private static func makeBitmap(size: CGSize) throws(BitmapError) -> CGContext {
        let layout = try BitmapLayout(size: size)
        guard let context = CGContext(
            data: nil, width: layout.width, height: layout.height, bitsPerComponent: 8, bytesPerRow: layout.bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw .allocationFailed
        }
        context.setBlendMode(.copy)
        context.interpolationQuality = .none
        return context
    }

    private static func snapshot(_ context: CGContext) -> CGImage {
        guard let image = context.makeImage() else {
            preconditionFailure("Cannot snapshot the canvas bitmap")
        }
        return image
    }
}
