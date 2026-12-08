import AppKit
import ImageIO
import UniformTypeIdentifiers

@MainActor
enum ImagePasteboard {
    private static let imageTypes = [.png, .tiff] + (CGImageSourceCopyTypeIdentifiers() as? [String] ?? [])
        .filter { $0 != UTType.png.identifier && $0 != UTType.tiff.identifier }
        .map { NSPasteboard.PasteboardType($0) }
    static let dropTypes = imageTypes + [.fileURL]

    private static let imageFileOptions: [NSPasteboard.ReadingOptionKey: Any] = [
        .urlReadingFileURLsOnly: true,
        .urlReadingContentsConformToTypes: [UTType.image.identifier]
    ]

    static func containsImage(on pasteboard: NSPasteboard) -> Bool {
        pasteboard.availableType(from: imageTypes) != nil
    }

    static func containsImageFile(on pasteboard: NSPasteboard) -> Bool {
        pasteboard.canReadObject(forClasses: [NSURL.self], options: imageFileOptions)
    }

    static func read(from pasteboard: NSPasteboard) -> CGImage? {
        guard let type = pasteboard.availableType(from: imageTypes),
              let data = pasteboard.data(forType: type) else { return nil }
        return try? ImageFile.decode(data)
    }

    static func readDrop(from pasteboard: NSPasteboard) -> CGImage? {
        let files = pasteboard.readObjects(forClasses: [NSURL.self], options: imageFileOptions) as? [URL] ?? []
        return files.lazy.compactMap { try? ImageFile.decode(contentsOf: $0) }.first ?? read(from: pasteboard)
    }

    @discardableResult
    static func write(_ image: CGImage, to pasteboard: NSPasteboard) -> Bool {
        guard let data = try? ImageFile.encode(image, type: UTType.png.identifier) else { return false }
        let item = NSPasteboardItem()
        guard item.setData(data, forType: .png) else { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }
}
