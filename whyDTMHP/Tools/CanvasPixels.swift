import AppKit

/// Reads top-left, premultiplied RGBA8 pixels from a Canvas snapshot.
struct CanvasPixels {
    struct Pixel: Equatable {
        let red: UInt8
        let green: UInt8
        let blue: UInt8
        let alpha: UInt8

        var color: NSColor {
            // NSColor takes straight alpha, while the bitmap stores premultiplied channels.
            let divisor = CGFloat(max(alpha, 1))
            return NSColor(srgbRed: CGFloat(red) / divisor, green: CGFloat(green) / divisor,
                           blue: CGFloat(blue) / divisor, alpha: CGFloat(alpha) / 255)
        }
    }

    private let image: CGImage
    private let data: Data

    var width: Int { image.width }
    var height: Int { image.height }

    init?(_ image: CGImage) {
        guard let data = image.dataProvider?.data else { return nil }
        self.image = image
        self.data = data as Data
    }

    subscript(x: Int, y: Int) -> Pixel {
        let index = y * image.bytesPerRow + x * 4
        return Pixel(red: data[index], green: data[index + 1], blue: data[index + 2], alpha: data[index + 3])
    }

    /// Quantize using the same format and drawing operation as the actual edit.
    func pixel(for color: CGColor) -> Pixel? {
        guard let space = image.colorSpace,
              let sample = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                                     bytesPerRow: 0, space: space, bitmapInfo: image.bitmapInfo.rawValue) else {
            return nil
        }
        sample.setBlendMode(.copy)
        sample.setFillColor(color)
        sample.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let image = sample.makeImage(), let pixels = CanvasPixels(image) else { return nil }
        return pixels[0, 0]
    }
}
