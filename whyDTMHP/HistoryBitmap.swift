import Compression
import CoreGraphics
import Foundation

/// A lossless snapshot of a Canvas-owned RGBA bitmap, without retaining its CGImage.
struct HistoryBitmap {
    private enum Storage {
        case raw(Data)
        case lzfse(Data)
    }

    private let storage: Storage
    private let width: Int
    private let height: Int
    private let stride: Int
    private let colorSpace: CGColorSpace
    private let bitmapInfo: CGBitmapInfo

    init(_ image: CGImage) {
        guard let pixels = image.dataProvider?.data, let colorSpace = image.colorSpace else {
            preconditionFailure("Canvas snapshots must have pixels and a color space")
        }
        width = image.width
        height = image.height
        stride = image.bytesPerRow
        self.colorSpace = colorSpace
        bitmapInfo = image.bitmapInfo
        let raw = pixels as Data
        precondition(raw.count == stride * height)
        storage = Self.compress(raw).map(Storage.lzfse) ?? .raw(raw)
    }

    var byteCount: Int {
        switch storage {
        case let .raw(bytes), let .lzfse(bytes): bytes.count
        }
    }

    var image: CGImage {
        let bytes: Data
        switch storage {
        case let .raw(raw):
            bytes = raw
        case let .lzfse(encoded):
            let count = stride * height
            var decoded = Data(count: count)
            let written = decoded.withUnsafeMutableBytes { destination in
                encoded.withUnsafeBytes { source in
                    guard let output = destination.bindMemory(to: UInt8.self).baseAddress,
                          let input = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                    return compression_decode_buffer(output, count, input, encoded.count, nil, COMPRESSION_LZFSE)
                }
            }
            precondition(written == count, "Cannot decompress an undo snapshot")
            bytes = decoded
        }
        guard let provider = CGDataProvider(data: bytes as CFData),
              let bitmap = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                   bytesPerRow: stride, space: colorSpace, bitmapInfo: bitmapInfo,
                                   provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { preconditionFailure("Cannot recreate an undo snapshot") }
        return bitmap
    }

    private static func compress(_ raw: Data) -> Data? {
        // An LZFSE frame cannot pay for itself on tiny patches.
        guard raw.count > 32 else { return nil }
        let capacity = raw.count - 1
        let output = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
        defer { output.deallocate() }
        let count = raw.withUnsafeBytes { buffer in
            guard let input = buffer.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_encode_buffer(output, capacity, input, raw.count, nil, COMPRESSION_LZFSE)
        }
        // Retain only the encoded bytes, not the full temporary buffer capacity.
        return count == 0 ? nil : Data(bytes: output, count: count)
    }
}
