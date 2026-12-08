import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ImageFile {
    static func decode(_ data: Data, type: String) throws -> CGImage {
        guard type == UTType.png.identifier || type == UTType.jpeg.identifier else {
            throw CocoaError(.fileReadUnknown)
        }
        return try decode(CGImageSourceCreateWithData(data as CFData, nil), expectedType: type)
    }

    static func decode(_ data: Data) throws -> CGImage {
        try decode(CGImageSourceCreateWithData(data as CFData, nil))
    }

    static func decode(contentsOf url: URL) throws -> CGImage {
        // A dropped file can disappear while its image is still floating.
        try decode(Data(contentsOf: url))
    }

    private static func decode(_ source: CGImageSource?, expectedType: String? = nil) throws -> CGImage {
        guard let source,
              expectedType.map({ CGImageSourceGetType(source) == $0 as CFString }) ?? true,
              CGImageSourceGetStatus(source) == .statusComplete,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return image
    }

    static func encode(_ image: CGImage, type: String) throws -> Data {
        guard type == UTType.png.identifier || type == UTType.jpeg.identifier else {
            throw CocoaError(.fileWriteUnsupportedScheme)
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        // ImageIO composites onto white by default when the destination cannot store alpha.
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return data as Data
    }
}
