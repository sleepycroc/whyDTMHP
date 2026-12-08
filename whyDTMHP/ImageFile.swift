import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ImageFile {
    static func decode(_ data: Data, type: String) throws -> CGImage {
        guard type == UTType.png.identifier || type == UTType.jpeg.identifier else {
            throw CocoaError(.fileReadUnknown)
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetType(source) == type as CFString,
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
